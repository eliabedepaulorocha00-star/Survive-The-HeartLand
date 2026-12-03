extends Node
## Autoload "AudioManager": todos os sons são sintetizados por código na hora de abrir o jogo
## (nada de arquivos de áudio ainda; dá para trocar qualquer som por um .wav/.ogg em res://assets/audio/<nome>.ogg).
## Passos por superfície, tiros, golpes, zumbis, chuva, vento, trovão e música adaptativa
## (melancólica na calma; tensa quando há zumbis perseguindo).

const RATE := 22050
const POOL_2D := 10
const POOL_3D := 14

var _sounds: Dictionary = {}  # nome -> Array[AudioStreamWAV] (variações)
var _p2d: Array = []
var _p3d: Array = []
var _i2d: int = 0
var _i3d: int = 0
var _rain: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _calm: AudioStreamPlayer
var _tense: AudioStreamPlayer
var _tension: float = 0.0
var _tension_target: float = 0.0
var _scan_t: float = 0.0
var _rng := RandomNumberGenerator.new()
var _lowpass: AudioEffectLowPassFilter
var _reverb: AudioEffectReverb


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 1234
	_build_all()
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_p2d.append(p)
	for i in POOL_3D:
		var q := AudioStreamPlayer3D.new()
		q.unit_size = 8.0
		q.max_distance = 90.0
		add_child(q)
		_p3d.append(q)
	_lowpass = AudioEffectLowPassFilter.new()
	_lowpass.cutoff_hz = 20500.0
	_reverb = AudioEffectReverb.new()
	_reverb.room_size = 0.35
	_reverb.wet = 0.0
	_reverb.dry = 1.0
	AudioServer.add_bus_effect(0, _lowpass)
	AudioServer.add_bus_effect(0, _reverb)
	_rain = _loop_player("rain", -80.0)
	_wind = _loop_player("wind", -80.0)
	_calm = _loop_player("music_calm", -80.0)
	_tense = _loop_player("music_tense", -80.0)


func _loop_player(name: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _sounds[name][0]
	p.volume_db = db
	add_child(p)
	p.play()
	return p


# --- Tocar ---

func play(name: String, db: float = 0.0, pitch: float = 1.0) -> void:
	if not _sounds.has(name):
		return
	var arr: Array = _sounds[name]
	var p: AudioStreamPlayer = _p2d[_i2d]
	_i2d = (_i2d + 1) % POOL_2D
	p.stream = arr[_rng.randi() % arr.size()]
	p.volume_db = db
	p.pitch_scale = pitch * _rng.randf_range(0.95, 1.05)
	p.play()


func play_at(name: String, pos: Vector3, db: float = 0.0, pitch: float = 1.0) -> void:
	if not _sounds.has(name):
		return
	var arr: Array = _sounds[name]
	var p: AudioStreamPlayer3D = _p3d[_i3d]
	_i3d = (_i3d + 1) % POOL_3D
	p.stream = arr[_rng.randi() % arr.size()]
	p.volume_db = db
	p.pitch_scale = pitch * _rng.randf_range(0.92, 1.08)
	p.global_position = pos
	p.play()


# --- Ambiente e música ---

func _process(delta: float) -> void:
	var ingame := GameManager.state == GameManager.State.IN_GAME or GameManager.state == GameManager.State.PAUSED
	var sheltered := false
	var player = get_tree().get_first_node_in_group("player") if ingame else null
	if player != null:
		sheltered = bool(player.sheltered)
	# Dentro de casa o som fica abafado e com um eco curto
	var k: float = GameManager.indoor_k if ingame else 0.0
	_lowpass.cutoff_hz = lerpf(20500.0, 3200.0, k)
	_reverb.wet = lerpf(0.0, 0.18, k)
	# chuva e vento (mais baixos dentro de casa)
	var rain_db := -80.0
	if ingame and GameManager.rain_amount > 0.02:
		rain_db = linear_to_db(clampf(GameManager.rain_amount, 0.0, 1.0) * 0.55) - (12.0 if sheltered else 0.0)
	_rain.volume_db = lerpf(_rain.volume_db, rain_db, 1.0 - exp(-3.0 * delta))
	var wind_db := -28.0 - (10.0 if sheltered else 0.0) if ingame else -80.0
	_wind.volume_db = lerpf(_wind.volume_db, wind_db, 1.0 - exp(-2.0 * delta))
	# música: calma sempre baixinha; tensa sobe com zumbis perseguindo
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 0.4
		_tension_target = 0.0
		if player != null:
			var near := 0
			for z in get_tree().get_nodes_in_group("zombies"):
				var st: int = z.state
				if (st == z.State.CHASE or st == z.State.ATTACK) and z.global_position.distance_to(player.global_position) < 30.0:
					near += 1
			_tension_target = clampf(near / 4.0, 0.0, 1.0)
	var rate := 0.8 if _tension_target > _tension else 0.25
	_tension = move_toward(_tension, _tension_target, rate * delta)
	var calm_db := -22.0 if not ingame else lerpf(-18.0, -45.0, _tension)
	if GameManager.state == GameManager.State.MAIN_MENU:
		calm_db = -16.0
	_calm.volume_db = lerpf(_calm.volume_db, calm_db, 1.0 - exp(-2.0 * delta))
	_tense.volume_db = lerpf(_tense.volume_db, lerpf(-60.0, -9.0, _tension) if ingame else -80.0, 1.0 - exp(-4.0 * delta))


# --- Síntese ---

func _build_all() -> void:
	for i in 3:
		_add("step_grass", _noise_burst(0.14, 700.0, 18.0, 0.5))
		_add("step_asphalt", _step_hard(0.12, 1800.0, 30.0))
		_add("step_wood", _step_wood(0.16))
		_add("step_gravel", _noise_burst(0.2, 3200.0, 10.0, 0.6))
	_add("swing", _whoosh(0.22))
	_add("hit", _thump(0.18, 110.0, 0.9))
	_add("zhit", _thump(0.22, 80.0, 0.8))
	_add("zdie", _groan(0.9, 70.0, true))
	for i in 3:
		_add("groan", _groan(1.0 + 0.2 * i, 85.0 + 18.0 * i, false))
	_add("shot_pistol", _shot(0.35, 1.0, 0.0))
	_add("shot_rifle", _shot(0.55, 1.3, 0.0))
	_add("shot_shotgun", _shot(0.6, 1.6, 0.4))
	_add("empty", _click(0.05, 1500.0))
	_add("reload", _reload())
	_add("hurt", _grunt(0.35))
	_add("pickup", _blip(0.12, 740.0, 980.0))
	_add("click", _click(0.04, 900.0))
	_add("thunder", _rumble(2.8))
	_add("engine", _engine_loop(1.0))
	_add("heli", _heli_loop(2.0))
	_add("alarm", _alarm_loop(2.0))
	_add("scream", _scream(1.1))
	_add("rain", _noise_loop(2.0, 0.55))
	_add("wind", _wind_loop(4.0))
	_add("music_calm", _pad(8.0, [110.0, 130.8125, 164.8125]))  # lá menor, bem lento
	_add("music_tense", _pad(8.0, [55.0, 58.27, 82.41], true))  # menor com segunda: desconforto


## Motor: harmônicas de 48 Hz (ciclos inteiros em 1 s: o loop não estala) com pulsação.
func _engine_loop(secs: float) -> AudioStreamWAV:
	var n := int(RATE * secs)
	var out := PackedFloat32Array()
	out.resize(n)
	var f := 48.0
	for i in n:
		var t := float(i) / float(RATE)
		var v := 0.0
		for k in [1, 2, 3, 4, 6]:
			v += sin(TAU * f * float(k) * t) / float(k)
		v *= 0.55 + 0.45 * sin(TAU * 24.0 * t)
		out[i] = v * 0.22
	return _make(out, true)


## Helicóptero: pás batendo (12 Hz, ciclos inteiros: o loop não estala) + turbina grave.
func _heli_loop(secs: float) -> AudioStreamWAV:
	var n := int(RATE * secs)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		var ph := fposmod(t * 12.0, 1.0)
		var blade := exp(-ph * 9.0)
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * 0.25
		out[i] = (lp * blade * 0.9 + sin(TAU * 60.0 * t) * 0.18 + sin(TAU * 124.0 * t) * 0.06) * 0.55
	return _make(out, true)


## Alarme de carro: dois tons alternando a cada 0,25 s (2 s em loop).
func _alarm_loop(secs: float) -> AudioStreamWAV:
	var n := int(RATE * secs)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		var hi := int(t / 0.25) % 2 == 0
		ph += (1180.0 if hi else 820.0) / float(RATE)
		var sq := 1.0 if fposmod(ph, 1.0) < 0.5 else -1.0
		out[i] = sq * 0.22
	return _make(out, true)


## Grito distante: tom agudo que sobe e cai com vibrato e um pouco de ruído.
func _scream(secs: float) -> AudioStreamWAV:
	var a := _buf(secs)
	var ph := 0.0
	for i in a.size():
		var t := float(i) / RATE
		var u := t / secs
		var f := (620.0 + 520.0 * sin(PI * u)) * (1.0 + 0.04 * sin(TAU * 7.0 * t))
		ph += f / RATE
		var env := sin(PI * clampf(u, 0.0, 1.0))
		a[i] = (sin(TAU * ph) * 0.6 + (fposmod(ph, 1.0) * 2.0 - 1.0) * 0.25 + _rng.randf_range(-0.15, 0.15)) * env * 0.6
	return _make(a)


func _add(name: String, wav: AudioStreamWAV) -> void:
	if not _sounds.has(name):
		_sounds[name] = []
	_sounds[name].append(wav)


func _make(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


func _buf(secs: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(int(secs * RATE))
	return a


## Ruído passado por um filtro passa-baixa simples (cutoff em Hz) com envelope exponencial.
func _noise_burst(secs: float, cutoff: float, decay: float, gain: float) -> AudioStreamWAV:
	var a := _buf(secs)
	var lp := 0.0
	var k := clampf(cutoff / RATE * 6.0, 0.02, 0.95)
	for i in a.size():
		var t := float(i) / RATE
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * k
		a[i] = lp * exp(-t * decay) * gain
	return _make(a)


func _step_hard(secs: float, cutoff: float, decay: float) -> AudioStreamWAV:
	var a := _buf(secs)
	var lp := 0.0
	var k := clampf(cutoff / RATE * 6.0, 0.02, 0.95)
	for i in a.size():
		var t := float(i) / RATE
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * k
		a[i] = (lp * 0.5 + sin(TAU * 140.0 * t) * 0.5) * exp(-t * decay) * 0.8
	return _make(a)


func _step_wood(secs: float) -> AudioStreamWAV:
	var a := _buf(secs)
	for i in a.size():
		var t := float(i) / RATE
		a[i] = (sin(TAU * 180.0 * t) * 0.6 + sin(TAU * 310.0 * t) * 0.3 + _rng.randf_range(-0.2, 0.2) * exp(-t * 80.0)) * exp(-t * 28.0)
	return _make(a)


func _whoosh(secs: float) -> AudioStreamWAV:
	var a := _buf(secs)
	var lp := 0.0
	for i in a.size():
		var t := float(i) / RATE
		var env := sin(PI * t / secs)
		var k := lerpf(0.05, 0.4, env)
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * k
		a[i] = lp * env * 0.7
	return _make(a)


func _thump(secs: float, freq: float, gain: float) -> AudioStreamWAV:
	var a := _buf(secs)
	var lp := 0.0
	for i in a.size():
		var t := float(i) / RATE
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * 0.2
		a[i] = (sin(TAU * freq * (1.0 - t * 2.0) * t) * 0.8 + lp * 0.5) * exp(-t * 18.0) * gain
	return _make(a)


func _shot(secs: float, power: float, spread: float) -> AudioStreamWAV:
	var a := _buf(secs)
	var lp := 0.0
	var lp2 := 0.0
	for i in a.size():
		var t := float(i) / RATE
		var n := _rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.5
		lp2 += (n - lp2) * 0.04
		var crack := lp * exp(-t * 60.0 / power)
		var boom := lp2 * 2.2 * exp(-t * 9.0 / power) + sin(TAU * 60.0 * t) * exp(-t * 14.0) * 0.7
		var tail := lp2 * exp(-t * 4.0) * 0.25 * (1.0 + spread)
		a[i] = (crack * 0.8 + boom * 0.7 + tail) * 0.8
	return _make(a)


func _click(secs: float, freq: float) -> AudioStreamWAV:
	var a := _buf(secs)
	for i in a.size():
		var t := float(i) / RATE
		a[i] = (sin(TAU * freq * t) * 0.5 + _rng.randf_range(-0.4, 0.4)) * exp(-t * 140.0)
	return _make(a)


func _reload() -> AudioStreamWAV:
	var a := _buf(0.9)
	for hit in [[0.05, 1100.0], [0.35, 700.0], [0.6, 1500.0], [0.72, 520.0]]:
		var s0 := int(hit[0] * RATE)
		for i in int(0.06 * RATE):
			if s0 + i >= a.size():
				break
			var t := float(i) / RATE
			a[s0 + i] += (sin(TAU * hit[1] * t) * 0.5 + _rng.randf_range(-0.5, 0.5)) * exp(-t * 90.0) * 0.8
	return _make(a)


func _grunt(secs: float) -> AudioStreamWAV:
	var a := _buf(secs)
	var ph := 0.0
	for i in a.size():
		var t := float(i) / RATE
		var f := 150.0 - 60.0 * t / secs
		ph += TAU * f / RATE
		var v := sin(ph) + sin(ph * 2.0) * 0.5 + sin(ph * 3.0) * 0.25
		a[i] = (v * 0.4 + _rng.randf_range(-0.12, 0.12)) * sin(PI * clampf(t / secs, 0.0, 1.0)) * exp(-t * 3.0)
	return _make(a)


func _blip(secs: float, f0: float, f1: float) -> AudioStreamWAV:
	var a := _buf(secs)
	var ph := 0.0
	for i in a.size():
		var t := float(i) / RATE
		ph += TAU * lerpf(f0, f1, t / secs) / RATE
		a[i] = sin(ph) * exp(-t * 18.0) * 0.5
	return _make(a)


## Gemido de zumbi: dente de serra grave com vibrato e ruído, "fechando" no fim.
func _groan(secs: float, base: float, dying: bool) -> AudioStreamWAV:
	var a := _buf(secs)
	var ph := 0.0
	var lp := 0.0
	for i in a.size():
		var t := float(i) / RATE
		var u := t / secs
		var f := base * (1.0 + 0.12 * sin(TAU * 5.0 * t)) * (1.0 - (0.35 if dying else 0.15) * u)
		ph += f / RATE
		var saw := fposmod(ph, 1.0) * 2.0 - 1.0
		lp += (saw - lp) * lerpf(0.3, 0.07, u)
		var env := sin(PI * clampf(u, 0.0, 1.0)) * (1.0 if not dying else (1.0 - u * 0.5))
		a[i] = (lp * 0.9 + _rng.randf_range(-0.25, 0.25) * 0.4) * env * 0.8
	return _make(a)


func _rumble(secs: float) -> AudioStreamWAV:
	var a := _buf(secs)
	var lp := 0.0
	for i in a.size():
		var t := float(i) / RATE
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * 0.02
		var env := (1.0 - exp(-t * 10.0)) * exp(-t * 1.1)
		a[i] = lp * 7.0 * env * (0.7 + 0.3 * sin(TAU * 3.0 * t))
	return _make(a)


## Chuva em loop: ruído filtrado; o fim é misturado com o começo para não dar estalo.
func _noise_loop(secs: float, gain: float) -> AudioStreamWAV:
	var n := int(secs * RATE)
	var raw := PackedFloat32Array()
	raw.resize(n)
	var lp := 0.0
	for i in n:
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * 0.45
		raw[i] = lp * gain
	return _make(_crossfade_loop(raw), true)


func _wind_loop(secs: float) -> AudioStreamWAV:
	var n := int(secs * RATE)
	var raw := PackedFloat32Array()
	raw.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var k := 0.01 + 0.012 * (0.5 + 0.5 * sin(TAU * t / secs * 2.0))
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * k
		raw[i] = lp * 2.8
	return _make(_crossfade_loop(raw), true)


func _crossfade_loop(raw: PackedFloat32Array) -> PackedFloat32Array:
	var n := raw.size()
	var f := int(n * 0.15)
	var out := PackedFloat32Array()
	out.resize(n - f)
	for i in out.size():
		out[i] = raw[i]
	for i in f:
		var w := float(i) / f
		out[i] = raw[i] * w + raw[n - f + i] * (1.0 - w)
	return out


## Pad de acordes longos com tremolo lento (cada nota completa ciclos inteiros: o loop não estala).
func _pad(secs: float, freqs: Array, tense: bool = false) -> AudioStreamWAV:
	var n := int(secs * RATE)
	var a := PackedFloat32Array()
	a.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for f in freqs:
			var ff := roundf(f * secs) / secs
			v += sin(TAU * ff * t) * 0.5 + sin(TAU * ff * 2.0 * t) * 0.12
		var trem := 0.75 + 0.25 * sin(TAU * t / secs)  # ciclos inteiros por loop: sem estalo
		if tense:
			trem = (0.6 + 0.4 * sin(TAU * 8.0 * t / secs)) * (0.6 + 0.4 * sin(TAU * 2.0 * t / secs))
		a[i] = v / freqs.size() * trem * 0.5
	return _make(a, true)
