extends "res://scripts/world/hero_model.gd"
## Zumbi com o corpo do herói: pele doentia, cabeça torta, passo arrastado e braços esticados.
## Mesma interface do humanoid.gd (pose "stand"/"crawl"/"down", play_attack("lunge"), flinch).

var _reach: float = 0.0
var _limp: float = 0.0
var _head_tilt: float = 0.0
var _hunch: float = 0.0
var _gait: float = 1.0


func build(a: Dictionary, _backpack: bool = false) -> void:
	super.build(a, false)
	var r := RandomNumberGenerator.new()
	r.randomize()
	_limp = r.randf_range(0.0, 1.0) if r.randf() < 0.6 else 0.0
	_head_tilt = r.randf_range(-0.45, 0.45)
	_hunch = r.randf_range(0.12, 0.3)
	_gait = r.randf_range(0.8, 1.15)
	_rot.scale = Vector3.ONE * HEIGHT * r.randf_range(0.94, 1.07)
	var tints := [Color(0.48, 0.66, 0.42), Color(0.60, 0.68, 0.58), Color(0.45, 0.58, 0.58), Color(0.66, 0.52, 0.46), Color(0.58, 0.64, 0.36)]
	var tint: Color = tints[r.randi() % tints.size()]
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		for s in mesh.get_surface_count():
			var m: Material = mi.get_active_material(s)
			if m is StandardMaterial3D:
				var d: StandardMaterial3D = m.duplicate()
				d.albedo_color = tint
				mi.set_surface_override_material(s, d)


func _apply_overlay(sk: Skeleton3D) -> void:
	_reach_arms(sk, _reach)
	_zombie_body(sk)
	_place_hand(sk)


## Braços esticados à frente, balançando; no bote vão mais longe.
func _reach_arms(sk: Skeleton3D, w: float) -> void:
	if w < 0.01:
		return
	var names := ["R_Upperarm", "R_Forearm", "L_Upperarm", "L_Forearm", "R_Hand", "L_Hand"]
	var orig := {}
	for n in names:
		orig[n] = sk.get_bone_pose_rotation(sk.find_bone(n))
	var sr: Vector3 = sk.get_bone_global_pose(sk.find_bone("R_Upperarm")).origin
	var sl: Vector3 = sk.get_bone_global_pose(sk.find_bone("L_Upperarm")).origin
	var mid := (sr + sl) * 0.5
	var ext := 0.40 + _lunge_k() * 0.14
	var bob := sin(_time * 2.3 + _seed) * 0.03
	var lift := 0.0 + _lunge_k() * 0.05
	_ik_arm(sk, sk.find_bone("R_Upperarm"), sk.find_bone("R_Forearm"), sk.find_bone("R_Hand"), mid + Vector3(ext, -0.06 + lift + bob, 0.15), Vector3(0.0, -1.0, 0.6))
	_ik_arm(sk, sk.find_bone("L_Upperarm"), sk.find_bone("L_Forearm"), sk.find_bone("L_Hand"), mid + Vector3(ext - 0.04, -0.08 + lift - bob, -0.15), Vector3(0.0, -1.0, -0.6))
	for n in names:
		var bi := sk.find_bone(n)
		sk.set_bone_pose_rotation(bi, (orig[n] as Quaternion).slerp(sk.get_bone_pose_rotation(bi), w))


func _lunge_k() -> float:
	if _attack_kind == "":
		return 0.0
	var p := clampf(_attack_t / _attack_dur, 0.0, 1.0)
	return sin(p * PI)


## Cabeça caída e torta, tronco curvado, coluna girando no passo.
func _zombie_body(sk: Skeleton3D) -> void:
	var len_c := maxf(player_anim.current_animation_length, 0.01)
	var ph := player_anim.current_animation_position / len_c * TAU
	var moving := _speed > 0.3
	var sway := sin(ph) * 0.14 if moving else sin(_time * 0.9 + _seed) * 0.05
	var droop := 0.25 + 0.15 * sin(_time * 0.7 + _seed)
	_twist(sk, "Waist", Vector3(0, 1, 0), sway * 0.6)
	_twist(sk, "Spine02", Vector3(0, 1, 0), sway * 0.6)
	_twist(sk, "Spine01", Vector3(0, 0, 1), -_hunch * 0.5)
	_twist(sk, "Spine02", Vector3(0, 0, 1), -_hunch * 0.5)
	_twist(sk, "Spine02", Vector3(1, 0, 0), sin(ph * 2.0) * 0.05 * (1.0 if moving else 0.0) + _limp * 0.08 * sin(ph))
	_twist(sk, "Head", Vector3(1, 0, 0), _head_tilt)
	_twist(sk, "Head", Vector3(0, 0, 1), -droop)
	_twist(sk, "Head", Vector3(0, 1, 0), -sway * 0.8 + sin(_time * 0.4 + _seed * 2.0) * 0.25)
	if _limp > 0.4 and moving:
		# perna ruim: o quadril cai para um lado a cada passo
		_twist(sk, "Pelvis", Vector3(1, 0, 0), 0.09 * _limp * (0.5 + 0.5 * sin(ph)))


func animate(speed: float, delta: float) -> void:
	if delta <= 0.0:
		return
	if pose == "down":
		super.animate(speed, delta)
		return
	_time += delta
	_speed = speed
	_dead_started = false
	var crawl := pose == "crawl"
	if crawl:
		play("walk", 0.25, clampf(speed / 1.2, 0.0, 1.0) * 0.5)
	elif speed > 1.8:
		play("run", 0.25, clampf(speed / 3.0, 0.5, 0.9) * _gait)
	elif speed > 0.25:
		play("walk", 0.25, clampf(speed / 1.3, 0.35, 1.0) * _gait * 0.85)
	else:
		play("idle", 0.4)
	# braços: soltos se está vagando, esticados se persegue/ataca
	var want := 1.0 if (speed > 1.2 or _attack_kind != "" or crawl) else 0.55
	_reach = lerpf(_reach, want, 1.0 - exp(-5.0 * delta))
	var kick := 0.0
	if _attack_kind != "":
		_attack_t += delta
		var p := clampf(_attack_t / _attack_dur, 0.0, 1.0)
		kick = sin(p * PI) * 0.3
		if p >= 1.0:
			_attack_kind = ""
	_flinch = maxf(0.0, _flinch - delta * 3.0)
	var lean := _hunch * 0.6 + (0.1 if speed > 1.8 else 0.0)
	_lean = lerpf(_lean, lean, 1.0 - exp(-5.0 * delta))
	_rot.rotation.z = -(_lean + kick + _flinch * 0.3)
	_rot.rotation.x = _flinch * 0.15 * _flinch_dir
	if crawl:
		_rot.rotation.z = lerpf(_rot.rotation.z, -1.25, 0.9)
		_rot.position.y = 0.22
	else:
		_rot.position.y = 0.0
