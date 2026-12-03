extends Node
## Diretor de meta-eventos: mantém o mundo vivo fora da tela do jogador.
## Tiros e gritos distantes (só clima), alarme de carro (atrai zumbis) e o helicóptero (atrai uma horda grande).

const HeliTime := 95.0
const HELI_ALT := 55.0

var player
var horde  # HordeManager (para chamar levas de zumbis)
var _timer: float = 70.0
var _since_heli: float = 0.0
var _heli: Node3D
var _heli_audio: AudioStreamPlayer3D
var _heli_t: float = 0.0
var _heli_from: Vector3
var _heli_to: Vector3
var _heli_wave: float = 0.0
var _alarm_audio: AudioStreamPlayer3D
var _alarm_t: float = 0.0
var _alarm_pos: Vector3
var _noise_t: float = 0.0


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player) or player.dead:
		return
	_since_heli += delta
	_update_heli(delta)
	_update_alarm(delta)
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = randf_range(80.0, 190.0)
	var roll := randf()
	if roll < 0.40:
		_distant_shots()
	elif roll < 0.62:
		_distant_scream()
	elif roll < 0.84:
		_start_alarm()
	elif _since_heli > 480.0 and _heli == null and float(GameManager.rule_val("horde")) > 0.0:
		_start_heli()
	else:
		_distant_shots()


func _ring_pos(dmin: float, dmax: float, y: float = 1.5) -> Vector3:
	var a := randf() * TAU
	var d := randf_range(dmin, dmax)
	return player.global_position + Vector3(cos(a) * d, y, sin(a) * d)


func _distant_shots() -> void:
	var pos := _ring_pos(130.0, 220.0)
	var n := randi_range(1, 4)
	var kind: String = ["shot_pistol", "shot_rifle", "shot_shotgun"][randi() % 3]
	for i in n:
		AudioManager.play_at(kind, pos, -4.0, 0.85)
		await get_tree().create_timer(randf_range(0.35, 1.4)).timeout
		if not is_instance_valid(player):
			return


func _distant_scream() -> void:
	AudioManager.play_at("scream", _ring_pos(110.0, 190.0), -2.0, randf_range(0.85, 1.1))


# --- Alarme de casa/carro: toca por ~14 s e chama zumbis ao redor dele ---

func _start_alarm() -> void:
	if _alarm_t > 0.0:
		return
	_alarm_pos = _ring_pos(55.0, 100.0)
	_alarm_t = 14.0
	if _alarm_audio == null:
		_alarm_audio = AudioStreamPlayer3D.new()
		var snd: Array = AudioManager._sounds.get("alarm", [])
		if not snd.is_empty():
			_alarm_audio.stream = snd[0]
		_alarm_audio.unit_size = 22.0
		_alarm_audio.max_distance = 260.0
		_alarm_audio.volume_db = -3.0
		add_child(_alarm_audio)
	_alarm_audio.global_position = _alarm_pos
	_alarm_audio.play()


func _update_alarm(delta: float) -> void:
	if _alarm_t <= 0.0:
		return
	_alarm_t -= delta
	_noise_t -= delta
	if _noise_t <= 0.0:
		_noise_t = 2.0
		GameManager.emit_sound(_alarm_pos, 60.0)
	if _alarm_t <= 0.0 and _alarm_audio != null:
		_alarm_audio.stop()


# --- Helicóptero: cruza a região em linha reta por ~95 s; o barulho puxa zumbis para o jogador ---

func _start_heli() -> void:
	_since_heli = 0.0
	var a := randf() * TAU
	var dir := Vector3(cos(a), 0.0, sin(a))
	var side := Vector3(-dir.z, 0.0, dir.x) * randf_range(-35.0, 35.0)
	var c: Vector3 = player.global_position + side
	_heli_from = c - dir * 520.0
	_heli_to = c + dir * 520.0
	_heli_from.y = HELI_ALT
	_heli_to.y = HELI_ALT
	_heli_t = 0.0
	_heli_wave = 6.0
	_heli = Node3D.new()
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.4, 2.2, 8.0)
	body.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.13, 0.12)
	body.material_override = m
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_heli.add_child(body)
	var tail := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.5, 0.5, 7.0)
	tail.mesh = tm
	tail.material_override = m
	tail.position = Vector3(0.0, 0.6, 7.0)
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_heli.add_child(tail)
	var rotor := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(14.0, 0.08, 0.5)
	rotor.mesh = rm
	rotor.material_override = m
	rotor.position = Vector3(0.0, 1.5, 0.0)
	rotor.name = "Rotor"
	rotor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_heli.add_child(rotor)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.15, 0.1)
	lamp.omni_range = 18.0
	lamp.position = Vector3(0.0, -1.3, 0.0)
	_heli.add_child(lamp)
	add_child(_heli)
	_heli_audio = AudioStreamPlayer3D.new()
	var snd: Array = AudioManager._sounds.get("heli", [])
	if not snd.is_empty():
		_heli_audio.stream = snd[0]
	_heli_audio.unit_size = 60.0
	_heli_audio.max_distance = 700.0
	_heli_audio.volume_db = 4.0
	_heli.add_child(_heli_audio)
	_heli_audio.play()
	_orient_heli()
	GameManager.notify("Você ouve um helicóptero ao longe...")


func _orient_heli() -> void:
	_heli.global_position = _heli_from
	_heli.look_at(_heli_to + Vector3.ZERO, Vector3.UP)


func _update_heli(delta: float) -> void:
	if _heli == null:
		return
	_heli_t += delta
	var u := _heli_t / HeliTime
	if u >= 1.0:
		_heli.queue_free()
		_heli = null
		return
	_heli.global_position = _heli_from.lerp(_heli_to, u)
	var rotor := _heli.get_node_or_null("Rotor")
	if rotor != null:
		rotor.rotation.y += 30.0 * delta
	var near := _heli.global_position.distance_to(player.global_position)
	_noise_t -= delta
	if _noise_t <= 0.0 and near < 260.0:
		_noise_t = 4.0
		GameManager.emit_sound(player.global_position, 95.0)
	# levas de zumbis atraídos para o jogador enquanto o helicóptero está perto
	_heli_wave -= delta
	if _heli_wave <= 0.0 and near < 200.0 and horde != null:
		_heli_wave = 11.0
		horde._spawn_horde(int(round(7.0 * maxf(0.5, float(GameManager.rule_val("pop"))))))
