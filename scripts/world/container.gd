extends Node3D
## Armário, caixa de ferramentas, mala de carro... O conteúdo só é sorteado
## na primeira vez que o jogador abre (assim o mapa não gasta nada antes disso).

var title: String = "Caixa"
var loot_table: String = "generic"
var reach: float = 2.4  # distância máxima do jogador para poder abrir
var opened: bool = false
var contents: Array = []  # entradas {"id", "n", "dur"}

const SPOILABLE := ["egg", "apple", "carrot", "tomato", "juice", "sweet_tea", "chocolate", "milk"]
const GeneratorScript = preload("res://scripts/world/generator.gd")

var _marker: MeshInstance3D
static var _shared_mesh: Mesh
static var _shared_mat: Material


func _ready() -> void:
	add_to_group("containers")
	# Bolinha âmbar flutuando: some depois da primeira abertura (ainda não revistado)
	if _shared_mesh == null:
		var sphere := SphereMesh.new()
		sphere.radius = 0.07
		sphere.height = 0.14
		sphere.radial_segments = 8
		sphere.rings = 4
		_shared_mesh = sphere
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.7, 0.2)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.7, 0.2)
		mat.emission_energy_multiplier = 1.5
		_shared_mat = mat
	_marker = MeshInstance3D.new()
	_marker.mesh = _shared_mesh
	_marker.material_override = _shared_mat
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.visibility_range_end = 18.0
	_marker.position = Vector3(0.0, 0.3, 0.0)
	add_child(_marker)


func open_loot() -> void:
	if opened:
		return
	opened = true
	contents = ItemDB.roll_loot(loot_table)
	if loot_table == "fridge" and not _has_power():
		for e in contents:
			if str(e["id"]) in SPOILABLE:
				e["id"] = "spoiled_food"
	if _marker != null:
		_marker.queue_free()
		_marker = null


## Move até `n` unidades da posição `index` para a mochila `inv`. Devolve quantas passaram.
func take_to(inv, index: int, n: int) -> int:
	if index < 0 or index >= contents.size():
		return 0
	var e: Dictionary = contents[index]
	var want := mini(n, int(e["n"]))
	var moved: int = inv.add(str(e["id"]), want, float(e["dur"]))
	if moved <= 0:
		return 0
	e["n"] = int(e["n"]) - moved
	if int(e["n"]) <= 0:
		contents.remove_at(index)
	return moved


## Guarda até `n` unidades do item `uid` da mochila `inv` neste recipiente.
func put_from(inv, uid: int, n: int) -> int:
	var e: Dictionary = inv.find_uid(uid)
	if e.is_empty():
		return 0
	var id := str(e["id"])
	var dur := float(e["dur"])
	var moved: int = inv.remove_uid(uid, n)
	if moved <= 0:
		return 0
	if ItemDB.is_stackable(id):
		var merged := false
		for c in contents:
			if c["id"] == id:
				c["n"] = int(c["n"]) + moved
				merged = true
				break
		if not merged:
			contents.append({"id": id, "n": moved, "dur": 0.0})
	else:
		for i in moved:
			contents.append({"id": id, "n": 1, "dur": dur})
	return moved


func _has_power() -> bool:
	return GameManager.power_on or GeneratorScript.powered_near(get_tree(), global_position, 40.0)
