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
	var gh := r.randf_range(0.92, 1.08)
	var gg := r.randf_range(0.88, 1.22)
	_rot.scale = Vector3(gg, gh, gg) * HEIGHT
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
	_dress(r, tint)


## Roupas simples presas aos ossos (o corpo base só tem pele e bermuda) e manchas de sangue.
func _holder(bone: String) -> Node3D:
	var att := BoneAttachment3D.new()
	att.bone_name = bone
	skeleton.add_child(att)
	var h := Node3D.new()
	h.basis = skeleton.get_bone_global_rest(skeleton.find_bone(bone)).basis.inverse()
	att.add_child(h)
	return h


func _piece(h: Node3D, mesh: Mesh, pos: Vector3, color: Color, rot_x: float = 0.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation.x = rot_x
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	mi.material_override = m
	h.add_child(mi)


func _bx(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


func _sph(r: float, hgt: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = hgt * 2.0
	m.radial_segments = 8
	m.rings = 4
	return m


func _cy(rt: float, rb: float, hh: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = hh
	c.radial_segments = 8
	c.rings = 1
	return c


func _dress(r: RandomNumberGenerator, skin_tint: Color) -> void:
	var shirts := [Color(0.50, 0.20, 0.18), Color(0.25, 0.30, 0.40), Color(0.35, 0.35, 0.30), Color(0.60, 0.58, 0.50), Color(0.20, 0.30, 0.22), Color(0.15, 0.15, 0.16)]
	var jeans := [Color(0.18, 0.22, 0.33), Color(0.25, 0.22, 0.18), Color(0.12, 0.12, 0.13), Color(0.30, 0.28, 0.20)]
	var dirt := r.randf_range(0.15, 0.4)
	var blood := Color(0.30, 0.03, 0.03)
	if r.randf() < 0.85:
		var sc: Color = shirts[r.randi() % shirts.size()].darkened(dirt)
		var h := _holder("Spine01")
		_piece(h, _bx(0.16, 0.26, 0.25), Vector3(0.0, 0.08, 0.0), sc)
		if r.randf() < 0.5:
			_piece(h, _bx(0.18, 0.05, 0.22), Vector3(0.0, -0.07, 0.0), sc.darkened(0.15))  # barra rasgada
		for i in r.randi_range(1, 3):
			_piece(h, _bx(0.005, r.randf_range(0.03, 0.08), r.randf_range(0.03, 0.07)), Vector3(0.082, r.randf_range(0.0, 0.16), r.randf_range(-0.09, 0.09)), blood)
		for side in ["L", "R"]:
			var ha := _holder(side + "_Upperarm")
			_piece(ha, _cy(0.045, 0.04, 0.13), Vector3(0.0, 0.0, 0.065 if side == "R" else -0.065), sc, PI * 0.5)
	if r.randf() < 0.8:
		var pc: Color = jeans[r.randi() % jeans.size()].darkened(dirt)
		for side in ["L", "R"]:
			var ht := _holder(side + "_Thigh")
			_piece(ht, _cy(0.075, 0.062, 0.22), Vector3(0.0, -0.11, 0.0), pc)
			if r.randf() < 0.8:
				var hc := _holder(side + "_Calf")
				_piece(hc, _cy(0.058, 0.05, 0.2), Vector3(0.0, -0.10, 0.0), pc)
	var hh := _holder("Head")
	var skin := skin_tint * Color(0.85, 0.70, 0.62)
	var hair := [Color(0.10, 0.08, 0.07), Color(0.35, 0.25, 0.12), Color(0.55, 0.52, 0.48), Color(0.45, 0.18, 0.08)]
	var roll := r.randf()
	if roll < 0.25:
		pass  # cabelo original
	elif roll < 0.45:
		_piece(hh, _sph(0.118, 0.105), Vector3(0.0, 0.095, 0.0), skin)  # careca: cobre o cabelo
	elif roll < 0.65:
		var cc: Color = shirts[r.randi() % shirts.size()].darkened(0.2)
		_piece(hh, _sph(0.122, 0.09), Vector3(0.0, 0.115, 0.0), cc)
		_piece(hh, _bx(0.10, 0.015, 0.16), Vector3(0.11, 0.095, 0.0), cc.darkened(0.2))  # aba
	elif roll < 0.8:
		_piece(hh, _sph(0.125, 0.10), Vector3(0.0, 0.12, 0.0), shirts[r.randi() % shirts.size()].darkened(0.25))  # gorro
	elif roll < 0.9:
		var hc: Color = hair[r.randi() % hair.size()]
		_piece(hh, _sph(0.122, 0.10), Vector3(0.0, 0.115, 0.0), hc)
		_piece(hh, _bx(0.05, 0.24, 0.17), Vector3(-0.085, 0.0, 0.0), hc)  # cabelo comprido
	else:
		_piece(hh, _sph(0.14, 0.14), Vector3(-0.015, 0.09, 0.0), shirts[r.randi() % shirts.size()].darkened(0.3))  # capuz
	if r.randf() < 0.35:
		_piece(hh, _bx(0.012, 0.03, 0.07), Vector3(0.078, 0.065, 0.0), Color(0.05, 0.04, 0.04))  # olhos cobertos de sangue seco
	_piece(hh, _bx(0.01, 0.03, 0.05), Vector3(0.075, -0.02, 0.0), blood)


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
