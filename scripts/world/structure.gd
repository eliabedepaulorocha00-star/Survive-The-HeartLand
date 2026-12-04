extends StaticBody3D
## Estruturas que o jogador constrói: barricada, parede e fogueira.
## Barricada/parede bloqueiam (jogador e zumbis) e têm vida: zumbis batem nelas quando estão no caminho.
## A fogueira ilumina, seca a roupa de quem está perto e gasta combustível (tábuas).

## tipo -> dados. cost = materiais; needs = ferramentas (um item de cada "a|b"); size = caixa de colisão.
const KINDS := {
	"barricade": {"name": "Barricada de tábuas", "cost": [["plank", 2], ["nails", 3]], "needs": ["hammer"], "hp": 160.0, "size": Vector3(2.2, 1.5, 0.22), "blocks": true},
	"wall": {"name": "Parede de madeira", "cost": [["plank", 4], ["nails", 6]], "needs": ["hammer"], "hp": 320.0, "size": Vector3(3.0, 2.4, 0.24), "blocks": true},
	"rain_barrel": {"name": "Coletor de chuva", "cost": [["plank", 3], ["nails", 4]], "needs": ["hammer"], "hp": 90.0, "size": Vector3(0.9, 1.1, 0.9), "blocks": true},
	"campfire": {"name": "Fogueira", "cost": [["plank", 2]], "needs": ["lighter|matches"], "hp": 40.0, "size": Vector3(0.9, 0.5, 0.9), "blocks": false},
}
const FUEL_START := 360.0  # segundos
const FUEL_PER_PLANK := 180.0
const FUEL_MAX := 900.0
const BARREL_MAX := 10.0  # garrafas de água

var kind: String = "barricade"
var hp: float = 100.0
var fuel: float = 0.0
var blocks: bool = true

var _light: OmniLight3D
var _flames: Array = []
var _t: float = 0.0
var _noise_t: float = 12.0


static func make_visual(k: String) -> Node3D:
	var root := Node3D.new()
	var wood := Color(0.42, 0.30, 0.18)
	var dark := Color(0.30, 0.21, 0.13)
	match k:
		"barricade":
			for i in 4:
				_box(root, Vector3(2.2, 0.22, 0.08), Vector3(0, 0.25 + i * 0.36, 0.0), wood if i % 2 == 0 else dark, Vector3(0, 0, (i - 1.5) * 1.5))
			for sx in [-0.85, 0.85]:
				_box(root, Vector3(0.14, 1.5, 0.14), Vector3(sx, 0.75, -0.06), dark)
		"wall":
			for i in 8:
				_box(root, Vector3(3.0, 0.3, 0.1), Vector3(0, 0.15 + i * 0.3, 0.0), wood if i % 2 == 0 else dark)
			for sx in [-1.35, 0.0, 1.35]:
				_box(root, Vector3(0.16, 2.4, 0.16), Vector3(sx, 1.2, -0.08), dark)
		"rain_barrel":
			var bar := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.42
			cyl.bottom_radius = 0.4
			cyl.height = 1.0
			bar.mesh = cyl
			var bm2 := StandardMaterial3D.new()
			bm2.albedo_color = Color(0.32, 0.36, 0.40)
			bm2.roughness = 0.6
			bar.material_override = bm2
			bar.position = Vector3(0, 0.5, 0)
			root.add_child(bar)
			for hy in [0.25, 0.75]:
				_box(root, Vector3(0.86, 0.05, 0.86), Vector3(0, hy, 0), Color(0.2, 0.2, 0.22))
		"campfire":
			for i in 8:
				var a := TAU * i / 8.0
				var st := _box(root, Vector3(0.18, 0.12, 0.14), Vector3(cos(a) * 0.42, 0.06, sin(a) * 0.42), Color(0.45, 0.45, 0.45))
				st.rotation.y = -a
			for i in 3:
				var lg := _box(root, Vector3(0.7, 0.1, 0.1), Vector3(0, 0.12 + (i % 2) * 0.08, 0), dark)
				lg.rotation.y = i * PI / 3.0
	return root


static func _box(parent: Node3D, size: Vector3, pos: Vector3, col: Color, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.95
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


## Deixa o visual translúcido (verde = pode colocar, vermelho = não pode).
static func tint_ghost(node: Node, ok: bool) -> void:
	for ch in node.get_children():
		if ch is MeshInstance3D:
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.2, 0.9, 0.3, 0.45) if ok else Color(0.95, 0.2, 0.15, 0.45)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			ch.material_override = m
		tint_ghost(ch, ok)


func setup(k: String, health: float = -1.0, fuel_left: float = -1.0) -> void:
	kind = k
	var d: Dictionary = KINDS[k]
	hp = float(d["hp"]) if health < 0.0 else health
	blocks = bool(d["blocks"])
	if fuel_left >= 0.0:
		fuel = fuel_left
	else:
		fuel = FUEL_START if k == "campfire" else 0.0


func _ready() -> void:
	add_to_group("structures")
	var d: Dictionary = KINDS[kind]
	var size: Vector3 = d["size"]
	if blocks:
		collision_layer = 1
		collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		cs.position.y = size.y * 0.5
		add_child(cs)
	else:
		collision_layer = 0
		collision_mask = 0
	add_child(make_visual(kind))
	if kind == "campfire":
		add_to_group("fires")
		_build_flames()
		_crackle = AudioManager.loop_3d("fire", -12.0, 3.0, 28.0)
		_crackle.autoplay = false
		add_child(_crackle)
	elif kind == "rain_barrel":
		_build_water()


var _crackle: AudioStreamPlayer3D
var _water: MeshInstance3D
var _roof_t: float = 0.0
var _open_sky: bool = true


func _build_water() -> void:
	_water = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.38
	cm.bottom_radius = 0.38
	cm.height = 0.05
	_water.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.25, 0.45, 0.65, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.1
	m.metallic = 0.3
	_water.material_override = m
	add_child(_water)
	_update_water()


func _update_water() -> void:
	if _water == null:
		return
	_water.visible = fuel > 0.1
	_water.position = Vector3(0, 0.1 + 0.8 * (fuel / BARREL_MAX), 0)


func _build_flames() -> void:
	for i in 3:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.13 - i * 0.025
		cm.height = 0.5 - i * 0.1
		mi.mesh = cm
		var m := StandardMaterial3D.new()
		var c := Color(1.0, 0.45 + i * 0.2, 0.1)
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 2.0
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = m
		mi.position = Vector3((i - 1) * 0.07, 0.3, (i % 2) * 0.05)
		add_child(mi)
		_flames.append(mi)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.6, 0.25)
	_light.omni_range = 11.0
	_light.light_energy = 2.0
	_light.position = Vector3(0, 0.8, 0)
	add_child(_light)


func lit() -> bool:
	return kind == "campfire" and fuel > 0.0


func _process(delta: float) -> void:
	if kind == "rain_barrel":
		_process_barrel(delta)
		return
	if kind != "campfire":
		return
	_t += delta
	var on := fuel > 0.0
	if _crackle != null and on != _crackle.playing:
		if on:
			_crackle.play()
		else:
			_crackle.stop()
	if on:
		fuel = maxf(0.0, fuel - delta)
	for i in _flames.size():
		var f: MeshInstance3D = _flames[i]
		f.visible = on
		f.scale = Vector3(1.0, 0.8 + 0.35 * sin(_t * (9.0 + i * 3.0) + i), 1.0)
	if _light != null:
		_light.visible = on
		if on:
			_light.light_energy = 1.7 + 0.5 * sin(_t * 13.0) * sin(_t * 7.3)
	if on:
		_noise_t -= delta
		if _noise_t <= 0.0:
			_noise_t = 25.0
			GameManager.emit_sound(global_position, 14.0)  # luz e fumaça chamam atenção
		# Seca e aquece quem está por perto
		var p = get_tree().get_first_node_in_group("player")
		if p != null and global_position.distance_to(p.global_position) < 5.0:
			p.wetness = maxf(0.0, p.wetness - 0.04 * delta)


func _process_barrel(delta: float) -> void:
	_roof_t -= delta
	if _roof_t <= 0.0:
		_roof_t = 1.5
		var from := global_position + Vector3(0, 1.3, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, 14, 0), 1 | 8)
		_open_sky = get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	if _open_sky and GameManager.rain_amount > 0.1 and fuel < BARREL_MAX:
		fuel = minf(BARREL_MAX, fuel + GameManager.rain_amount * delta / 25.0)  # ~1 garrafa a cada 25 s de chuva
		_update_water()


## Dano de zumbis (e de qualquer coisa). Devolve true se a estrutura quebrou.
func damage(amount: float) -> bool:
	hp -= amount
	if hp <= 0.0:
		AudioManager.play_at("wood_break", global_position + Vector3(0, 0.8, 0), 0.0)
		queue_free()
		return true
	return false


func title() -> String:
	return str(KINDS[kind]["name"])


## Ação do jogador (botão AÇÃO perto). Fogueira: coloca tábua como combustível. Resto: desmonta.
func interact(player) -> void:
	if kind == "rain_barrel":
		var bottles := int(floor(fuel))
		if bottles <= 0:
			GameManager.notify("O coletor está vazio. Ele enche quando chove.")
		elif player.inventory.count("bottle_empty") <= 0:
			GameManager.notify("Coletor: %d garrafa(s) de água da chuva. Traga garrafas vazias." % bottles)
		else:
			player.inventory.consume_one("bottle_empty")
			if player.inventory.add("dirty_water", 1) <= 0:
				player.inventory.add("bottle_empty", 1)
				GameManager.notify("Mochila pesada demais.")
				return
			fuel -= 1.0
			_update_water()
			AudioManager.play("pickup", -6.0, 0.55)
			GameManager.notify("Encheu uma garrafa de água da chuva. Ferva antes de beber.")
		return
	if kind == "campfire":
		if player.inventory.count("plank") > 0 and fuel < FUEL_MAX:
			player.inventory.consume_one("plank")
			fuel = minf(FUEL_MAX, fuel + FUEL_PER_PLANK)
			AudioManager.play("pickup", -6.0, 0.7)
			GameManager.notify("Fogueira abastecida (%d min)." % int(ceilf(fuel / 60.0)))
		elif fuel <= 0.0 and (player.inventory.count("lighter") > 0 or player.inventory.count("matches") > 0) and player.inventory.count("plank") == 0:
			GameManager.notify("Sem combustível. Precisa de uma tábua.")
		else:
			GameManager.notify("Fogueira: %d min de combustível." % int(ceilf(fuel / 60.0)))
		return
	# desmontar devolve metade do material
	for c in KINDS[kind]["cost"]:
		var n: int = int(floor(int(c[1]) * 0.5))
		if n > 0:
			player._give_or_drop(str(c[0]), n)
	AudioManager.play("hit", -4.0, 1.3)
	GameManager.notify("Você desmontou: %s." % title())
	queue_free()


func save_data() -> Dictionary:
	return {"kind": kind, "pos": SaveManager.vec(global_position), "yaw": rotation.y, "hp": hp, "fuel": fuel}
