extends "res://scripts/world/humanoid.gd"
## Personagem oficial (low-poly, 41 ossos) com as animações do Manus.
## Mesma interface do humanoid.gd (pose, armed, sprinting, play_attack, flinch, hand...),
## mas quem anima é um AnimationPlayer + pequenos ajustes por código (agachar, mirar, inclinar ao correr).

const HERO_PATH := "res://assets/hero/hero.glb"
const ANIM_DIR := "res://assets/hero/anims/"
const HEIGHT := 1.78

## nome: [loop, início (s), fim (s), velocidade]. Cortes porque os clipes originais têm muito tempo parado.
const CLIPS := {
	"idle": [true, 0.0, 15.33, 1.0],
	"walk": [true, 0.0, 2.33, 1.0],
	"run": [true, 0.0, 1.23, 1.0],
	"jump": [false, 0.0, 2.2, 1.0],
	"jump_down": [false, 0.0, 3.7, 1.0],
	"fall": [false, 0.0, 3.0, 1.0],
	"climb": [true, 0.0, 3.43, 1.0],
	"chop": [false, 0.0, 6.57, 1.0],
	"slash": [false, 0.0, 6.57, 1.0],
	"shoot": [false, 0.0, 9.03, 1.0],
	"hurt": [false, 0.0, 13.83, 1.0],
	"hit_to_body_01": [false, 0.0, 1.27, 1.0],
	"hit_to_head": [false, 0.0, 1.83, 1.0],
	"hit_to_side": [false, 0.0, 1.23, 1.0],
}

var airborne: bool = false
var shiver: float = 0.0  # 0..1: tremendo de frio
var tired: float = 0.0  # 0 = descansado, 1 = sem fôlego
var _speed: float = 0.0
var skeleton: Skeleton3D
var player_anim: AnimationPlayer
var _rot: Node3D
var _model: Node3D
var _cur_clip: String = ""
var aiming: bool = false  # arma no ombro (depois de atirar/mirar); senão, "baixo e pronto"
var _raise: float = 0.0
var _aim_w: float = 0.0  # peso da mira com as duas mãos
var _mel_w: float = 0.0  # peso da guarda com arma branca (duas mãos, arma inclinada à frente)
var _ov_w: float = 0.0  # peso da pose dos braços (mira / guarda)
var _ov_clip: String = ""
var _ov_t: float = 0.0
var _lean: float = 0.0
var _kick: float = 0.0
var _dead_started: bool = false
var _crouch_k: float = 0.0
var _mod: SkeletonModifier3D
var _swing_p: float = -1.0
var _swing_var: int = 0  # 0 = golpe de cima, 1 = golpe lateral (alterna a cada ataque)
var _use_p: float = -1.0  # comer / beber / curativo: 0..1 durante a ação
var _use_kind: String = ""
var _rel_w: float = 0.0
var _land_k: float = 0.0
var _was_air: bool = false
const ARM_BONES := ["L_Clavicle", "L_Upperarm", "L_Forearm", "L_Hand", "R_Clavicle", "R_Upperarm", "R_Forearm", "R_Hand"]
const HAND_BACK := 0.30  # a arma fica a esta distância (m) do ponto de pivô, na direção do antebraço


## Modificador de esqueleto: roda depois do AnimationPlayer e mexe só nos braços.
class Overlay extends SkeletonModifier3D:
	var hero
	func _process_modification() -> void:
		hero._apply_overlay(get_skeleton())



func build(_a: Dictionary, backpack: bool = false) -> void:
	_seed = randf() * TAU
	_rot = Node3D.new()
	_rot.rotation.y = PI * 0.5  # o modelo olha para +X; o jogo usa -Z
	_rot.scale = Vector3.ONE * HEIGHT
	add_child(_rot)
	_model = (load(HERO_PATH) as PackedScene).instantiate()
	_rot.add_child(_model)
	skeleton = _model.find_child("Skeleton3D", true, false)

	player_anim = AnimationPlayer.new()
	add_child(player_anim)
	player_anim.root_node = player_anim.get_path_to(_model)
	var lib := AnimationLibrary.new()
	for clip in CLIPS:
		var src := (load(ANIM_DIR + clip + ".glb") as PackedScene).instantiate()
		var ap: AnimationPlayer = src.find_child("AnimationPlayer", true, false)
		var an: Animation = ap.get_animation(clip).duplicate()
		an.loop_mode = Animation.LOOP_LINEAR if CLIPS[clip][0] else Animation.LOOP_NONE
		_lock_root(an)
		lib.add_animation(clip, an)
		src.free()
	player_anim.add_animation_library("", lib)

	hand = Node3D.new()
	add_child(hand)
	_mod = Overlay.new()
	_mod.hero = self
	skeleton.add_child(_mod)
	if backpack:
		_add_backpack()
	play("idle")


func _add_backpack() -> void:
	var att := BoneAttachment3D.new()
	att.bone_name = "Spine02"
	skeleton.add_child(att)
	# os eixos do osso são girados: um nó intermediário desfaz isso e deixa tudo alinhado ao modelo
	var holder := Node3D.new()
	holder.basis = skeleton.get_bone_global_rest(skeleton.find_bone("Spine02")).basis.inverse()
	att.add_child(holder)
	for spec in [[Vector3(0.09, 0.16, 0.20), Vector3(-0.07, 0.0, 0.0), Color(0.28, 0.32, 0.20)], [Vector3(0.03, 0.06, 0.15), Vector3(-0.12, -0.04, 0.0), Color(0.22, 0.26, 0.16)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec[0]
		mi.mesh = bm
		mi.position = spec[1]
		var m := StandardMaterial3D.new()
		m.albedo_color = spec[2]
		m.roughness = 0.9
		mi.material_override = m
		holder.add_child(mi)


## Tira o deslocamento horizontal do quadril (quem move o personagem é o jogo, não o clipe).
## A posição do osso está no espaço do pai (Root, que é girado), então convertemos para o mundo do modelo.
func _lock_root(an: Animation) -> void:
	var root_i := skeleton.find_bone("Root")
	var hip_i := skeleton.find_bone("Hip")
	var rg: Transform3D = skeleton.get_bone_global_rest(root_i)
	var hip_rest: Vector3 = skeleton.get_bone_global_rest(hip_i).origin
	for k in an.get_track_count():
		if an.track_get_type(k) != Animation.TYPE_POSITION_3D:
			continue
		if not str(an.track_get_path(k)).ends_with(":Hip"):
			continue
		for i in an.track_get_key_count(k):
			var p: Vector3 = an.track_get_key_value(k, i)
			var g: Vector3 = rg * p
			g.x = hip_rest.x
			g.z = hip_rest.z
			an.track_set_key_value(k, i, rg.affine_inverse() * g)


func play(clip: String, blend: float = 0.2, speed: float = 1.0) -> void:
	if clip == _cur_clip and player_anim.is_playing():
		player_anim.speed_scale = speed
		return
	_cur_clip = clip
	player_anim.play(clip, blend, speed)


## Teste: mostra um clipe parado num instante.
func show_pose(clip: String, t: float) -> void:
	player_anim.play(clip)
	player_anim.seek(t, true)
	player_anim.pause()


func play_attack(kind: String, dur: float) -> void:
	super(kind, dur)
	if kind == "swing":
		_swing_var = (_swing_var + 1) % 2


func _set_overlay(clip: String, t: float, w: float, delta: float) -> void:
	_ov_clip = clip
	_ov_t = t
	_ov_w = lerpf(_ov_w, w, 1.0 - exp(-10.0 * delta))


## Copia a rotação dos braços do clipe de pose (mira, guarda) por cima da animação, e posiciona a mão.
func _apply_overlay(sk: Skeleton3D) -> void:
	if _ov_w > 0.01 and _ov_clip != "":
		var an: Animation = player_anim.get_animation(_ov_clip)
		for bn in ARM_BONES:
			var bi := sk.find_bone(bn)
			var tr := an.find_track(NodePath("Armature/Skeleton3D:" + bn), Animation.TYPE_ROTATION_3D)
			if bi < 0 or tr < 0:
				continue
			var q: Quaternion = an.rotation_track_interpolate(tr, _ov_t)
			sk.set_bone_pose_rotation(bi, sk.get_bone_pose_rotation(bi).slerp(q, _ov_w))
	var dip := maxf(_crouch_k, _land_k)
	if dip > 0.01:
		_crouch_legs(sk, dip)
	if _aim_w > 0.01:
		_aim_arms(sk, _aim_w)
	if _mel_w > 0.01:
		_melee_arms(sk, _mel_w)
	if _swing_p >= 0.0:
		_swing_arms(sk, _swing_p)
	if _use_p >= 0.0:
		_use_arms(sk, _use_p)
	_personality(sk)
	_place_hand(sk)


## Gira um osso em torno de um eixo do modelo (frente = +X, direita = +Z, cima = +Y).
func _twist(sk: Skeleton3D, name: String, axis: Vector3, angle: float) -> void:
	var bi := sk.find_bone(name)
	if bi < 0 or absf(angle) < 0.0001:
		return
	var g: Basis = sk.get_bone_global_pose(bi).basis
	var parent := sk.get_bone_parent(bi)
	var pb: Basis = sk.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(bi, (pb.inverse() * (Basis(axis, angle) * g)).get_rotation_quaternion())


## O "tempero": respiração, passada pesada com o tronco girando, cabeça olhando em volta, cansaço.
func _personality(sk: Skeleton3D) -> void:
	var fwd_axis := Vector3(0, 0, 1)  # girar em Z negativo = inclinar para frente
	var up_axis := Vector3(0, 1, 0)
	var roll_axis := Vector3(1, 0, 0)
	var len_c := maxf(player_anim.current_animation_length, 0.01)
	var ph := player_anim.current_animation_position / len_c * TAU
	var moving := _speed > 0.4
	var running := _speed > 4.5 and not airborne
	var breath := sin(_time * lerpf(1.6, 4.5, tired)) * lerpf(0.018, 0.06, tired)
	var pitch := breath + tired * 0.22  # cansado: encurvado
	var twist := 0.0
	var roll := 0.0
	var head_yaw := 0.0
	var head_pitch := tired * 0.28 - breath * 0.5
	if moving and not airborne and _cur_clip != "":
		var amp := 0.17 if running else 0.11
		twist = sin(ph) * amp  # ombros contra o quadril
		roll = cos(ph * 2.0) * (0.05 if running else 0.035)  # peso passando de um pé para o outro
		pitch += 0.05 if running else 0.0
		head_yaw = -twist * 0.8  # cabeça fica firme olhando à frente
		head_pitch += sin(ph * 2.0) * 0.025
	elif not moving and armed != "gun":
		# parado: olha em volta devagar, de vez em quando
		var t := _time * 0.35 + _seed
		head_yaw = sin(t) * sin(t * 0.37 + 1.3) * 0.55
		head_pitch += sin(t * 0.8) * 0.06
		twist = head_yaw * 0.25
	if armed == "gun":
		head_yaw = 0.0
		twist *= 0.3
	_twist(sk, "Waist", up_axis, twist * 0.5)
	_twist(sk, "Spine01", up_axis, twist * 0.5)
	_twist(sk, "Waist", fwd_axis, -pitch * 0.5)
	_twist(sk, "Spine02", fwd_axis, -pitch * 0.5)
	_twist(sk, "Spine01", roll_axis, roll)
	_twist(sk, "Head", up_axis, head_yaw)
	_twist(sk, "Head", fwd_axis, -head_pitch)


## Gira o osso `bone` para que a reta osso -> filho aponte para `dir` (tudo em espaço do esqueleto).
func _point_bone(sk: Skeleton3D, bone: int, child: int, dir: Vector3) -> void:
	var g: Transform3D = sk.get_bone_global_pose(bone)
	var cur: Vector3 = (sk.get_bone_global_pose(child).origin - g.origin).normalized()
	var q := Quaternion(cur, dir.normalized())
	var parent := sk.get_bone_parent(bone)
	var pb: Basis = sk.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	var new_basis: Basis = Basis(q) * g.basis
	sk.set_bone_pose_rotation(bone, (pb.inverse() * new_basis).get_rotation_quaternion())


## IK de dois ossos: leva a mão até `target` com o cotovelo para o lado do `pole`.
func _ik_arm(sk: Skeleton3D, up_i: int, fo_i: int, hand_i: int, target: Vector3, pole: Vector3) -> void:
	var a: Vector3 = sk.get_bone_global_pose(up_i).origin
	var b: Vector3 = sk.get_bone_global_pose(fo_i).origin
	var c: Vector3 = sk.get_bone_global_pose(hand_i).origin
	var l1 := a.distance_to(b)
	var l2 := b.distance_to(c)
	var to_t := target - a
	var dist := clampf(to_t.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.005)
	var dir := to_t.normalized()
	var along := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(l1 * l1 - along * along, 0.0))
	var side := (pole - dir * pole.dot(dir)).normalized()
	var elbow := a + dir * along + side * h
	_point_bone(sk, up_i, fo_i, elbow - a)
	var b2: Vector3 = sk.get_bone_global_pose(fo_i).origin
	_point_bone(sk, fo_i, hand_i, (a + dir * dist) - b2)


## Agachar / amortecer o pouso: desce o quadril e dobra os joelhos mantendo os pés onde estavam.
func _crouch_legs(sk: Skeleton3D, k: float) -> void:
	var hip := sk.find_bone("Hip")
	var root := sk.get_bone_parent(hip)
	var feet := {}
	for side in ["L", "R"]:
		var fi := sk.find_bone(side + "_Foot")
		feet[side] = sk.get_bone_global_pose(fi)
	var hg: Transform3D = sk.get_bone_global_pose(hip)
	var rg: Transform3D = sk.get_bone_global_pose(root)
	# parado: agacha fundo; andando agachado: quadril desce pouco (senão a passada vira um avanço com o joelho no chão)
	var drop := lerpf(0.10, 0.045, clampf(_speed / 1.3, 0.0, 1.0))
	var target: Vector3 = hg.origin + Vector3(0.0, -drop * k, -0.01 * k)
	sk.set_bone_pose_position(hip, rg.affine_inverse() * target)
	for side in ["L", "R"]:
		var th := sk.find_bone(side + "_Thigh")
		var ca := sk.find_bone(side + "_Calf")
		var fo := sk.find_bone(side + "_Foot")
		var ft: Transform3D = feet[side]
		_ik_arm(sk, th, ca, fo, ft.origin, Vector3(1.0, 0.0, 0.0))
		# o pé continua apoiado no chão
		var pb: Basis = sk.get_bone_global_pose(ca).basis
		sk.set_bone_pose_rotation(fo, (pb.inverse() * ft.basis).get_rotation_quaternion())


## Golpe de arma branca: guarda -> arma para trás do ombro -> arco diagonal -> recupera.
func _swing_arms(sk: Skeleton3D, p: float) -> void:
	var keys := [
		[0.0, Vector3(0.28, -0.12, 0.12)],
		[0.30, Vector3(-0.02, 0.16, 0.30)],
		[0.48, Vector3(0.40, 0.10, 0.06)],
		[0.66, Vector3(0.34, -0.32, -0.22)],
		[1.0, Vector3(0.28, -0.12, 0.12)],
	]
	if _swing_var == 1:  # varrida lateral, da direita para a esquerda
		keys = [
			[0.0, Vector3(0.28, -0.12, 0.12)],
			[0.30, Vector3(0.06, -0.02, 0.38)],
			[0.48, Vector3(0.38, -0.05, 0.02)],
			[0.66, Vector3(0.30, -0.06, -0.36)],
			[1.0, Vector3(0.28, -0.12, 0.12)],
		]
	var pos: Vector3 = keys[0][1]
	for i in range(keys.size() - 1):
		var t0: float = keys[i][0]
		var t1: float = keys[i + 1][0]
		if p >= t0 and p <= t1:
			var u := (p - t0) / (t1 - t0)
			u = u * u * (3.0 - 2.0 * u) if i != 1 else u * u  # o golpe acelera
			pos = (keys[i][1] as Vector3).lerp(keys[i + 1][1], u)
			break
	var sr: Vector3 = sk.get_bone_global_pose(sk.find_bone("R_Upperarm")).origin
	var sl: Vector3 = sk.get_bone_global_pose(sk.find_bone("L_Upperarm")).origin
	var mid := (sr + sl) * 0.5
	_ik_arm(sk, sk.find_bone("R_Upperarm"), sk.find_bone("R_Forearm"), sk.find_bone("R_Hand"), mid + pos, Vector3(0.0, -0.4, 1.0))
	_ik_arm(sk, sk.find_bone("L_Upperarm"), sk.find_bone("L_Forearm"), sk.find_bone("L_Hand"), mid + pos + Vector3(0.0, -0.04, -0.15), Vector3(0.0, -1.0, -0.8))
	# tronco acompanha: gira para trás na preparação e para frente no golpe
	var tw := 0.0
	if p < 0.3:
		tw = lerpf(0.0, 0.5, p / 0.3)
	elif p < 0.66:
		tw = lerpf(0.5, -0.55, (p - 0.3) / 0.36)
	else:
		tw = lerpf(-0.55, 0.0, (p - 0.66) / 0.34)
	_twist(sk, "Waist", Vector3(0, 1, 0), tw * 0.6)
	_twist(sk, "Spine02", Vector3(0, 1, 0), tw * 0.4)


## Comer / beber / curativo: a mão direita leva o item à boca (ou ao antebraço, no curativo).
func _use_arms(sk: Skeleton3D, p: float) -> void:
	var env := _smooth(0.0, 0.25, p) * (1.0 - _smooth(0.8, 1.0, p))
	var hd: Vector3 = sk.get_bone_global_pose(sk.find_bone("Head")).origin
	var sr: Vector3 = sk.get_bone_global_pose(sk.find_bone("R_Upperarm")).origin
	var sl: Vector3 = sk.get_bone_global_pose(sk.find_bone("L_Upperarm")).origin
	var mid := (sr + sl) * 0.5
	var rest := mid + Vector3(0.17, -0.18, 0.12)
	var tgt := rest
	var pole := Vector3(0.0, -1.0, 0.9)
	match _use_kind:
		"eat":
			var bite := 0.012 * sin(p * TAU * 4.0)
			tgt = rest.lerp(hd + Vector3(0.09, -0.07 + bite, 0.03), env)
		"drink":
			tgt = rest.lerp(hd + Vector3(0.08, -0.05, 0.03), env)
			_twist(sk, "Head", Vector3(0, 0, 1), 0.35 * env)  # cabeça para trás
		_:
			tgt = rest.lerp(mid + Vector3(0.20, -0.11 + 0.015 * sin(p * TAU * 5.0), -0.08), env)
	_ik_arm(sk, sk.find_bone("R_Upperarm"), sk.find_bone("R_Forearm"), sk.find_bone("R_Hand"), tgt, pole)


func _aim_arms(sk: Skeleton3D, w: float) -> void:
	var names := ["R_Upperarm", "R_Forearm", "L_Upperarm", "L_Forearm", "R_Hand", "L_Hand"]
	var orig := {}
	for n in names:
		orig[n] = sk.get_bone_pose_rotation(sk.find_bone(n))
	var sr: Vector3 = sk.get_bone_global_pose(sk.find_bone("R_Upperarm")).origin
	var sl: Vector3 = sk.get_bone_global_pose(sk.find_bone("L_Upperarm")).origin
	var mid := (sr + sl) * 0.5
	# espaço do modelo: frente = +X, direita = +Z, cima = +Y. A arma fica na linha mão direita -> mão esquerda.
	# o braço do modelo é curto (0,31 m): as mãos ficam perto do corpo e a arma aponta para a frente
	var r_low := Vector3(0.15, -0.13, 0.07)
	var r_hi := Vector3(0.19, 0.0, 0.05)
	var l_low := Vector3(0.26, -0.115, -0.01)
	var l_hi := Vector3(0.29, 0.0, -0.01)
	var rt: Vector3 = mid + r_low.lerp(r_hi, _raise)
	var lt: Vector3 = mid + l_low.lerp(l_hi, _raise)
	# coice: as mãos recuam e sobem um pouco
	var rec := clampf(_kick / 0.12, 0.0, 1.0) if _attack_kind == "shoot" else 0.0
	rt += Vector3(-0.035, 0.02, 0.0) * rec
	lt += Vector3(-0.03, 0.015, 0.0) * rec
	# recarga: mão esquerda vai ao cinto e volta com o carregador; arma desce um pouco
	_rel_w = lerpf(_rel_w, 1.0 if reloading else 0.0, 0.25)
	if _rel_w > 0.01:
		var u := reload_progress
		var out_h: float = _smooth(0.0, 0.22, u) * (1.0 - _smooth(0.45, 0.6, u))
		var ins: float = _smooth(0.55, 0.72, u) * (1.0 - _smooth(0.85, 0.98, u))
		lt = lt.lerp(mid + Vector3(0.0, -0.33, -0.09), out_h * _rel_w)
		lt = lt.lerp(mid + Vector3(0.22, -0.11, -0.02), ins * _rel_w)
		rt += Vector3(0.0, -0.035, 0.0) * _rel_w
	_ik_arm(sk, sk.find_bone("R_Upperarm"), sk.find_bone("R_Forearm"), sk.find_bone("R_Hand"), rt, Vector3(0.0, -1.0, 0.8))
	_ik_arm(sk, sk.find_bone("L_Upperarm"), sk.find_bone("L_Forearm"), sk.find_bone("L_Hand"), lt, Vector3(0.0, -1.0, -0.8))
	for n in names:
		var bi := sk.find_bone(n)
		sk.set_bone_pose_rotation(bi, (orig[n] as Quaternion).slerp(sk.get_bone_pose_rotation(bi), w))


## Guarda com arma branca: segura com as duas mãos à frente da cintura, a arma inclinada para cima e para a frente.
func _melee_arms(sk: Skeleton3D, w: float) -> void:
	var names := ["R_Upperarm", "R_Forearm", "L_Upperarm", "L_Forearm", "R_Hand", "L_Hand"]
	var orig := {}
	for n in names:
		orig[n] = sk.get_bone_pose_rotation(sk.find_bone(n))
	var sr: Vector3 = sk.get_bone_global_pose(sk.find_bone("R_Upperarm")).origin
	var sl: Vector3 = sk.get_bone_global_pose(sk.find_bone("L_Upperarm")).origin
	var mid := (sr + sl) * 0.5
	var sway := sin(_time * 1.6) * 0.008
	# só a mão direita segura a arma (à frente do quadril, antebraço relaxado); a esquerda continua balançando na animação
	var rt: Vector3 = mid + Vector3(0.17, -0.16 + sway, 0.15)
	_ik_arm(sk, sk.find_bone("R_Upperarm"), sk.find_bone("R_Forearm"), sk.find_bone("R_Hand"), rt, Vector3(0.0, -1.0, 0.9))
	for n in names:
		var bi := sk.find_bone(n)
		sk.set_bone_pose_rotation(bi, (orig[n] as Quaternion).slerp(sk.get_bone_pose_rotation(bi), w))


## Pivô da arma: origem 0,30 m antes da mão (na linha do antebraço), -Y = direção do antebraço.
func _place_hand(sk: Skeleton3D) -> void:
	var hi := sk.find_bone("R_Hand")
	var fi := sk.find_bone("R_Forearm")
	var xf := sk.global_transform
	var hp: Vector3 = xf * sk.get_bone_global_pose(hi).origin
	var fp: Vector3 = xf * sk.get_bone_global_pose(fi).origin
	var d := (hp - fp).normalized()
	if armed == "gun" and _aim_w > 0.5:
		var a := lerpf(0.12, 0.0, _raise)
		d = (xf.basis * Vector3(cos(a), sin(a), 0.0)).normalized()
	if armed == "melee" and _mel_w > 0.01 and _swing_p < 0.0:
		# a arma fica inclinada ~57° para cima e à frente, firme, andando ou correndo (não depende do balanço do braço)
		var f0: Vector3 = -global_transform.basis.z
		var want: Vector3 = (f0 * cos(1.0) + Vector3.UP * sin(1.0)).normalized()
		d = d.slerp(want, clampf(_mel_w * 1.3, 0.0, 1.0)).normalized()
	var y := -d
	var fwd: Vector3 = -global_transform.basis.z
	var up := Vector3.UP
	var k := clampf(absf(fwd.dot(y)), 0.0, 1.0)
	var ref := (-fwd).lerp(up, smoothstep(0.5, 0.9, k))
	ref = (ref - y * ref.dot(y)).normalized()
	var x := y.cross(ref).normalized()
	var z := x.cross(y).normalized()
	hand.global_transform = Transform3D(Basis(x, y, z), hp - d * HAND_BACK + y * 0.0)


func animate(speed: float, delta: float) -> void:
	if delta <= 0.0:
		return
	_time += delta
	_speed = speed
	var down: bool = pose == "down"
	# Morto: cai e fica no chão
	if down:
		if not _dead_started:
			_dead_started = true
			_cur_clip = "fall"
			player_anim.play("fall", 0.15, 1.2)
		if player_anim.current_animation_position > 2.5:
			player_anim.pause()
		_set_overlay("", 0.0, 0.0, delta)
		return
	_dead_started = false

	var crouch: bool = pose == "crouch"
	_crouch_k = lerpf(_crouch_k, 1.0 if crouch else 0.0, 1.0 - exp(-8.0 * delta))

	# Base: locomoção (ou pulo)
	if _was_air and not airborne:
		_land_k = 1.0
	_was_air = airborne
	_land_k = maxf(0.0, _land_k - delta * 4.5)
	if airborne:
		play("jump", 0.1, 1.2)
		if player_anim.current_animation_position > 1.1:
			player_anim.seek(1.1)
	elif crouch:
		if speed > 0.4:
			play("walk", 0.25, clampf(speed / 3.2, 0.5, 1.0) * 0.8)
		else:
			play("idle", 0.3)
	elif speed > 4.5:
		play("run", 0.2, clampf(speed / 6.0, 0.75, 1.3) * (1.0 - 0.2 * tired))
	elif speed > 0.4:
		play("walk", 0.2, clampf(speed / 3.2, 0.6, 1.4) * (1.0 - 0.25 * tired))
	else:
		play("idle", 0.3)

	# Braços: mira com arma de fogo, guarda com arma branca
	var ov_clip := ""
	var ov_t := 0.0
	var ov_w := 0.0
	var aim := 0.0
	var mel := 0.0
	if armed == "gun":
		aim = 1.0
	elif armed == "melee":
		mel = 1.0
	if _attack_kind != "":
		_attack_t += delta
		var p := clampf(_attack_t / _attack_dur, 0.0, 1.0)
		if _attack_kind == "swing":
			_swing_p = p
			_kick = sin(p * PI) * 0.3
		elif _attack_kind == "stomp":
			ov_clip = "slash"
			ov_t = lerpf(1.0, 3.0, p)
			ov_w = 1.0
			_kick = sin(p * PI) * 0.35
		elif _attack_kind == "shoot":
			_kick = (1.0 - p) * 0.12
		elif _attack_kind == "eat" or _attack_kind == "drink" or _attack_kind == "heal":
			_use_kind = _attack_kind
			_use_p = p
		if p >= 1.0:
			_attack_kind = ""
			_swing_p = -1.0
			_use_p = -1.0
	else:
		_swing_p = -1.0
		_use_p = -1.0
		_kick = lerpf(_kick, 0.0, 1.0 - exp(-10.0 * delta))
	_aim_w = lerpf(_aim_w, aim, 1.0 - exp(-10.0 * delta))
	_mel_w = lerpf(_mel_w, mel, 1.0 - exp(-10.0 * delta))
	_raise = lerpf(_raise, 1.0 if (aiming or _attack_kind == "shoot") else 0.0, 1.0 - exp(-9.0 * delta))
	_set_overlay(ov_clip, ov_t, ov_w, delta)

	# Corpo: inclina ao correr, recua no tiro, projeta no golpe e treme ao levar dano
	var want_lean := 0.0
	if speed > 4.5:
		want_lean = 0.07
	elif crouch:
		want_lean = 0.2
	_lean = lerpf(_lean, want_lean, 1.0 - exp(-6.0 * delta))
	_flinch = maxf(0.0, _flinch - delta * 3.0)
	# o modelo olha para +X (dele): inclinar para frente = girar em Z negativo; rolar de lado = girar em X
	_rot.rotation.z = -(_lean + _kick * (0.5 if _attack_kind == "swing" or _attack_kind == "stomp" else -0.6) + _flinch * 0.25)
	_rot.rotation.x = _flinch * 0.12 * _flinch_dir + shiver * 0.014 * sin(Time.get_ticks_msec() * 0.045)
	_rot.position.y = -0.04 * _crouch_k
