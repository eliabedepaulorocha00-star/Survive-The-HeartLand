extends RefCounted
## Carrocerias low-poly (data/cars/*.json, geradas dos GLB do usuário: 20 carros com interior).
## Cada modelo vira: 1 malha opaca (carroceria + interior, cor por vértice), 1 de vidro e 4 rodas.
## O modelo original aponta para +Z; o carro do jogo para -Z, então o nó "Model" gira 180°.

const DIR := "res://data/cars/"
const PICKUPS := [5, 12, 17]  # índices de Car_06/13/18 (caminhonetes)

static var _index: Array = []
static var _cache: Dictionary = {}
static var _mat_opaque: StandardMaterial3D
static var _mat_glass: StandardMaterial3D


static func count() -> int:
	_load_index()
	return _index.size()


static func pick(is_truck: bool, seed_value: int) -> int:
	_load_index()
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	if is_truck:
		return PICKUPS[r.randi() % PICKUPS.size()]
	var pool: Array = []
	for i in _index.size():
		if not PICKUPS.has(i):
			pool.append(i)
	return pool[r.randi() % pool.size()]


static func is_pickup(idx: int) -> bool:
	return PICKUPS.has(idx)


static func _load_index() -> void:
	if not _index.is_empty():
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DIR + "index.json"))
	if parsed is Array:
		_index = parsed


static func _arrays(part: Dictionary) -> Array:
	var f: Array = part["v"]
	var n: Array = part["n"]
	var c: Array = part["c"]
	var cnt := f.size() / 3
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var cc := PackedColorArray()
	v.resize(cnt)
	nn.resize(cnt)
	cc.resize(cnt)
	for i in cnt:
		v[i] = Vector3(f[i * 3], f[i * 3 + 1], f[i * 3 + 2])
		nn[i] = Vector3(n[i * 3], n[i * 3 + 1], n[i * 3 + 2])
		cc[i] = Color(c[i * 3] / 255.0, c[i * 3 + 1] / 255.0, c[i * 3 + 2] / 255.0)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_COLOR] = cc
	return arr


static func _mesh(parts: Array, glass := false) -> ArrayMesh:
	var all := _arrays(parts[0])
	for k in range(1, parts.size()):
		var a := _arrays(parts[k])
		for key in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR]:
			all[key] = all[key] + a[key]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
	m.surface_set_material(0, _glass_mat() if glass else _opaque_mat())
	return m


static func _opaque_mat() -> StandardMaterial3D:
	if _mat_opaque == null:
		_mat_opaque = StandardMaterial3D.new()
		_mat_opaque.vertex_color_use_as_albedo = true
		_mat_opaque.vertex_color_is_srgb = false
		_mat_opaque.roughness = 0.85
	return _mat_opaque


static func _glass_mat() -> StandardMaterial3D:
	if _mat_glass == null:
		_mat_glass = StandardMaterial3D.new()
		_mat_glass.albedo_color = Color(0.22, 0.28, 0.32, 0.62)
		_mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_glass.roughness = 0.1
		_mat_glass.metallic_specular = 0.8
		_mat_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat_glass.shadow_to_opacity = false
	return _mat_glass


## Devolve {"body","glass","wheels":{nome:{mesh,pos}},"size","seat"} (cacheado; as malhas são compartilhadas).
static func get_model(idx: int) -> Dictionary:
	_load_index()
	idx = clampi(idx, 0, _index.size() - 1)
	if _cache.has(idx):
		return _cache[idx]
	var data = JSON.parse_string(FileAccess.get_file_as_string(DIR + String(_index[idx]["file"])))
	var res := {"wheels": {}}
	res["body"] = _mesh([data["body"], data["interior"]])
	res["glass"] = _mesh([data["glass"]], true)
	for k in ["wheel_F_L", "wheel_F_R", "wheel_R_L", "wheel_R_R"]:
		var w: Dictionary = data[k]
		var p: Array = w["pos"]
		res["wheels"][k] = {"mesh": _mesh([w]), "pos": Vector3(-p[0], p[1], -p[2])}  # já no referencial do jogo
	var sz: Array = data["size"]
	res["size"] = Vector3(sz[0], sz[1], sz[2])
	var s: Array = data["seat"]
	res["seat"] = Vector3(-s[0], 0.0, -s[1])
	_cache[idx] = res
	return res
