extends Node3D
## Modo de construção: mostra um "fantasma" da peça à frente do jogador (verde = pode, vermelho = não pode),
## deixa girar e confirmar. Gasta os materiais ao colocar.

const StructureScript = preload("res://scripts/world/structure.gd")

var player
var kind: String = ""
var active: bool = false
var _ghost: Node3D
var _extra_yaw: float = 0.0
var _ok: bool = false
var _pos := Vector3.ZERO
var _last_ok: int = -1


func start(k: String) -> bool:
	if not can_afford(k):
		GameManager.notify("Faltam materiais ou ferramenta: %s." % needs_text(k))
		return false
	cancel()
	kind = k
	active = true
	_extra_yaw = 0.0
	_last_ok = -1
	_ghost = StructureScript.make_visual(k)
	get_tree().current_scene.add_child(_ghost)
	GameManager.notify("Posicione e toque em COLOCAR. GIRAR muda a direção.")
	return true


func cancel() -> void:
	active = false
	if _ghost != null and is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null


func rotate_piece() -> void:
	_extra_yaw += PI / 4.0


func can_afford(k: String) -> bool:
	var d: Dictionary = StructureScript.KINDS[k]
	for c in d["cost"]:
		if player.inventory.count(str(c[0])) < int(c[1]):
			return false
	for t in d["needs"]:
		var any := false
		for opt in str(t).split("|"):
			if player.inventory.count(opt) > 0:
				any = true
		if not any:
			return false
	return true


static func needs_text(k: String) -> String:
	var d: Dictionary = StructureScript.KINDS[k]
	var parts: Array = []
	for c in d["cost"]:
		parts.append("%d× %s" % [int(c[1]), ItemDB.name_of(str(c[0]))])
	for t in d["needs"]:
		var names: Array = []
		for opt in str(t).split("|"):
			names.append(ItemDB.name_of(opt))
		parts.append(" ou ".join(names))
	return ", ".join(parts)


func _process(_delta: float) -> void:
	if not active:
		return
	if player == null or not is_instance_valid(player) or player.dead:
		cancel()
		return
	var yaw: float = player.rig.yaw
	var fwd := Basis(Vector3.UP, yaw) * Vector3(0, 0, -1)
	var d: Dictionary = StructureScript.KINDS[kind]
	var dist := 1.9 + (float(d["size"].z) if kind != "campfire" else 0.4)
	var p: Vector3 = player.global_position + fwd * dist
	p.x = snappedf(p.x, 0.25)
	p.z = snappedf(p.z, 0.25)
	# chão: raio de cima para baixo
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, player.global_position.y + 1.6, p.z), Vector3(p.x, player.global_position.y - 2.0, p.z), 1)
	var hit := space.intersect_ray(q)
	p.y = float(hit["position"].y) if not hit.is_empty() else player.global_position.y
	_pos = p
	_ghost.global_position = p
	_ghost.rotation.y = yaw + _extra_yaw
	_ok = _free_at(space, p, yaw + _extra_yaw, d["size"])
	var flag := 1 if _ok else 0
	if flag != _last_ok:
		_last_ok = flag
		StructureScript.tint_ghost(_ghost, _ok)


func _free_at(space: PhysicsDirectSpaceState3D, p: Vector3, yaw: float, size: Vector3) -> bool:
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x, maxf(size.y - 0.3, 0.2), size.z)
	var qs := PhysicsShapeQueryParameters3D.new()
	qs.shape = shape
	qs.transform = Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0, size.y * 0.5 + 0.15, 0))
	qs.collision_mask = 1 | 2 | 4
	qs.exclude = [player.get_rid()]
	return space.intersect_shape(qs, 1).is_empty()


func confirm() -> void:
	if not active:
		return
	if not _ok:
		GameManager.notify("Não dá para colocar aqui.")
		return
	if not can_afford(kind):
		GameManager.notify("Faltam materiais.")
		cancel()
		return
	var d: Dictionary = StructureScript.KINDS[kind]
	for c in d["cost"]:
		for i in int(c[1]):
			player.inventory.consume_one(str(c[0]))
	var s = StructureScript.new()
	s.setup(kind)
	s.hp *= 1.0 + 0.6 * Skills.f("carpentry")
	Skills.add_xp("carpentry", 14.0)
	get_tree().current_scene.add_child(s)
	s.global_position = _pos
	s.rotation.y = player.rig.yaw + _extra_yaw
	AudioManager.play("hit", -6.0, 1.5)
	GameManager.emit_sound(player.global_position, 18.0 if kind != "campfire" else 8.0)
	GameManager.notify("%s construída." % d["name"])
	if not can_afford(kind):
		cancel()
