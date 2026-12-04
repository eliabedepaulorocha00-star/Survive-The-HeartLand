extends StaticBody3D
## Janela de casa: vidro inteiro, quebrada ou barricada com tábuas.
## Quebrada, o jogador atravessa (AÇÃO) e zumbis perseguindo passam por ela.
## Barricar exige martelo equipado + 2 tábuas + 3 pregos.

const W := 1.2
const H := 1.1
const BASE := 1.0

enum S { GLASS, BROKEN, BOARDED }

var state: int = S.GLASS
var hp: float = 30.0
var blocks: bool = true
var kind: String = "window"

var _visual: Node3D
var _shape: CollisionShape3D
var _tp_t: float = 0.0
static var _glass_mat: StandardMaterial3D
static var _wood_mat: StandardMaterial3D
static var _shard_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("doors")
	collision_layer = 1
	collision_mask = 0
	_shape = CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(W, H, 0.12)
	_shape.shape = sh
	_shape.position = Vector3(0.0, BASE + H * 0.5, 0.0)
	add_child(_shape)
	_visual = Node3D.new()
	add_child(_visual)
	_set_state(state)


func _mats() -> void:
	if _glass_mat != null:
		return
	_glass_mat = StandardMaterial3D.new()
	_glass_mat.albedo_color = Color(0.25, 0.32, 0.36, 0.55)
	_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass_mat.roughness = 0.1
	_wood_mat = StandardMaterial3D.new()
	_wood_mat.albedo_color = Color(0.45, 0.33, 0.2)
	_wood_mat.roughness = 0.95
	_shard_mat = StandardMaterial3D.new()
	_shard_mat.albedo_color = Color(0.6, 0.7, 0.75, 0.7)
	_shard_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


func _part(size: Vector3, pos: Vector3, mat: Material, rot_z: float = 0.0) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation.z = deg_to_rad(rot_z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 60.0
	_visual.add_child(mi)


func _set_state(s: int) -> void:
	state = s
	_mats()
	for c in _visual.get_children():
		c.queue_free()
	var cy := BASE + H * 0.5
	# moldura
	_part(Vector3(W + 0.1, 0.07, 0.14), Vector3(0, BASE + 0.02, 0.0), _wood_mat)
	match s:
		S.GLASS:
			hp = 30.0
			blocks = true
			_shape.disabled = false
			_part(Vector3(W, H, 0.03), Vector3(0, cy, 0), _glass_mat)
		S.BROKEN:
			blocks = false
			_shape.disabled = true
			# cacos no peitoril e em cima
			for i in 5:
				_part(Vector3(0.09, 0.2, 0.02), Vector3(-0.5 + i * 0.25, BASE + 0.12, 0), _shard_mat, 20.0 * (i - 2))
			for i in 3:
				_part(Vector3(0.08, 0.18, 0.02), Vector3(-0.35 + i * 0.35, BASE + H - 0.1, 0), _shard_mat, 160.0 - 25.0 * i)
		S.BOARDED:
			hp = 160.0
			blocks = true
			_shape.disabled = false
			for i in 3:
				_part(Vector3(W + 0.25, 0.2, 0.07), Vector3(0, BASE + 0.2 + i * 0.35, 0.03), _wood_mat, 5.0 - 5.0 * i)


func title() -> String:
	match state:
		S.GLASS:
			return "Janela"
		S.BROKEN:
			return "Janela quebrada"
	return "Janela barricada"


func _can_board(player) -> bool:
	var eq: Dictionary = player.inventory.equipped_entry()
	return not eq.is_empty() and str(eq.get("id", "")) == "hammer" \
		and player.inventory.count("plank") >= 2 and player.inventory.count("nails") >= 3


func action_label(player = null) -> String:
	if player == null:
		return "AÇÃO"
	match state:
		S.GLASS:
			return "QUEBRAR"
		S.BROKEN:
			return "BARRICAR" if _can_board(player) else "PASSAR"
	return "DESMONTAR"


func interact(player) -> void:
	match state:
		S.GLASS:
			_break(true)
		S.BROKEN:
			if _can_board(player):
				player.inventory.consume_n("plank", 2)
				player.inventory.consume_n("nails", 3)
				_set_state(S.BOARDED)
				AudioManager.play_at("hammer", global_position + Vector3(0, 1.5, 0), 0.0)
				GameManager.emit_sound(global_position, 14.0)
				GameManager.notify("Janela barricada")
			else:
				var side := signf((player.global_position - global_position).dot(global_transform.basis.z))
				if side == 0.0:
					side = 1.0
				var p: Vector3 = global_position - global_transform.basis.z * side * 1.4
				p.y = player.global_position.y
				player.global_position = p
				player.velocity = Vector3.ZERO
		S.BOARDED:
			player.inventory.add("plank", 1)
			_set_state(S.BROKEN)
			AudioManager.play_at("wood_break", global_position + Vector3(0, 1.5, 0), -6.0, 1.3)
			GameManager.emit_sound(global_position, 12.0)
			GameManager.notify("Você desmontou a barricada (+1 tábua)")


func _break(noisy: bool) -> void:
	_set_state(S.BROKEN)
	AudioManager.play_at("glass_break", global_position + Vector3(0, 1.5, 0), 1.0)
	if noisy:
		GameManager.emit_sound(global_position, 30.0)
		GameManager.notify("Você quebrou a janela (fez barulho)")


## Dano de zumbis / do jogador. Vidro quebra de uma vez; tábuas aguentam mais.
func damage(amount: float) -> bool:
	if state == S.BROKEN:
		return false
	hp -= amount
	if hp <= 0.0:
		_break(false)
		GameManager.emit_sound(global_position, 18.0)
		return true
	return false


func _physics_process(delta: float) -> void:
	if state != S.BROKEN:
		return
	_tp_t -= delta
	if _tp_t > 0.0:
		return
	_tp_t = 0.4
	var fwd := global_transform.basis.z
	for z in get_tree().get_nodes_in_group("zombies"):
		if not is_instance_valid(z) or int(z.state) != 3:  # CHASE
			continue
		var rel: Vector3 = z.global_position - global_position
		if rel.length() > 2.2 or absf(rel.dot(fwd)) > 1.8:
			continue
		var pl = z._player
		if pl == null or not is_instance_valid(pl):
			continue
		var prel: Vector3 = pl.global_position - global_position
		if prel.length() > 16.0:
			continue
		# só se o jogador está do outro lado da parede
		if signf(rel.dot(fwd)) == signf(prel.dot(fwd)):
			continue
		var side := signf(rel.dot(fwd))
		var dest := global_position - fwd * side * 1.3
		dest.y = z.global_position.y
		z.global_position = dest
		_tp_t = 2.0
		break
