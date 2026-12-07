extends Node
## Mapa em chunks de 100x100 m: "Millbrook", cidade fictícia do interior (estilo Kentucky/Indiana).
## Só o chunk do jogador e os 8 vizinhos ficam carregados. A montagem é repartida entre os quadros
## (orçamento de ms por quadro) para não travar o celular. Ao descarregar, guardamos o estado:
## recipientes já revistados, itens que sobraram no chão e quantos zumbis vivos havia.
##
## Layout (x = leste, z = sul):
##   Rodovia leste-oeste em z=8 · Rua Principal em x=0 descendo para a cidade (z 8..330)
##   Comércio na Rua Principal, casas nas ruas transversais (z=110, 170, 230), igreja e caixa-d'água
##   Fazendas ao norte, nas estradinhas de terra x=-70 e x=90; casas isoladas ao longo da rodovia.

const MapBuilder = preload("res://scripts/world/map_builder.gd")
const ZombieScript = preload("res://scripts/world/zombie.gd")
const ContainerScript = preload("res://scripts/world/container.gd")
const VehicleScript = preload("res://scripts/world/vehicle.gd")
const GroundItemScript = preload("res://scripts/world/ground_item.gd")

const CHUNK := 100.0
const GRID := 3  # chunks de -3 a 3 em cada eixo = 700 x 700 m
const LOAD_RADIUS := 1
const KEEP_RADIUS := 2
const FRAME_BUDGET_MS := 5.0
const ASPHALT := Color(0.13, 0.13, 0.14)
const GRAVEL := Color(0.36, 0.30, 0.22)

const CELL := 25.0
const CELLS := 28  # 700 m / 25 m

var player
var builder
var explored := PackedByteArray()  # células já visitadas (para o mapa)
var _explore_t: float = 0.0
var _roads: Array = []
var _lots: Array = []
var _lots_by_chunk: Dictionary = {}
var _loaded: Dictionary = {}  # "i,j" -> Node3D
var _state: Dictionary = {}  # "i,j" -> estado guardado ao descarregar
var taken_vehicles: Dictionary = {}  # carros já usados (viraram nós do mundo)
var _queue: Array = []  # chaves de chunk esperando montagem
var _queued: Dictionary = {}
var _job: Dictionary = {}
var _cur_idx: int = 0
var _restoring: bool = false
var _last_center := Vector2i(9999, 9999)
var _check_t: float = 0.0


func setup(player_node) -> void:
	player = player_node
	if explored.size() != CELLS * CELLS:
		explored.resize(CELLS * CELLS)
	builder = MapBuilder.new()
	builder.on_container = _on_container
	builder.on_pickup = _on_pickup
	_build_layout()
	_update_desired(true)
	# O chunk onde o jogador nasce sai pronto na hora; o resto vem aos poucos.
	var first: String = _queue[0] if not _queue.is_empty() else ""
	while first != "" and not _loaded.has(first):
		_run_jobs(1.0e9)


## Dados para a tela do mapa.
func map_data() -> Dictionary:
	return {"roads": _roads, "lots": _lots, "explored": explored, "cell": CELL, "cells": CELLS}


func _mark_explored() -> void:
	if player == null or explored.size() != CELLS * CELLS:
		return
	var px: float = player.global_position.x
	var pz: float = player.global_position.z
	var i0 := int(floor((px - 55.0 + 350.0) / CELL))
	var i1 := int(floor((px + 55.0 + 350.0) / CELL))
	var j0 := int(floor((pz - 55.0 + 350.0) / CELL))
	var j1 := int(floor((pz + 55.0 + 350.0) / CELL))
	for j in range(maxi(j0, 0), mini(j1, CELLS - 1) + 1):
		for i in range(maxi(i0, 0), mini(i1, CELLS - 1) + 1):
			var cx := -350.0 + (float(i) + 0.5) * CELL
			var cz := -350.0 + (float(j) + 0.5) * CELL
			if Vector2(cx - px, cz - pz).length() <= 62.0:
				explored[j * CELLS + i] = 1


func is_road_at(pos: Vector3) -> bool:
	for r in _roads:
		var half: float = float(r["w"]) * 0.5
		if r["h"]:
			if absf(pos.z - float(r["c"])) <= half and pos.x >= float(r["a"]) and pos.x <= float(r["b"]):
				return true
		elif absf(pos.x - float(r["c"])) <= half and pos.z >= float(r["a"]) and pos.z <= float(r["b"]):
			return true
	return false


func key_of(i: int, j: int) -> String:
	return "%d,%d" % [i, j]


func is_loaded(i: int, j: int) -> bool:
	return _loaded.has(key_of(i, j))


func loaded_count() -> int:
	return _loaded.size()


func is_busy() -> bool:
	return not _job.is_empty() or not _queue.is_empty()


## Termina tudo que está na fila (usado nos testes).
func flush() -> void:
	_update_desired(true)
	while is_busy():
		_run_jobs(1.0e9)


func _process(delta: float) -> void:
	_explore_t -= delta
	if _explore_t <= 0.0:
		_explore_t = 0.6
		_mark_explored()
	if player == null or not is_instance_valid(player):
		return
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = 0.4
		_update_desired(false)
	if is_busy():
		_run_jobs(FRAME_BUDGET_MS)


# --- Layout fixo da cidade ---

func _build_layout() -> void:
	if GameManager.world_seed != 0:
		_build_layout_random(GameManager.world_seed)
		_index_lots()
		return
	_roads = [
		{"h": true, "c": 8.0, "a": -350.0, "b": 350.0, "w": 7.0, "col": ASPHALT, "t": 0.04, "dash": true},
		{"h": false, "c": 0.0, "a": 8.0, "b": 330.0, "w": 7.0, "col": ASPHALT, "t": 0.04, "dash": true},
		{"h": true, "c": 110.0, "a": -140.0, "b": 140.0, "w": 6.0, "col": ASPHALT, "t": 0.04, "dash": true},
		{"h": true, "c": 170.0, "a": -140.0, "b": 140.0, "w": 6.0, "col": ASPHALT, "t": 0.04, "dash": true},
		{"h": true, "c": 230.0, "a": -140.0, "b": 140.0, "w": 6.0, "col": ASPHALT, "t": 0.04, "dash": true},
		{"h": false, "c": -70.0, "a": -350.0, "b": 8.0, "w": 4.0, "col": GRAVEL, "t": 0.03, "dash": false},
		{"h": false, "c": 90.0, "a": -350.0, "b": 8.0, "w": 4.0, "col": GRAVEL, "t": 0.03, "dash": false},
	]
	# Casa onde o jogador nasce e a caminhonete na estrada
	_lot("start", 0.0, -6.0, 0.0, 10.0)
	_lot("truck", -12.0, 11.5, 12.0, 4.0)
	# Rua Principal: comércio (leste de frente para oeste e vice-versa)
	_lot("gas", 24.0, 34.0, -90.0, 14.0)
	_lot("diner", 18.0, 64.0, -90.0, 11.0)
	_lot("pharmacy", 17.0, 90.0, -90.0, 9.0)
	_lot("store", -17.0, 36.0, 90.0, 10.0)
	_lot("police", -18.0, 64.0, 90.0, 11.0)
	_lot("hardware", -18.0, 92.0, 90.0, 11.0)
	_lot("church", 22.0, 140.0, -90.0, 15.0)
	_lot("watertower", -26.0, 140.0, 0.0, 6.0)
	# Casas da cidade
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	for z0 in [110.0, 170.0, 230.0]:
		var skip := 40.0 if z0 < 120.0 else 22.0
		for k in range(-5, 6):
			var x := float(k) * 26.0
			if absf(x) < skip:
				continue
			if rng.randf() < 0.9:
				_lot("house", x, z0 - 14.0, 0.0, 8.0)
			if rng.randf() < 0.9:
				_lot("house", x, z0 + 14.0, 180.0, 8.0)
	for z in [262.0, 288.0, 314.0]:
		_lot("house", 17.0, z, -90.0, 8.0)
		_lot("house", -17.0, z, 90.0, 8.0)
	# Fazenda oeste (estradinha x=-70)
	_lot("farmhouse", -86.0, -60.0, 90.0, 9.0)
	_lot("barn", -100.0, -86.0, 90.0, 12.0)
	_lot("silo", -112.0, -100.0, 0.0, 4.0)
	_lot("field", -125.0, -170.0, 0.0, 34.0, {"w": 60.0, "d": 70.0, "col": Color(0.42, 0.40, 0.18)})
	# Fazenda leste (estradinha x=90)
	_lot("farmhouse", 106.0, -110.0, -90.0, 9.0)
	_lot("barn", 124.0, -136.0, -90.0, 12.0)
	_lot("silo", 136.0, -154.0, 0.0, 4.0)
	_lot("field", 150.0, -60.0, 0.0, 30.0, {"w": 50.0, "d": 60.0, "col": Color(0.30, 0.38, 0.16)})
	# Casas isoladas ao longo da rodovia e uma cabana
	for x in [-150.0, 130.0, -220.0, 210.0, 290.0]:
		_lot("house", x, -8.0, 0.0, 8.0)
	for x in [-250.0, 260.0]:
		_lot("house", x, 28.0, 180.0, 8.0)
	_lot("farmhouse", -210.0, 100.0, 90.0, 9.0)
	_lot("barn", -230.0, 76.0, 90.0, 12.0)
	_lot("house", 180.0, -230.0, 0.0, 8.0)
	_lot("house", -250.0, -250.0, 0.0, 8.0)
	_index_lots()


## Mundo aleatório: a mesma semente sempre gera a mesma cidade. Semente 0 = "Millbrook" clássica.
## Sempre: rodovia leste-oeste em z=8, casa inicial em (0,-6) e caminhonete na estrada.
func _build_layout_random(sd: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = sd
	var main_x := r.randf_range(-22.0, 22.0)
	var main_len := r.randf_range(250.0, 325.0)
	_roads = [
		{"h": true, "c": 8.0, "a": -350.0, "b": 350.0, "w": 7.0, "col": ASPHALT, "t": 0.04, "dash": true},
		{"h": false, "c": main_x, "a": 8.0, "b": main_len, "w": 7.0, "col": ASPHALT, "t": 0.04, "dash": true},
	]
	_lot("start", 0.0, -6.0, 0.0, 10.0)
	_lot("truck", -12.0, 11.5, 12.0, 4.0)
	# Ruas transversais
	var cross: Array = []
	var z0 := r.randf_range(108.0, 135.0)
	var n_cross := r.randi_range(2, 4)
	for i in n_cross:
		if z0 > main_len - 25.0:
			break
		var half := r.randf_range(100.0, 160.0)
		cross.append({"z": z0, "half": half})
		_roads.append({"h": true, "c": z0, "a": main_x - half, "b": main_x + half, "w": 6.0, "col": ASPHALT, "t": 0.04, "dash": true})
		z0 += r.randf_range(52.0, 66.0)
	# Comércio na Rua Principal (acima da 1ª transversal), um de cada lado a cada ~28 m
	var shops := ["gas", "store", "pharmacy", "police", "hardware", "diner"]
	for i in range(shops.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var t = shops[i]
		shops[i] = shops[j]
		shops[j] = t
	var first_z: float = float(cross[0]["z"]) if not cross.is_empty() else main_len
	var sz := 34.0
	var k := 0
	while k < shops.size() and sz < first_z - 14.0:
		var east := (k % 2 == 0)
		var typ: String = shops[k]
		var rad := 14.0 if typ == "gas" else 10.0
		_lot(typ, main_x + (24.0 if east else -17.0), sz + r.randf_range(-3.0, 3.0), -90.0 if east else 90.0, rad)
		if k % 2 == 1:
			sz += r.randf_range(26.0, 32.0)
		k += 1
	# Igreja e caixa-d'água entre/depois das transversais
	var cz: float = first_z + 30.0
	if cross.size() >= 2:
		cz = (float(cross[0]["z"]) + float(cross[1]["z"])) * 0.5
	if cz < main_len - 10.0:
		_lot("church", main_x + 22.0, cz, -90.0, 15.0)
		_lot("watertower", main_x - 26.0, cz, 0.0, 6.0)
	# Casas ao longo das transversais
	var dens := r.randf_range(0.65, 0.95)
	for c in cross:
		var cz2: float = c["z"]
		var half2: float = c["half"]
		var skip := 40.0 if cz2 < 125.0 else 22.0
		var kx := 0
		while float(kx) * 26.0 < half2 - 12.0:
			for sgn in ([1, -1] if kx != 0 else [1]):
				var x: float = main_x + float(kx * sgn) * 26.0
				if absf(x - main_x) < skip:
					continue
				if r.randf() < dens:
					_lot("house", x, cz2 - 14.0, 0.0, 8.0)
				if r.randf() < dens:
					_lot("house", x, cz2 + 14.0, 180.0, 8.0)
			kx += 1
	# Casas ao longo da Rua Principal depois da última transversal
	var hz: float = (float(cross[cross.size() - 1]["z"]) + 34.0) if not cross.is_empty() else first_z
	while hz < main_len - 8.0:
		if r.randf() < dens:
			_lot("house", main_x + 17.0, hz, -90.0, 8.0)
		if r.randf() < dens:
			_lot("house", main_x - 17.0, hz, 90.0, 8.0)
		hz += 26.0
	# Estradinhas de terra com fazendas ao norte
	var fxs: Array = []
	var tries := 0
	var n_farms := r.randi_range(2, 3)
	while fxs.size() < n_farms and tries < 40:
		tries += 1
		var fx := r.randf_range(60.0, 210.0) * (1.0 if r.randf() < 0.5 else -1.0)
		var okx := absf(fx - main_x) > 45.0
		for o in fxs:
			if absf(float(o) - fx) < 70.0:
				okx = false
		if okx:
			fxs.append(fx)
	var field_cols := [Color(0.42, 0.40, 0.18), Color(0.30, 0.38, 0.16), Color(0.36, 0.30, 0.15), Color(0.45, 0.42, 0.22)]
	for fx2 in fxs:
		var fxv: float = fx2
		_roads.append({"h": false, "c": fxv, "a": -350.0, "b": 8.0, "w": 4.0, "col": GRAVEL, "t": 0.03, "dash": false})
		var s := 1.0 if r.randf() < 0.5 else -1.0
		var za := r.randf_range(-70.0, -170.0)
		_lot("farmhouse", fxv + s * 16.0, za, -s * 90.0, 9.0)
		_lot("barn", fxv + s * 30.0, za - 26.0, -s * 90.0, 12.0)
		_lot("silo", fxv + s * 42.0, za - 44.0, 0.0, 4.0)
		_lot("field", fxv + s * 58.0, za + r.randf_range(-20.0, 20.0), 0.0, 32.0, {"w": r.randf_range(46.0, 62.0), "d": r.randf_range(56.0, 72.0), "col": field_cols[r.randi() % field_cols.size()]})
	# Casas isoladas na rodovia e cabanas remotas
	var placed: Array = []
	var n_hw := r.randi_range(4, 7)
	tries = 0
	while placed.size() < n_hw and tries < 60:
		tries += 1
		var hx := r.randf_range(70.0, 300.0) * (1.0 if r.randf() < 0.5 else -1.0) + main_x * 0.0
		var okh := true
		for o2 in placed:
			if absf(float(o2) - hx) < 48.0:
				okh = false
		if okh:
			placed.append(hx)
			if r.randf() < 0.5:
				_lot("house", hx, -8.0, 0.0, 8.0)
			else:
				_lot("house", hx, 28.0, 180.0, 8.0)
	for i in r.randi_range(2, 4):
		var rx := r.randf_range(120.0, 300.0) * (1.0 if r.randf() < 0.5 else -1.0)
		var rz := r.randf_range(-300.0, -120.0)
		_lot("house", rx, rz, r.randf_range(0.0, 360.0), 8.0)


func _index_lots() -> void:
	for lot in _lots:
		var ci := roundi(float(lot["x"]) / CHUNK)
		var cj := roundi(float(lot["z"]) / CHUNK)
		var k := key_of(clampi(ci, -GRID, GRID), clampi(cj, -GRID, GRID))
		if not _lots_by_chunk.has(k):
			_lots_by_chunk[k] = []
		_lots_by_chunk[k].append(lot)


func _lot(type: String, x: float, z: float, yaw: float, r: float, extra: Dictionary = {}) -> void:
	var sd := hash("%s%d%d" % [type, int(x), int(z)])
	if type == "house":
		var jr := RandomNumberGenerator.new()
		jr.seed = sd
		x += jr.randf_range(-3.0, 3.0)
		z += jr.randf_range(-2.0, 2.0)
		yaw += jr.randf_range(-5.0, 5.0)
	_lots.append({"type": type, "x": x, "z": z, "yaw": yaw, "r": r, "extra": extra, "seed": hash("%s%d%d" % [type, int(x), int(z)])})


# --- Quais chunks ficam carregados ---

func _chunk_of(pos: Vector3) -> Vector2i:
	return Vector2i(clampi(roundi(pos.x / CHUNK), -GRID, GRID), clampi(roundi(pos.z / CHUNK), -GRID, GRID))


func _update_desired(force: bool) -> void:
	var c := _chunk_of(player.global_position)
	if c == _last_center and not force:
		return
	_last_center = c
	var wanted: Array = []
	for di in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
		for dj in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			var i := c.x + di
			var j := c.y + dj
			if absi(i) > GRID or absi(j) > GRID:
				continue
			var k := key_of(i, j)
			if not _loaded.has(k) and not _queued.has(k) and not (not _job.is_empty() and _job["key"] == k):
				wanted.append(Vector3i(i, j, absi(di) + absi(dj)))
	wanted.sort_custom(func(a, b): return a.z < b.z)
	for w in wanted:
		var k2 := key_of(w.x, w.y)
		_queue.append(k2)
		_queued[k2] = Vector2i(w.x, w.y)
	for k3 in _loaded.keys():
		var parts: PackedStringArray = k3.split(",")
		if maxi(absi(int(parts[0]) - c.x), absi(int(parts[1]) - c.y)) > KEEP_RADIUS:
			_unload(k3)


func _snapshot(node: Node3D) -> Dictionary:
	var st := {"cont": {}, "pick": [], "zom": 0}
	for ch in node.get_children():
		if ch.has_meta("idx") and ch.get("opened") == true:
			st["cont"][int(ch.get_meta("idx"))] = {"opened": true, "contents": ch.contents.duplicate(true)}
		elif ch.is_in_group("pickups"):
			st["pick"].append({"id": ch.item_id, "n": ch.count, "dur": ch.durability, "pos": ch.position})
		elif ch.is_in_group("zombies") and ch.state != ch.State.DEAD:
			st["zom"] = int(st["zom"]) + 1
	return st


func _unload(k: String) -> void:
	var node: Node3D = _loaded[k]
	_state[k] = _snapshot(node)
	_loaded.erase(k)
	node.queue_free()


## Estado de todos os chunks já visitados, pronto para virar JSON.
func export_state() -> Dictionary:
	var out := {}
	for k in _state:
		out[k] = _state[k]
	for k in _loaded:
		out[k] = _snapshot(_loaded[k])
	var res := {}
	for k in out:
		var st: Dictionary = out[k]
		var cont := {}
		for idx in st["cont"]:
			cont[str(idx)] = st["cont"][idx]
		var picks := []
		for p in st["pick"]:
			picks.append({"id": p["id"], "n": p["n"], "dur": p["dur"], "pos": [p["pos"].x, p["pos"].y, p["pos"].z]})
		res[k] = {"cont": cont, "pick": picks, "zom": st["zom"]}
	return res


func import_state(data: Dictionary) -> void:
	_state.clear()
	for k in data:
		var st: Dictionary = data[k]
		var cont := {}
		for idx in st.get("cont", {}):
			cont[int(idx)] = st["cont"][idx]
		var picks := []
		for p in st.get("pick", []):
			var a: Array = p["pos"]
			picks.append({"id": str(p["id"]), "n": int(p["n"]), "dur": float(p["dur"]), "pos": Vector3(a[0], a[1], a[2])})
		_state[k] = {"cont": cont, "pick": picks, "zom": int(st.get("zom", 0))}


# --- Montagem em etapas ---

func _run_jobs(budget_ms: float) -> void:
	var t0 := Time.get_ticks_usec()
	while true:
		if _job.is_empty():
			if _queue.is_empty():
				return
			_start_job(_queue.pop_front())
		var steps: Array = _job["steps"]
		while _job["n"] < steps.size():
			var s: Callable = steps[_job["n"]]
			_job["n"] = int(_job["n"]) + 1
			s.call()
			if float(Time.get_ticks_usec() - t0) / 1000.0 > budget_ms:
				return
		_job = {}
		if float(Time.get_ticks_usec() - t0) / 1000.0 > budget_ms:
			return


func _start_job(k: String) -> void:
	var c: Vector2i = _queued[k]
	_queued.erase(k)
	var node := Node3D.new()
	node.name = "Chunk_%d_%d" % [c.x, c.y]
	add_child(node)
	builder.begin(node)
	var st: Dictionary = _state.get(k, {})
	_restoring = st.has("pick")
	_cur_idx = 0
	_job = {"key": k, "i": c.x, "j": c.y, "node": node, "n": 0, "steps": [], "state": st}
	var steps: Array = _job["steps"]
	steps.append(_step_roads)
	steps.append(_step_dress.bind(hash(k) + 31 + GameManager.world_seed * 7919))
	for lot in _lots_by_chunk.get(k, []):
		steps.append(_step_lot.bind(lot))
	var trees := _tree_count(c.x, c.y)
	var tree_rng := RandomNumberGenerator.new()
	tree_rng.seed = hash(k) + GameManager.world_seed * 104729
	while trees > 0:
		var n := mini(10, trees)
		steps.append(_step_trees.bind(n, tree_rng.randi()))
		trees -= n
	steps.append(_step_cars.bind(hash(k) + 7 + GameManager.world_seed * 31))
	steps.append(_step_loot.bind(hash(k) + 13 + GameManager.world_seed * 17))
	steps.append(_step_zombies)
	steps.append(_step_finish)


func _bounds() -> Rect2:
	return Rect2(float(_job["i"]) * CHUNK - 50.0, float(_job["j"]) * CHUNK - 50.0, CHUNK, CHUNK)


func _step_roads() -> void:
	var rect := _bounds()
	var x0 := rect.position.x
	var z0 := rect.position.y
	var x1 := rect.end.x
	var z1 := rect.end.y
	for r in _roads:
		var horiz: bool = r["h"]
		var c: float = r["c"]
		var half: float = float(r["w"]) * 0.5
		var lo := z0 if horiz else x0
		var hi := z1 if horiz else x1
		if c + half < lo or c - half > hi:
			continue
		var a := maxf(float(r["a"]), x0 if horiz else z0)
		var b := minf(float(r["b"]), x1 if horiz else z1)
		if b <= a:
			continue
		var pl := maxf(c - half, lo)
		var ph := minf(c + half, hi)
		var t: float = r["t"]
		if horiz:
			builder.ground_patch(Vector2(a, pl), Vector2(b, ph), r["col"], t * 0.5, t)
		else:
			builder.ground_patch(Vector2(pl, a), Vector2(ph, b), r["col"], t * 0.5, t)
		if r["dash"]:
			var p := ceilf(a / 6.0) * 6.0
			while p < b:
				if horiz:
					builder.dash(p, c, true)
				else:
					builder.dash(c, p, false)
				p += 6.0


## Terreno vivo: manchas de grama/terra, postes ao longo das ruas, calçadas na cidade, pedras.
func _step_dress(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	builder.rng.seed = seed_value
	var rect := _bounds()
	var near := _near_lots()
	var tones := [Color(0.20, 0.27, 0.14), Color(0.27, 0.32, 0.16), Color(0.31, 0.31, 0.17), Color(0.22, 0.25, 0.13), Color(0.33, 0.28, 0.17)]
	var cell := 20.0
	for ix in 5:
		for iz in 5:
			if rng.randf() < 0.3:
				continue
			var w := rng.randf_range(9.0, 18.0)
			var d := rng.randf_range(9.0, 18.0)
			var cx := rect.position.x + (float(ix) + 0.5) * cell + rng.randf_range(-1.0, 1.0)
			var cz := rect.position.y + (float(iz) + 0.5) * cell + rng.randf_range(-1.0, 1.0)
			if not _is_free(cx, cz, 6.0, near):
				continue
			builder.box(Transform3D.IDENTITY, Vector3(w, 0.012, d), Vector3(cx, 0.006, cz), tones[rng.randi() % tones.size()], false)
	for r in _roads:
		var horiz: bool = r["h"]
		var c: float = r["c"]
		var half: float = float(r["w"]) * 0.5
		var lo := maxf(float(r["a"]), (rect.position.x if horiz else rect.position.y))
		var hi := minf(float(r["b"]), (rect.end.x if horiz else rect.end.y))
		var perp_lo := rect.position.y if horiz else rect.position.x
		var perp_hi := rect.end.y if horiz else rect.end.x
		if hi <= lo or c + half < perp_lo or c - half > perp_hi:
			continue
		if float(r["w"]) < 6.0:
			continue
		var in_town: bool = r["w"] <= 7.0 and not (horiz and float(r["c"]) == 8.0)
		var p := ceilf(lo / 40.0) * 40.0
		var side := 1.0
		while p < hi:
			var off := half + 2.2
			var pos := Vector3(p, 0.0, c + side * off) if horiz else Vector3(c + side * off, 0.0, p)
			if pos.x > rect.position.x and pos.x < rect.end.x and pos.z > rect.position.y and pos.z < rect.end.y:
				builder.pole(pos, horiz)
			side = -side
			p += 40.0
		if in_town and not horiz:
			var a2 := maxf(lo, 30.0)
			if hi > a2:
				for sx in [-1.0, 1.0]:
					var xc: float = c + sx * (half + 0.9)
					builder.box(Transform3D.IDENTITY, Vector3(1.8, 0.07, hi - a2), Vector3(xc, 0.035, (a2 + hi) * 0.5), Color(0.36, 0.35, 0.33), false)
	for n in 5:
		var x := rng.randf_range(rect.position.x + 2.0, rect.end.x - 2.0)
		var z := rng.randf_range(rect.position.y + 2.0, rect.end.y - 2.0)
		if _is_free(x, z, 4.0, near):
			builder.rock(Vector3(x, 0.0, z), rng.randf_range(0.6, 1.6))


func _step_lot(lot: Dictionary) -> void:
	builder.rng.seed = int(lot["seed"])
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(lot["yaw"]))), Vector3(float(lot["x"]), 0.0, float(lot["z"])))
	match str(lot["type"]):
		"start":
			builder.house(xf, 10.0, 8.0, Color(0.78, 0.76, 0.70))
			builder.ground_patch(Vector2(-1.0, -2.0), Vector2(1.0, 5.0), Color(0.35, 0.28, 0.18), 0.015, 0.03)
			builder.box(Transform3D.IDENTITY, Vector3(0.9, 0.5, 0.45), Vector3(7.5, 0.25, -2.0), Color(0.70, 0.15, 0.12))
			builder.container(Transform3D.IDENTITY, "Caixa de ferramentas", "garage", Vector3(7.5, 0.5, -2.0))
			builder.pickup("water_bottle", 1, Vector3(2.5, 0.07, 11.8))
		"truck":
			_spawn_vehicle("truck_start", xf, Color(0.25, 0.48, 0.46), true, 5, true)
		"house":
			builder.house(xf)
		"farmhouse":
			builder.house(xf, 0.0, 0.0, Color(0.88, 0.87, 0.82))
		"gas":
			builder.gas_station(xf)
		"diner":
			builder.diner(xf)
		"pharmacy":
			builder.pharmacy(xf)
		"police":
			builder.police_station(xf)
		"hardware":
			builder.hardware_store(xf)
		"store":
			builder.general_store(xf)
		"church":
			builder.church(xf)
		"barn":
			builder.barn(xf)
		"silo":
			builder.silo(xf)
		"watertower":
			builder.water_tower(xf)
		"field":
			var ex: Dictionary = lot["extra"]
			builder.field(xf, float(ex["w"]), float(ex["d"]), ex["col"])


func _tree_count(i: int, j: int) -> int:
	var cx := float(i) * CHUNK
	var cz := float(j) * CHUNK
	if absf(cx) <= 100.0 and cz >= 100.0 and cz <= 300.0:
		return 6  # cidade
	if (cx < -100.0 and cz < 0.0) or (cx > 100.0 and cz < -50.0) or cz >= 250.0:
		return 38  # mata
	return 16


## Livre de estradas e de terrenos de prédios (com folga `margin`)?
func _is_free(x: float, z: float, margin: float, near: Array) -> bool:
	for r in _roads:
		var half: float = float(r["w"]) * 0.5 + margin
		if r["h"]:
			if absf(z - float(r["c"])) < half and x > float(r["a"]) - margin and x < float(r["b"]) + margin:
				return false
		else:
			if absf(x - float(r["c"])) < half and z > float(r["a"]) - margin and z < float(r["b"]) + margin:
				return false
	for lot in near:
		var dx := x - float(lot["x"])
		var dz := z - float(lot["z"])
		var rr := float(lot["r"]) + margin
		if dx * dx + dz * dz < rr * rr:
			return false
	return true


func _near_lots() -> Array:
	var rect := _bounds().grow(40.0)
	var out: Array = []
	for lot in _lots:
		if rect.has_point(Vector2(float(lot["x"]), float(lot["z"]))):
			out.append(lot)
	return out


func _step_trees(n: int, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	builder.rng.seed = seed_value
	var rect := _bounds()
	var near := _near_lots()
	var placed := 0
	var tries := 0
	while placed < n and tries < n * 6:
		tries += 1
		var x := rng.randf_range(rect.position.x + 2.0, rect.end.x - 2.0)
		var z := rng.randf_range(rect.position.y + 2.0, rect.end.y - 2.0)
		if not _is_free(x, z, 3.0, near):
			continue
		builder.tree(Vector3(x, 0.0, z), rng.randf_range(0.8, 1.35))
		placed += 1


func _step_cars(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var rect := _bounds()
	builder.rng.seed = seed_value
	for r in _roads:
		if float(r["w"]) < 6.0 or rng.randf() > 0.55:
			continue
		var horiz: bool = r["h"]
		var c: float = r["c"]
		var lo := maxf(float(r["a"]), (rect.position.x if horiz else rect.position.y) + 6.0)
		var hi := minf(float(r["b"]), (rect.end.x if horiz else rect.end.y) - 6.0)
		var perp_lo := rect.position.y if horiz else rect.position.x
		var perp_hi := rect.end.y if horiz else rect.end.x
		if hi <= lo or c < perp_lo or c > perp_hi:
			continue
		var along := rng.randf_range(lo, hi)
		var lateral := c + rng.randf_range(-1.6, 1.6)
		var yaw := (90.0 if horiz else 0.0) + (180.0 if rng.randf() < 0.5 else 0.0) + rng.randf_range(-12.0, 12.0)
		var pos := Vector3(along, 0.0, lateral) if horiz else Vector3(lateral, 0.0, along)
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), pos)
		var col: Color = MapBuilder.CAR_COLORS[rng.randi() % MapBuilder.CAR_COLORS.size()]
		var vid := "%s_%d_%d" % [_job["key"], int(pos.x), int(pos.z)]
		if rng.randf() < 0.5:
			_spawn_vehicle(vid, xf, col, false, rng.randi(), false)
		else:
			builder.car(xf, col)


## Carro dirigível dentro do chunk (se já foi levado pelo jogador, não aparece de novo).
func _spawn_vehicle(vid: String, xf: Transform3D, col: Color, is_truck: bool, seed_value: int, friendly: bool) -> void:
	if taken_vehicles.has(vid):
		return
	var v = VehicleScript.new()
	v.setup(vid, col, is_truck, seed_value)
	if friendly:
		v.has_key = true
		v.fuel = maxf(v.fuel, 12.0)
	var node: Node3D = _job["node"]
	node.add_child(v)
	v.global_transform = xf


func _step_loot(seed_value: int) -> void:
	if _restoring:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var rect := _bounds()
	var near := _near_lots()
	var spots := 0
	var tries := 0
	var want := 3 if _tree_count(int(_job["i"]), int(_job["j"])) <= 6 else 2
	while spots < want and tries < 40:
		tries += 1
		var x := rng.randf_range(rect.position.x + 3.0, rect.end.x - 3.0)
		var z := rng.randf_range(rect.position.y + 3.0, rect.end.y - 3.0)
		if not _is_free(x, z, 1.0, near):
			continue
		for e in ItemDB.roll_loot("roadside", rng):
			builder.pickup(str(e["id"]), int(e["n"]), Vector3(x, 0.07, z))
		spots += 1


func _step_zombies() -> void:
	var node: Node3D = _job["node"]
	var st: Dictionary = _job["state"]
	var i: int = _job["i"]
	var j: int = _job["j"]
	var count := 0
	if st.has("zom"):
		count = int(st["zom"])
	else:
		count = roundi((5 if _tree_count(i, j) <= 6 else 2) * float(GameManager.rule_val("pop")))
		if i == 0 and j == 0 and float(GameManager.rule_val("pop")) > 0.0:
			# Dois zumbis dentro da casa inicial
			_spawn_zombie(node, Vector3(-3.0, 0.2, -7.5), false)
			_spawn_zombie(node, Vector3(3.0, 0.2, -7.0), false)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(_job["key"])) + 99 + GameManager.world_seed * 13
	var rect := _bounds()
	var near := _near_lots()
	var tries := 0
	while count > 0 and tries < 80:
		tries += 1
		var x := rng.randf_range(rect.position.x + 4.0, rect.end.x - 4.0)
		var z := rng.randf_range(rect.position.y + 4.0, rect.end.y - 4.0)
		if not _is_free(x, z, 1.5, near):
			continue
		if player != null and Vector2(x, z).distance_to(Vector2(player.global_position.x, player.global_position.z)) < 35.0:
			continue
		_spawn_zombie(node, Vector3(x, 0.2, z), rng.randf() < 0.08)
		count -= 1


func _spawn_zombie(node: Node3D, pos: Vector3, crawl: bool) -> void:
	var z = ZombieScript.new()
	z.crawler = crawl
	z.position = pos
	node.add_child(z)


func _step_finish() -> void:
	builder.finish()
	var k: String = _job["key"]
	_loaded[k] = _job["node"]
	if _restoring:
		for p in _job["state"]["pick"]:
			_spawn_pickup(str(p["id"]), int(p["n"]), float(p["dur"]), p["pos"])


# --- Chamadas do construtor ---

func _on_container(title: String, table: String, pos: Vector3, reach: float) -> void:
	var node: Node3D = _job["node"]
	var c = ContainerScript.new()
	c.title = title
	c.loot_table = table
	c.reach = reach
	c.position = pos
	var idx := _cur_idx
	_cur_idx += 1
	c.set_meta("idx", idx)
	node.add_child(c)
	var st: Dictionary = _job["state"]
	if st.has("cont") and st["cont"].has(idx):
		var saved: Dictionary = st["cont"][idx]
		c.opened = true
		c.contents = saved["contents"]
		if c._marker != null:
			c._marker.queue_free()
			c._marker = null


func _on_pickup(id: String, n: int, pos: Vector3) -> void:
	if _restoring:
		return
	_spawn_pickup(id, n, ItemDB.max_durability_of(id), pos)


func _spawn_pickup(id: String, n: int, dur: float, pos: Vector3) -> void:
	var node: Node3D = _job["node"] if not _job.is_empty() else null
	if node == null:
		return
	var g = GroundItemScript.new()
	g.setup(id, n, dur)
	node.add_child(g)
	g.position = pos
