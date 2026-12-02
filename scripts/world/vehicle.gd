extends CharacterBody3D
## Carro dirigível (física arcade): combustível, motor com vida, ligação direta, atropelamento.
## O jogador entra pelo botão de ação; o carro leva a câmera junto (o jogador fica escondido dentro).

const ContainerScript = preload("res://scripts/world/container.gd")

const MAX_SPEED := 17.0
const MAX_REVERSE := 5.0
const MAX_HP := 200.0
const TANK := 45.0
const GRAVITY := 22.0
const CAN_LITERS := 14.0

var vid: String = ""
var fuel: float = 0.0
var hp: float = MAX_HP
var has_key: bool = false
var truck: bool = false
var color: Color = Color(0.5, 0.2, 0.2)
var driver = null
var speed: float = 0.0
var engine_on: bool = false
var trunk: Node3D
var _noise_t: float = 0.0
var _hotwire_t: float = -1.0
var _engine_audio: AudioStreamPlayer3D
var _lights: SpotLight3D
var _hud: CanvasLayer
var _hud_label: Label
var _dyaw: float = 0.0
var _claimed: bool = false


func setup(id: String, c: Color, is_truck: bool, seed_value: int) -> void:
	vid = id
	color = c
	truck = is_truck
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	fuel = r.randf_range(0.0, 20.0) if r.randf() > 0.3 else 0.0
	has_key = r.randf() < 0.3
	hp = MAX_HP * r.randf_range(0.6, 1.0)


func _ready() -> void:
	add_to_group("vehicles")
	collision_layer = 1
	collision_mask = 1
	_build_body()
	trunk = ContainerScript.new()
	trunk.title = "Caçamba" if truck else "Porta-malas do carro"
	trunk.loot_table = "vehicle"
	trunk.reach = 2.8
	trunk.position = Vector3(0.0, 1.2, 1.9)
	add_child(trunk)
	_engine_audio = AudioStreamPlayer3D.new()
	var snd: Array = AudioManager._sounds.get("engine", [])
	if not snd.is_empty():
		_engine_audio.stream = snd[0]
	_engine_audio.unit_size = 14.0
	_engine_audio.volume_db = -6.0
	add_child(_engine_audio)
	_lights = SpotLight3D.new()
	_lights.position = Vector3(0.0, 0.9, -2.2)
	_lights.rotation_degrees = Vector3(-4.0, 0.0, 0.0)
	_lights.spot_range = 28.0
	_lights.spot_angle = 38.0
	_lights.light_energy = 2.2
	_lights.visible = false
	add_child(_lights)


var _mv := PackedVector3Array()
var _mn := PackedVector3Array()
var _mc := PackedColorArray()
var _mi := PackedInt32Array()


func _merge(arrs: Array, t: Transform3D, col: Color) -> void:
	var base := _mv.size()
	var cv: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
	var cn: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL]
	var ci: PackedInt32Array = arrs[Mesh.ARRAY_INDEX]
	for k in cv.size():
		_mv.append(t * cv[k])
		_mn.append(t.basis * cn[k])
		_mc.append(col)
	for k in ci.size():
		_mi.append(base + ci[k])


func _mesh_box(size: Vector3, pos: Vector3, col: Color) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	_merge(bm.get_mesh_arrays(), Transform3D(Basis(), pos), col)


func _build_body() -> void:
	var glass := Color(0.07, 0.09, 0.11)
	if truck:
		_mesh_box(Vector3(2.0, 0.9, 4.6), Vector3(0.0, 0.85, 0.0), color)
		_mesh_box(Vector3(1.9, 0.8, 1.8), Vector3(0.0, 1.7, -0.5), color.darkened(0.1))
		_mesh_box(Vector3(1.92, 0.45, 1.6), Vector3(0.0, 1.75, -0.5), glass)
	else:
		_mesh_box(Vector3(1.9, 0.8, 4.3), Vector3(0.0, 0.75, 0.0), color)
		_mesh_box(Vector3(1.7, 0.7, 2.2), Vector3(0.0, 1.45, -0.2), color.darkened(0.15))
		_mesh_box(Vector3(1.72, 0.45, 2.0), Vector3(0.0, 1.5, -0.2), glass)
	_mesh_box(Vector3(1.5, 0.12, 0.05), Vector3(0.0, 0.95, -2.18 if not truck else -2.32), Color(1.0, 0.95, 0.7))
	var wx := 1.0 if truck else 0.95
	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.4
	wheel.bottom_radius = 0.4
	wheel.height = 0.28
	wheel.radial_segments = 8
	var wa := wheel.get_mesh_arrays()
	for x in [-wx, wx]:
		for z in [-1.4, 1.4]:
			_merge(wa, Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(x, 0.4, z)), Color(0.06, 0.06, 0.06))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _mv
	arr[Mesh.ARRAY_NORMAL] = _mn
	arr[Mesh.ARRAY_COLOR] = _mc
	arr[Mesh.ARRAY_INDEX] = _mi
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var body_mi := MeshInstance3D.new()
	body_mi.mesh = am
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.8
	body_mi.material_override = m
	body_mi.visibility_range_end = 200.0
	add_child(body_mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.95, 1.3, 4.5 if truck else 4.3)
	cs.shape = sh
	cs.position = Vector3(0.0, 0.65, 0.0)
	add_child(cs)


func title() -> String:
	return "Caminhonete" if truck else "Carro"


func status_text() -> String:
	return "%s - combustível %d L, motor %d%%" % [title(), roundi(fuel), roundi(hp / MAX_HP * 100.0)]


## Chamado pelo jogador ao tocar em AÇÃO perto do carro.
func use(player) -> void:
	if driver != null:
		return
	if fuel < 6.0 and player.inventory.consume_one("gas_can"):
		fuel = minf(TANK, fuel + CAN_LITERS)
		Skills.add_xp("mechanics", 8.0)
		AudioManager.play("pickup", -6.0)
		GameManager.notify("Abasteceu o carro (%d L)" % roundi(fuel))
		return
	if hp <= 0.0:
		GameManager.notify("O motor quebrou de vez.")
		return
	if not has_key:
		if not player.inventory.has_item("screwdriver"):
			GameManager.notify("Sem chave. Uma chave de fenda dá a ligação direta.")
			return
		_hotwire_t = 3.5
		GameManager.notify("Fazendo ligação direta...")
		GameManager.emit_sound(global_position, 18.0)
		set_meta("hot_player", player)
		return
	_enter(player)


func _enter(player) -> void:
	_claim()
	driver = player
	engine_on = fuel > 0.0
	player.begin_driving(self)
	if not engine_on:
		GameManager.notify("Sem combustível. Procure um galão de gasolina.")
	_make_hud()
	_lights.visible = engine_on
	if engine_on:
		_engine_audio.play()


func exit_vehicle() -> void:
	if driver == null:
		return
	var p = driver
	driver = null
	speed = 0.0
	_lights.visible = false
	_engine_audio.stop()
	if _hud != null:
		_hud.queue_free()
		_hud = null
	var side := global_transform.basis.x * -2.2
	p.end_driving(global_position + side + Vector3(0.0, 0.4, 0.0))


## Ao ser usado pela primeira vez o carro sai do chunk e passa a ser do mundo (não some ao descarregar o mapa).
func _claim() -> void:
	if _claimed:
		return
	_claimed = true
	var world := get_tree().current_scene
	if get_parent() != world:
		var xf := global_transform
		get_parent().remove_child(self)
		world.add_child(self)
		global_transform = xf
	var cm = world.get("chunks")
	if cm != null:
		cm.taken_vehicles[vid] = true


func _make_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 5
	_hud_label = Label.new()
	_hud_label.add_theme_font_size_override("font_size", 22)
	_hud_label.add_theme_color_override("font_color", Color(1, 0.95, 0.8))
	_hud_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_hud_label.add_theme_constant_override("shadow_offset_x", 2)
	_hud_label.add_theme_constant_override("shadow_offset_y", 2)
	_hud_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_hud_label.position = Vector2(-200.0, 90.0)
	_hud_label.size = Vector2(400.0, 40.0)
	_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud.add_child(_hud_label)
	add_child(_hud)


func _physics_process(delta: float) -> void:
	if _hotwire_t >= 0.0:
		_hotwire_t -= delta
		if _hotwire_t < 0.0:
			var pl = get_meta("hot_player", null)
			remove_meta("hot_player")
			if pl != null and is_instance_valid(pl) and not pl.dead and pl.global_position.distance_to(global_position) < 4.5:
				if randf() < 0.5 + 0.4 * Skills.f("mechanics"):
					Skills.add_xp("mechanics", 25.0)
					has_key = true
					GameManager.notify("O motor pegou!")
					_enter(pl)
				else:
					Skills.add_xp("mechanics", 6.0)
					GameManager.notify("Não pegou. Tente de novo.")
	var throttle := 0.0
	var steer := 0.0
	if driver != null:
		var v: Vector2 = driver._read_move_input()
		throttle = v.y
		steer = v.x
	var can_run := driver != null and engine_on and fuel > 0.0 and hp > 0.0
	var maxs := MAX_SPEED * (0.55 if hp < MAX_HP * 0.35 else 1.0)
	var target := 0.0
	if can_run:
		if throttle > 0.1:
			target = maxs * throttle
		elif throttle < -0.1:
			target = MAX_REVERSE * throttle
	var rate := 4.0
	if absf(throttle) > 0.1 and can_run:
		rate = 14.0 if (target * speed < 0.0) else 8.0
	elif driver == null:
		rate = 9.0
	speed = move_toward(speed, target, rate * delta)
	_dyaw = 0.0
	if absf(speed) > 0.3:
		_dyaw = -steer * 1.7 * clampf(absf(speed) / 5.0, 0.0, 1.0) * signf(speed) * delta
		rotation.y += _dyaw
	var fwd := -global_transform.basis.z
	velocity.x = fwd.x * speed
	velocity.z = fwd.z * speed
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta
	var before := absf(speed)
	move_and_slide()
	var real := Vector2(velocity.x, velocity.z).length()
	if before > 5.0 and real < before * 0.5 and get_slide_collision_count() > 0:
		_crash(before - real)
	if absf(speed) > 3.5:
		_run_over()
	# combustível, motor e som
	if engine_on and driver != null:
		fuel = maxf(0.0, fuel - (0.012 + 0.0065 * absf(speed)) * delta * (1.0 - 0.3 * Skills.f("mechanics")))
		Skills.add_xp("mechanics", absf(speed) * 0.012 * delta)
		if fuel <= 0.0:
			engine_on = false
			_lights.visible = false
			_engine_audio.stop()
			GameManager.notify("Acabou a gasolina!")
		_noise_t -= delta
		if _noise_t <= 0.0:
			_noise_t = 1.0
			GameManager.emit_sound(global_position, 38.0 + absf(speed) * 3.0)
		_engine_audio.pitch_scale = 0.8 + absf(speed) / MAX_SPEED * 1.1
	if hp <= 0.0 and engine_on:
		engine_on = false
		_engine_audio.stop()
		_lights.visible = false
		GameManager.notify("O motor quebrou!")
	if driver != null:
		_update_driver(delta)


func _update_driver(_delta: float) -> void:
	var p = driver
	p.global_position = global_position + Vector3(0.0, 0.6, 0.0)
	p.velocity = Vector3.ZERO
	p.rig.yaw += _dyaw
	p.noise_radius = 40.0 + absf(speed) * 2.0 if engine_on else 2.0
	if _hud_label != null:
		_hud_label.text = "%d km/h   |   Combustível %d L   |   Motor %d%%" % [roundi(absf(speed) * 3.6), roundi(fuel), roundi(hp / MAX_HP * 100.0)]


func _crash(force: float) -> void:
	hp = maxf(0.0, hp - force * 7.0 * (1.0 - 0.3 * Skills.f("mechanics")))
	speed *= 0.25
	AudioManager.play_at("hit", global_position, 2.0, 0.6)
	GameManager.emit_sound(global_position, 55.0)
	if driver != null and force > 6.0:
		driver.take_damage(force * 1.6)
		driver.death_cause = "Morreu em um acidente de carro."
		GameManager.notify("Batida forte!")


func _run_over() -> void:
	for z in get_tree().get_nodes_in_group("zombies"):
		if z.state == 7 or z.state == 5:
			continue
		var l: Vector3 = to_local(z.global_position)
		if absf(l.x) > 1.3:
			continue
		var ahead := l.z < -0.5 and l.z > -2.9 if speed > 0.0 else l.z > 0.5 and l.z < 2.9
		if not ahead:
			continue
		z.take_damage(absf(speed) * 14.0, global_position, 9.0, true)
		hp = maxf(0.0, hp - (1.5 + absf(speed) * 0.35))
		speed *= 0.93
		AudioManager.play_at("zhit", z.global_position, 3.0, 0.8)


func save_data() -> Dictionary:
	return {"id": vid, "pos": SaveManager.vec(global_position), "yaw": rotation.y, "fuel": fuel, "hp": hp,
		"key": has_key, "truck": truck, "color": [color.r, color.g, color.b],
		"opened": trunk.opened, "contents": trunk.contents}
