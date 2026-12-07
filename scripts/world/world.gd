extends Node3D
## Mundo de teste (fatia jogável): chão, estrada, uma casa de dois lados,
## caminhonete, pinheiros, zumbis e o jogador. Tudo montado por código
## com formas simples; os modelos e texturas pintadas à mão entram depois.

const PlayerScript = preload("res://scripts/player/player.gd")
const ZombieScript = preload("res://scripts/world/zombie.gd")
const HordeScript = preload("res://scripts/world/horde_manager.gd")
const EventScript = preload("res://scripts/world/meta_event_director.gd")
const ChunkManagerScript = preload("res://scripts/world/chunk_manager.gd")
const HudScript = preload("res://scripts/ui/hud.gd")
const ContainerScript = preload("res://scripts/world/container.gd")
const GroundItemScript = preload("res://scripts/world/ground_item.gd")
const TimeWeatherScript = preload("res://scripts/world/time_weather.gd")
const UtilitiesScript = preload("res://scripts/world/utilities.gd")
const IndoorScript = preload("res://scripts/world/indoor.gd")

const WORLD_LIMIT := 348.0
const PLAYER_START := Vector3(0.0, 0.2, 14.0)

var _player
var chunks
var _sun: DirectionalLight3D
var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var _time_weather
var _hills: Node3D
var _save: Dictionary = {}  # dados do save sendo aplicados (vazio = jogo novo)


func _process(_d: float) -> void:
	# O horizonte acompanha o jogador (fica sempre no limite da névoa)
	if _hills != null and _player != null and is_instance_valid(_player):
		_hills.position = Vector3(_player.global_position.x, 0.0, _player.global_position.z)


func _ready() -> void:
	_build_environment()
	_build_ground()
	_build_boundaries()
	_save = SaveManager.take_pending()
	if not _save.is_empty():
		GameManager.world_seed = int(_save.get("world_seed", 0))
	if _save.is_empty():
		GameManager.roll_utilities()
		Skills.reset()
	else:
		Skills.import_state(_save.get("skills", {}))
		var rs: Dictionary = _save.get("rules", {})
		if not rs.is_empty():
			GameManager.rules = {}
			for k in rs:
				GameManager.rules[k] = int(rs[k])
		_apply_utilities(_save.get("util", {}))
	_spawn_player()
	if not _save.is_empty():
		_apply_player(_save.get("player", {}))
	_spawn_map()
	_spawn_hud()
	_spawn_time_weather()
	if not _save.is_empty():
		_apply_time(_save.get("time", {}))
	if not _save.is_empty():
		_apply_structures(_save.get("structures", []))
	add_child(UtilitiesScript.new())
	var indoor = IndoorScript.new()
	indoor.player = _player
	add_child(indoor)
	SaveManager.world = self
	GameSettings.changed.connect(_apply_settings)
	_apply_settings()
	GameManager.change_state(GameManager.State.IN_GAME)


func _on_pause_pressed() -> void:
	if GameManager.state == GameManager.State.IN_GAME:
		GameManager.change_state(GameManager.State.PAUSED)


func _on_player_died() -> void:
	SaveManager.delete_save()  # morreu: o save some (a morte é de verdade)
	GameManager.change_state(GameManager.State.PLAYER_DEAD)


func _exit_tree() -> void:
	if SaveManager.world == self:
		SaveManager.world = null


# --- Save / load ---

func collect_save() -> Dictionary:
	if _player == null or _player.dead or chunks == null:
		return {}
	var p = _player
	var inv: Array = []
	for e in p.inventory.entries:
		inv.append({"uid": int(e["uid"]), "id": str(e["id"]), "n": int(e["n"]), "dur": float(e["dur"]), "mag": int(e.get("mag", 0)), "worn": bool(e.get("worn", false)), "born": float(e.get("born", GameManager.game_hours))})
	var b = p.body
	var data := {
		"player": {
			"pos": SaveManager.vec(p.global_position), "yaw": p.rig.yaw,
			"health": p.health, "energy": p.energy, "stamina": p.stamina, "hunger": p.hunger, "thirst": p.thirst,
			"wetness": p.wetness, "kills": GameManager.kills,
			"inv": inv, "equipped": p.inventory.equipped_uid, "next_uid": p.inventory._next_uid,
			"hotbar": p.hotbar,
			"body": {"wounds": b.wounds, "fractures": b.fractures, "splint": b.splint_timer,
				"infection": b.infection, "bite": b.bite_timer, "painkiller": b.painkiller_time},
		},
		"chunks": chunks.export_state(),
		"explored": Marshalls.raw_to_base64(chunks.explored),
	}
	var sts: Array = []
	for st in get_tree().get_nodes_in_group("structures"):
		sts.append(st.save_data())
	data["structures"] = sts
	var vs: Array = []
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v._claimed:
			vs.append(v.save_data())
	data["vehicles"] = vs
	data["taken"] = chunks.taken_vehicles.keys()
	data["rules"] = GameManager.rules
	data["world_seed"] = GameManager.world_seed
	data["skills"] = Skills.export_state()
	data["util"] = {"pod": GameManager.power_off_day, "wod": GameManager.water_off_day, "taps": GameManager.drained_taps.keys()}
	if _time_weather != null:
		data["time"] = {"hour": _time_weather.hour, "day": _time_weather.day, "weather": _time_weather.weather,
			"weather_timer": _time_weather._weather_timer}
	return data


func _apply_player(d: Dictionary) -> void:
	var p = _player
	p.position = SaveManager.unvec(d.get("pos"))
	p.rig.yaw = float(d.get("yaw", 0.0))
	p.health = float(d.get("health", 100.0))
	p.energy = float(d.get("energy", 100.0))
	p.stamina = float(d.get("stamina", 100.0))
	p.hunger = float(d.get("hunger", 100.0))
	p.thirst = float(d.get("thirst", 100.0))
	p.wetness = float(d.get("wetness", 0.0))
	GameManager.kills = int(d.get("kills", 0))
	var inv = p.inventory
	inv.entries.clear()
	for e in d.get("inv", []):
		inv.entries.append({"uid": int(e["uid"]), "id": str(e["id"]), "n": int(e["n"]), "dur": float(e["dur"]), "mag": int(e.get("mag", 0)), "worn": bool(e.get("worn", false)), "born": float(e.get("born", GameManager.game_hours))})
	inv._next_uid = int(d.get("next_uid", 1))
	var hb: Array = d.get("hotbar", [])
	for i in mini(hb.size(), p.hotbar.size()):
		p.hotbar[i] = int(hb[i])
	inv.equipped_uid = int(d.get("equipped", 0))
	inv.changed.emit()
	var bd: Dictionary = d.get("body", {})
	var body = p.body
	body.wounds = bd.get("wounds", [])
	var fr: Dictionary = bd.get("fractures", {})
	body.fractures = {"arms": int(fr.get("arms", 0)), "legs": int(fr.get("legs", 0))}
	var sp: Dictionary = bd.get("splint", {})
	body.splint_timer = {"arms": float(sp.get("arms", 0.0)), "legs": float(sp.get("legs", 0.0))}
	body.infection = float(bd.get("infection", 0.0))
	body.bite_timer = float(bd.get("bite", -1.0))
	body.painkiller_time = float(bd.get("painkiller", 0.0))


func _apply_utilities(d: Dictionary) -> void:
	GameManager.power_off_day = int(d.get("pod", 5))
	GameManager.water_off_day = int(d.get("wod", 3))
	GameManager.drained_taps.clear()
	for k in d.get("taps", []):
		GameManager.drained_taps[str(k)] = true


func _apply_vehicles(list: Array) -> void:
	var VehicleScript = preload("res://scripts/world/vehicle.gd")
	for d in list:
		var v = VehicleScript.new()
		var c: Array = d["color"]
		v.setup(str(d["id"]), Color(c[0], c[1], c[2]), bool(d["truck"]), 1)
		if d.has("model"):
			v.model_idx = int(d["model"])
		v.fuel = float(d["fuel"])
		v.hp = float(d["hp"])
		v.has_key = bool(d["key"])
		v._claimed = true
		add_child(v)
		v.global_position = SaveManager.unvec(d["pos"])
		v.rotation.y = float(d["yaw"])
		if bool(d.get("opened", false)):
			v.trunk.opened = true
			v.trunk.contents = d.get("contents", [])
			if v.trunk._marker != null:
				v.trunk._marker.queue_free()
				v.trunk._marker = null


func _apply_structures(list: Array) -> void:
	var StructureScript = preload("res://scripts/world/structure.gd")
	for d in list:
		if not StructureScript.KINDS.has(str(d["kind"])):
			continue
		var st = StructureScript.new()
		st.setup(str(d["kind"]), float(d["hp"]), float(d.get("fuel", -1.0)))
		add_child(st)
		st.global_position = SaveManager.unvec(d["pos"])
		st.rotation.y = float(d["yaw"])


func _apply_time(d: Dictionary) -> void:
	if d.is_empty():
		return
	_time_weather.hour = float(d.get("hour", 17.5))
	_time_weather.day = int(d.get("day", 1))
	_time_weather._weather_timer = float(d.get("weather_timer", 3.0))
	_time_weather.set_weather(int(d.get("weather", _time_weather.weather)))
	_time_weather._update_utilities(false)


# --- Ambiente e luz (entardecer nublado) ---

func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.20, 0.27, 0.36)
	sky_mat.sky_horizon_color = Color(0.85, 0.55, 0.35)
	sky_mat.ground_horizon_color = Color(0.45, 0.35, 0.30)
	sky_mat.ground_bottom_color = Color(0.12, 0.12, 0.13)
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# A cor do ambiente é atualizada pelo ciclo dia/noite (time_weather.gd)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.55)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.55, 0.50, 0.50)
	env.fog_density = 0.012
	env.glow_intensity = 0.8
	env.glow_hdr_threshold = 1.0

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.72, 0.5)
	sun.light_energy = 1.1
	sun.rotation_degrees = Vector3(-18.0, -50.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 50.0
	add_child(sun)

	_sun = sun
	_env = env
	_sky_mat = sky_mat


## Sombras e bloom seguem as configurações do jogador.
func _apply_settings() -> void:
	if _sun == null or _env == null:
		return
	var level := clampi(GameSettings.shadows, 0, 3)
	_sun.shadow_enabled = level > 0
	_sun.directional_shadow_max_distance = GameSettings.SHADOW_DISTANCE_M[level]
	_env.glow_enabled = GameSettings.bloom


func _spawn_time_weather() -> void:
	_time_weather = TimeWeatherScript.new()
	add_child(_time_weather)
	_time_weather.setup(_sun, _env, _sky_mat, _player)


# --- Terreno ---

func _build_ground() -> void:
	# Chão único; estradas, prédios e árvores vêm dos chunks (chunk_manager.gd)
	_add_box(self, Vector3(1400.0, 1.0, 1400.0), Vector3(0.0, -0.5, 0.0), Color(0.24, 0.29, 0.17))
	_build_hills()


## Colinas e mata no horizonte (sem colisão, fora do limite do mapa) para quebrar a linha reta.
func _build_hills() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var cols := [Color(0.12, 0.20, 0.10), Color(0.16, 0.24, 0.11), Color(0.10, 0.17, 0.10)]
	_hills = Node3D.new()
	add_child(_hills)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols_a := PackedColorArray()
	var idx := PackedInt32Array()
	for i in 40:
		var a := TAU * float(i) / 40.0 + r.randf_range(-0.05, 0.05)
		var dist := r.randf_range(165.0, 185.0)
		var h := r.randf_range(12.0, 30.0)
		var rad := r.randf_range(26.0, 48.0)
		var c := CylinderMesh.new()
		c.top_radius = rad * 0.25
		c.bottom_radius = rad
		c.height = h
		c.radial_segments = 8
		c.rings = 1
		var arrs := c.get_mesh_arrays()
		var col: Color = cols[r.randi() % cols.size()]
		var off := Vector3(cos(a) * dist, h * 0.5 - 1.0, sin(a) * dist)
		var base := verts.size()
		var cv: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
		var cn: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL]
		var ci: PackedInt32Array = arrs[Mesh.ARRAY_INDEX]
		for k in cv.size():
			verts.append(cv[k] + off)
			norms.append(cn[k])
			cols_a.append(col)
		for k in ci.size():
			idx.append(base + ci[k])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols_a
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var m := MeshInstance3D.new()
	m.mesh = am
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hills.add_child(m)


func _build_boundaries() -> void:
	# Paredes invisíveis para o jogador não sair do mapa de teste.
	var half := WORLD_LIMIT
	var specs := [
		[Vector3(half * 2.0, 6.0, 1.0), Vector3(0.0, 3.0, -half)],
		[Vector3(half * 2.0, 6.0, 1.0), Vector3(0.0, 3.0, half)],
		[Vector3(1.0, 6.0, half * 2.0), Vector3(-half, 3.0, 0.0)],
		[Vector3(1.0, 6.0, half * 2.0), Vector3(half, 3.0, 0.0)],
	]
	for s in specs:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = s[0]
		cs.shape = shape
		body.add_child(cs)
		body.position = s[1]
		add_child(body)


# --- Casa ---

func _add_container(parent: Node3D, title: String, table: String, pos: Vector3, reach: float = 2.4) -> void:
	var c = ContainerScript.new()
	c.title = title
	c.loot_table = table
	c.reach = reach
	c.position = pos
	parent.add_child(c)


func _add_ground(parent: Node3D, id: String, n: int, pos: Vector3) -> void:
	var g = GroundItemScript.new()
	g.setup(id, n, ItemDB.max_durability_of(id))
	parent.add_child(g)
	g.position = pos


# --- Jogador, zumbis e HUD ---

func _spawn_player() -> void:
	_player = PlayerScript.new()
	_player.position = PLAYER_START
	_player.died.connect(_on_player_died)
	add_child(_player)


func _spawn_map() -> void:
	# Mapa por chunks + hordas dinâmicas
	chunks = ChunkManagerScript.new()
	chunks.name = "Chunks"
	add_child(chunks)
	if not _save.is_empty():
		chunks.import_state(_save.get("chunks", {}))
		if _save.has("explored"):
			chunks.explored = Marshalls.base64_to_raw(str(_save["explored"]))
		for tid in _save.get("taken", []):
			chunks.taken_vehicles[str(tid)] = true
	chunks.setup(_player)
	if not _save.is_empty():
		_apply_vehicles(_save.get("vehicles", []))
	# Dois rastejadores perto do início (só em jogo novo)
	if _save.is_empty():
		_add_zombie(Vector3(18.0, 0.2, 18.0), true)
	var hm := HordeScript.new()
	hm.player = _player
	add_child(hm)
	var ev := EventScript.new()
	ev.player = _player
	ev.horde = hm
	add_child(ev)


func _add_zombie(pos: Vector3, crawl: bool = false) -> void:
	var z := ZombieScript.new()
	z.crawler = crawl
	z.position = pos
	add_child(z)


func _spawn_hud() -> void:
	var hud = HudScript.new()
	add_child(hud)
	hud.player = _player
	_player.bind_controls(hud.controls)
	hud.controls.pause_pressed.connect(_on_pause_pressed)
	_player.container_opened.connect(hud.open_inventory)
	_player.inventory_requested.connect(hud.open_inventory)
	_player.map_requested.connect(hud.open_map)


# --- Auxiliares ---

func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.92
	return m


func _add_box(parent: Node, size: Vector3, pos: Vector3, color: Color, collide: bool = true, rot_deg: Vector3 = Vector3.ZERO) -> Node3D:
	var holder: Node3D
	if collide:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		holder = body
	else:
		holder = Node3D.new()
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = _mat(color)
	holder.add_child(mi)
	holder.position = pos
	holder.rotation_degrees = rot_deg
	parent.add_child(holder)
	return holder
