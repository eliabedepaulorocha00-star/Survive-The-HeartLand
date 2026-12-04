extends StaticBody3D
## Porta de casa: abre/fecha com AÇÃO. Fechada, bloqueia o jogador e os zumbis (que a quebram a pancadas).
## Algumas vêm trancadas: só abrem com um pé de cabra (barulho) ou quebrando.

const W := 1.76
const H := 2.25
const T := 0.07

var open: bool = false
var locked: bool = false
var hp: float = 120.0
var blocks: bool = true
var kind: String = "door"

var _pivot: Node3D
var _shape: CollisionShape3D
var _ang: float = 0.0


func _ready() -> void:
	add_to_group("doors")
	collision_layer = 1
	collision_mask = 0
	_pivot = Node3D.new()
	add_child(_pivot)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(W, H, T)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.25, 0.16) if not locked else Color(0.30, 0.20, 0.13)
	mat.roughness = 0.9
	mi.material_override = mat
	mi.position = Vector3(W * 0.5, H * 0.5, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 70.0
	_pivot.add_child(mi)
	var knob := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.05
	sm.height = 0.1
	sm.radial_segments = 6
	sm.rings = 3
	knob.mesh = sm
	var km := StandardMaterial3D.new()
	km.albedo_color = Color(0.75, 0.62, 0.25)
	knob.material_override = km
	knob.position = Vector3(W - 0.15, 1.0, 0.08)
	knob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	knob.visibility_range_end = 25.0
	_pivot.add_child(knob)
	_shape = CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(W, H, 0.12)
	_shape.shape = sh
	_shape.position = Vector3(W * 0.5, H * 0.5, 0.0)
	add_child(_shape)
	_apply(true)


func _apply(instant: bool = false) -> void:
	blocks = not open
	_shape.disabled = open
	if instant:
		_ang = 1.75 if open else 0.0
		_pivot.rotation.y = _ang


func _process(delta: float) -> void:
	var want := 1.75 if open else 0.0
	if absf(_ang - want) > 0.005:
		_ang = move_toward(_ang, want, delta * 4.0)
		_pivot.rotation.y = _ang


func title() -> String:
	if locked:
		return "Porta trancada"
	return "Porta aberta" if open else "Porta fechada"


func action_label(_p = null) -> String:
	if locked:
		return "ARROMBAR"
	return "FECHAR" if open else "ABRIR"


func interact(player) -> void:
	if locked:
		var eq: Dictionary = player.inventory.equipped_entry()
		if not eq.is_empty() and str(eq.get("id", "")) == "crowbar":
			locked = false
			AudioManager.play_at("wood_break", global_position + Vector3(0, 1.0, 0), 0.0, 1.2)
			GameManager.emit_sound(global_position, 28.0)
			GameManager.notify("Você arrombou a porta (fez barulho)")
		else:
			GameManager.notify("Trancada. Equipe um pé de cabra para arrombar, ou quebre a pancadas.")
		return
	open = not open
	_apply()
	AudioManager.play_at("door_open" if open else "door_close", global_position + Vector3(0, 1.0, 0), -2.0)


## Dano de zumbis (e de qualquer coisa). Quebrou = some.
func damage(amount: float) -> bool:
	hp -= amount
	if hp <= 0.0:
		AudioManager.play_at("wood_break", global_position + Vector3(0, 1.0, 0), 2.0)
		queue_free()
		return true
	return false
