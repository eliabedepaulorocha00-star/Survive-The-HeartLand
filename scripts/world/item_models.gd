extends RefCounted
## Modelos 3D low-poly dos itens, montados por código (latas, garrafas, armas, ferramentas...).
## Cada item vira UMA malha com uma superfície por cor, guardada em cache (itens iguais compartilham).
##   ItemModels.ground_mesh(id)  -> malha do item deitado/apoiado no chão (base em y=0)
##   ItemModels.held_mesh(id)    -> malha da arma na mão: comprimento ao longo de +Y, origem na empunhadura;
##                                  nas armas de fogo o cano aponta para +Y e o "alto" da arma é +Z.
## Para trocar por modelos .glb de verdade no futuro, basta o jogo procurar res://assets/items/<id>.glb antes.

static var _cache: Dictionary = {}

# Paleta
const STEEL := Color(0.62, 0.64, 0.68)
const DARK_STEEL := Color(0.22, 0.23, 0.26)
const GUN_BLACK := Color(0.12, 0.12, 0.14)
const WOOD := Color(0.48, 0.32, 0.18)
const DARK_WOOD := Color(0.30, 0.19, 0.11)
const BRASS := Color(0.78, 0.60, 0.22)
const RED := Color(0.72, 0.14, 0.12)
const WHITE := Color(0.90, 0.90, 0.88)
const RUBBER := Color(0.10, 0.10, 0.10)


# --- Construtor de malha ---

class Builder:
	var surf: Dictionary = {}
	var xf := Transform3D.IDENTITY
	var cache: Dictionary = {}

	func _arrays(key: String, mesh: Mesh) -> Array:
		if not cache.has(key):
			cache[key] = mesh.get_mesh_arrays()
		return cache[key]

	func _push(color: Color, arrays: Array, t: Transform3D) -> void:
		var key := color.to_html(false)
		if not surf.has(key):
			surf[key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "i": PackedInt32Array(), "c": color}
		var s: Dictionary = surf[key]
		var bv: PackedVector3Array = s["v"]
		var bn: PackedVector3Array = s["n"]
		var bi: PackedInt32Array = s["i"]
		var base := bv.size()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var full := xf * t
		for k in verts.size():
			bv.append(full * verts[k])
			bn.append((full.basis * norms[k]).normalized())
		for k in idx.size():
			bi.append(base + idx[k])
		s["v"] = bv
		s["n"] = bn
		s["i"] = bi

	static func _t(pos: Vector3, rot_deg: Vector3, scl: Vector3) -> Transform3D:
		var b := Basis.from_euler(rot_deg * (PI / 180.0))
		b = b * Basis.from_scale(scl)
		return Transform3D(b, pos)

	func box(size: Vector3, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO) -> void:
		var m := BoxMesh.new()
		m.size = size
		_push(color, _arrays("b%s" % str(size), m), _t(pos, rot_deg, Vector3.ONE))

	func cyl(r_top: float, r_bot: float, h: float, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO, segs: int = 10) -> void:
		var m := CylinderMesh.new()
		m.top_radius = r_top
		m.bottom_radius = r_bot
		m.height = h
		m.radial_segments = segs
		m.rings = 1
		_push(color, _arrays("c%.3f_%.3f_%.3f_%d" % [r_top, r_bot, h, segs], m), _t(pos, rot_deg, Vector3.ONE))

	func sphere(r: float, pos: Vector3, color: Color, scl: Vector3 = Vector3.ONE, segs: int = 10) -> void:
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0
		m.radial_segments = segs
		m.rings = maxi(segs / 2, 3)
		_push(color, _arrays("s%.3f_%d" % [r, segs], m), _t(pos, Vector3.ZERO, scl))

	func torus(r_in: float, r_out: float, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO) -> void:
		var m := TorusMesh.new()
		m.inner_radius = r_in
		m.outer_radius = r_out
		m.rings = 14
		m.ring_segments = 6
		_push(color, _arrays("t%.3f_%.3f" % [r_in, r_out], m), _t(pos, rot_deg, Vector3.ONE))

	func prism(size: Vector3, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO) -> void:
		var m := PrismMesh.new()
		m.size = size
		_push(color, _arrays("p%s" % str(size), m), _t(pos, rot_deg, Vector3.ONE))

	static var _bm: Dictionary = {}

	static func _bmat(color: Color) -> StandardMaterial3D:
		var key := color.to_html(false)
		if _bm.has(key):
			return _bm[key]
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.75
		_bm[key] = m
		return m

	## Extruda uma silhueta lateral (pontos Vector2(y, z), sentido anti-horário) ao longo de X.
	func profile(pts: Array, thick: float, color: Color, x_off: float = 0.0, smooth: int = 0) -> void:
		var poly := PackedVector2Array(pts)
		for _it in smooth:
			var cut := PackedVector2Array()
			for i in poly.size():
				var a: Vector2 = poly[i]
				var c: Vector2 = poly[(i + 1) % poly.size()]
				cut.append(a.lerp(c, 0.25))
				cut.append(a.lerp(c, 0.75))
			poly = cut
		var area := 0.0
		for i in poly.size():
			var a: Vector2 = poly[i]
			var c: Vector2 = poly[(i + 1) % poly.size()]
			area += a.x * c.y - c.x * a.y
		if area < 0.0:
			poly.reverse()
		var tris := Geometry2D.triangulate_polygon(poly)
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var idx := PackedInt32Array()
		var hx := thick * 0.5
		for side in [1.0, -1.0]:
			var base := v.size()
			for q in poly:
				v.append(Vector3(x_off + hx * side, q.x, q.y))
				n.append(Vector3(side, 0, 0))
			for k in range(0, tris.size(), 3):
				if side > 0.0:
					idx.append_array([base + tris[k], base + tris[k + 1], base + tris[k + 2]])
				else:
					idx.append_array([base + tris[k], base + tris[k + 2], base + tris[k + 1]])
		for i in poly.size():
			var a: Vector2 = poly[i]
			var c: Vector2 = poly[(i + 1) % poly.size()]
			var d := c - a
			if d.length() < 0.0001:
				continue
			var nn := Vector3(0, d.y, -d.x).normalized()
			var base := v.size()
			v.append(Vector3(x_off + hx, a.x, a.y))
			v.append(Vector3(x_off + hx, c.x, c.y))
			v.append(Vector3(x_off - hx, c.x, c.y))
			v.append(Vector3(x_off - hx, a.x, a.y))
			for k in 4:
				n.append(nn)
			idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_INDEX] = idx
		_push(color, arr, Transform3D.IDENTITY)

	func min_y() -> float:
		var lo := 1.0e9
		for k in surf:
			for v in surf[k]["v"]:
				lo = minf(lo, v.y)
		return lo

	func finish(lift: bool) -> ArrayMesh:
		var dy := -min_y() if lift else 0.0
		var am := ArrayMesh.new()
		for k in surf:
			var s: Dictionary = surf[k]
			var verts: PackedVector3Array = s["v"]
			if dy != 0.0:
				for i in verts.size():
					verts[i] = verts[i] + Vector3(0.0, dy, 0.0)
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_NORMAL] = s["n"]
			arr[Mesh.ARRAY_INDEX] = s["i"]
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var idx := am.get_surface_count() - 1
			am.surface_set_material(idx, _bmat(s["c"]))
		return am


# --- Modelos .glb de armas (assets/items) ---
# [arquivo, direção do cano no modelo, comprimento em metros, onde fica a empunhadura (0 = coronha, 1 = boca), altura da empunhadura (0 = baixo, 1 = topo)]
const GLB := {
	"revolver": ["Colt_M1917_Revolver", Vector3(0, 0, 1), 0.30, 0.12, 0.25],
	"sw_victory": ["SW_Victory_Model", Vector3(0, 0, 1), 0.28, 0.12, 0.25],
	"shotgun": ["Winchester_Model_1897", Vector3(-1, 0, 0), 1.05, 0.32, 0.35],
	"hunting_rifle": ["M1903A4_Sniper_Rifle", Vector3(-1, 0, 0), 1.10, 0.31, 0.30],
	"rifle_22": ["M1941_Johnson_Rifle", Vector3(0, 0, -1), 1.05, 0.30, 0.38],
	"enfield": ["M1917_Enfield_Rifle", Vector3(-0.4775, 0.2447, -0.8438), 1.17, 0.27, 0.42],
	"m3_grease": ["M3_Grease_Gun", Vector3(0, 0, 1), 0.57, 0.25, 0.28],
	"reising": ["Reising_M50_SMG", Vector3(-1, 0, 0), 0.80, 0.31, 0.30],
	"m42": ["United_Defense_M42", Vector3(-1, 0, 0), 0.80, 0.30, 0.35],
	"stevens_620": ["Stevens_Model_620A", Vector3(-0.5593, 0.3639, -0.7448), 1.15, 0.30, 0.42],
	"remington_11": ["Remington_Model_11", Vector3(0.0, 0.0846, -0.9964), 1.10, 0.30, 0.38],
}
static var _glb_xf: Dictionary = {}
static var _spec_cache: Dictionary = {}

# Armas brancas e pistola do pacote de props (os modelos vêm com "cima" = +Z).
# id: [direção da ponta/cano no modelo, direção "lateral/cima" no modelo]
const PROP_HELD := {
	"bat": [Vector3(0, 0, -1), Vector3(1, 0, 0)],
	"axe": [Vector3(0, 0, 1), Vector3(1, 0, 0)],
	"machete": [Vector3(1, 0, 0), Vector3(0, 1, 0)],
	"kitchen_knife": [Vector3(1, 0, 0), Vector3(0, 1, 0)],
	"hunting_knife": [Vector3(1, 0, 0), Vector3(0, 1, 0)],
	"crowbar": [Vector3(1, 0, 0), Vector3(0, 1, 0)],
	"frying_pan": [Vector3(-1, 0, 0), Vector3(0, 1, 0)],
	"shovel": [Vector3(0, 0, 1), Vector3(0, 1, 0)],
	"pipe": [Vector3(1, 0, 0), Vector3(0, 1, 0)],
	"pitchfork": [Vector3(0, 0, 1), Vector3(1, 0, 0)],
	"nail_plank": [Vector3(0, 0, 1), Vector3(1, 0, 0)],
	"golf_club": [Vector3(0, 0, -1), Vector3(1, 0, 0)],
	"sledgehammer": [Vector3(0, 0, 1), Vector3(1, 0, 0)],
	"hammer": [Vector3(0, 0, 1), Vector3(1, 0, 0)],
	"wrench": [Vector3(0, 0, 1), Vector3(1, 0, 0)],
	"pistol": [Vector3(1, 0, 0), Vector3(0, 0, 1)],
}


static func has_glb(id: String) -> bool:
	return not _spec(id).is_empty()


## Descrição do modelo .glb do item (vazia se não houver): path, fw, up, len, gf, gh, held.
static func _spec(id: String) -> Dictionary:
	if _spec_cache.has(id):
		return _spec_cache[id]
	var out := {}
	if GLB.has(id):
		var g: Array = GLB[id]
		out = {"path": "res://assets/items/%s.glb" % g[0], "fw": g[1], "up": Vector3.ZERO, "len": g[2], "gf": g[3], "gh": g[4], "held": true}
	elif ResourceLoader.exists("res://assets/items/props/%s.glb" % id):
		var path := "res://assets/items/props/%s.glb" % id
		if PROP_HELD.has(id):
			var h: Array = PROP_HELD[id]
			var is_gun := id == "pistol"
			out = {"path": path, "fw": h[0], "up": h[1], "len": float(ItemDB.get_item(id).get("len", 0.5)), "gf": 0.30 if is_gun else 0.08, "gh": 0.30 if is_gun else 0.5, "held": true}
		else:
			out = {"path": path, "held": false}
	_spec_cache[id] = out
	return out


## Transformação do modelo .glb para o espaço da arma (cano +Y, cima +Z, empunhadura na origem).
static func _glb_info(id: String, scene_root: Node3D) -> Dictionary:
	if _glb_xf.has(id):
		return _glb_xf[id]
	var spec := _spec(id)
	var info := {}
	var bb := _mesh_aabb(scene_root, Transform3D.IDENTITY)
	if bool(spec["held"]):
		var fw: Vector3 = (spec["fw"] as Vector3).normalized()
		var upv: Vector3 = spec["up"]
		if upv == Vector3.ZERO:
			upv = Vector3.UP
		var up := (upv - fw * upv.dot(fw)).normalized()
		var rt := fw.cross(up)
		var rot := Basis(rt, fw, up).transposed()  # nativo -> arma
		var lo := Vector3(1e9, 1e9, 1e9)
		var hi := -lo
		for i in 8:
			var q := rot * bb.get_endpoint(i)
			lo = lo.min(q)
			hi = hi.max(q)
		var sc: float = float(spec["len"]) / maxf(hi.y - lo.y, 0.001)
		var grip := Vector3((lo.x + hi.x) * 0.5, lo.y + float(spec["gf"]) * (hi.y - lo.y), lo.z + float(spec["gh"]) * (hi.z - lo.z))
		info = {"xf": Transform3D(rot * sc, -(grip * sc)), "lo_z": (lo.z - grip.z) * sc}
	else:
		# item comum: o modelo vem com "cima" = +Z; o tamanho segue o modelo feito por código
		var ref := ground_mesh(id).get_aabb()
		var ref_len := maxf(ref.size.x, maxf(ref.size.y, ref.size.z))
		var rot := Basis(Vector3.RIGHT, -PI * 0.5)
		var lo := Vector3(1e9, 1e9, 1e9)
		var hi := -lo
		for i in 8:
			var q := rot * bb.get_endpoint(i)
			lo = lo.min(q)
			hi = hi.max(q)
		var cur := maxf(hi.x - lo.x, maxf(hi.y - lo.y, hi.z - lo.z))
		var sc: float = ref_len * 1.2 / maxf(cur, 0.001)
		var ctr := Vector3((lo.x + hi.x) * 0.5, lo.y, (lo.z + hi.z) * 0.5)
		info = {"xf": Transform3D(rot * sc, -(ctr * sc)), "lo_z": 0.0}
	_glb_xf[id] = info
	return info


static func _mesh_aabb(n: Node, t: Transform3D) -> AABB:
	var xf := t
	if n is Node3D:
		xf = t * (n as Node3D).transform
	var out := AABB()
	var first := true
	if n is MeshInstance3D:
		out = xf * (n as MeshInstance3D).mesh.get_aabb()
		first = false
	for c in n.get_children():
		var a := _mesh_aabb(c, xf)
		if a.size != Vector3.ZERO:
			out = a if first else out.merge(a)
			first = false
	return out


static func _glb_node(id: String, ground: bool) -> Node3D:
	var spec := _spec(id)
	var scene: PackedScene = load(spec["path"])
	var model: Node3D = scene.instantiate()
	var info := _glb_info(id, model)
	var holder := Node3D.new()
	holder.add_child(model)
	model.transform = info["xf"]
	if ground and bool(spec["held"]):
		# deita a arma: comprimento ao longo de -Z, "cima" para +Y, encostada no chão
		var outer := Node3D.new()
		outer.add_child(holder)
		holder.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		outer.position.y = -float(info["lo_z"])
		var top := Node3D.new()
		top.add_child(outer)
		return top
	return holder


## Nó da arma na mão (origem na empunhadura).
static func held_node(id: String) -> Node3D:
	if has_glb(id) and bool(_spec(id)["held"]):
		return _glb_node(id, false)
	var mi := MeshInstance3D.new()
	mi.mesh = held_mesh(id)
	return mi


## Nó do item no chão (base em y=0).
static func ground_node(id: String) -> Node3D:
	if has_glb(id):
		return _glb_node(id, true)
	var mi := MeshInstance3D.new()
	mi.mesh = ground_mesh(id)
	mi.scale = Vector3.ONE * 1.3
	mi.position.y = 0.02
	return mi


# --- API ---

static func ground_mesh(id: String) -> ArrayMesh:
	var key := "g_" + id
	if _cache.has(key):
		return _cache[key]
	var b := Builder.new()
	var data := ItemDB.get_item(id)
	var weapon: bool = data.has("len")
	if weapon:
		b.xf = Transform3D(Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0)), Vector3.ZERO)
		_weapon(b, id)
		b.xf = Transform3D.IDENTITY
	else:
		if not _item(b, id):
			_fallback(b, id)
	var mesh := b.finish(true)
	_cache[key] = mesh
	return mesh


static func held_mesh(id: String) -> ArrayMesh:
	var key := "h_" + id
	if _cache.has(key):
		return _cache[key]
	var b := Builder.new()
	_weapon(b, id)
	var mesh := b.finish(false)
	_cache[key] = mesh
	return mesh


## Altura aproximada do item no chão (para o brilho/etiqueta).
static func _fallback(b: Builder, id: String) -> void:
	var weight: float = ItemDB.weight_of(id)
	var s := clampf(0.10 + weight * 0.06, 0.10, 0.40)
	b.box(Vector3(s * 1.3, s * 0.6, s), Vector3(0.0, s * 0.3, 0.0), ItemDB.color_of(id))


# --- Armas (comprimento ao longo de +Y) ---

static func _weapon(b: Builder, id: String) -> void:
	if _shaped(b, id):
		return
	match id:
		"bat":
			b.cyl(0.018, 0.018, 0.22, Vector3(0, 0.11, 0), Color(0.30, 0.22, 0.14))  # cabo
			b.cyl(0.020, 0.040, 0.28, Vector3(0, 0.36, 0), WOOD)
			b.cyl(0.040, 0.042, 0.34, Vector3(0, 0.67, 0), WOOD)
			b.sphere(0.042, Vector3(0, 0.84, 0), WOOD, Vector3(1, 0.5, 1))
			b.cyl(0.024, 0.024, 0.03, Vector3(0, -0.005, 0), DARK_WOOD)  # nó do cabo
		"axe":
			b.cyl(0.018, 0.016, 0.72, Vector3(0, 0.36, 0), WOOD)
			b.box(Vector3(0.04, 0.16, 0.07), Vector3(0, 0.68, 0.0), DARK_STEEL)
			b.prism(Vector3(0.16, 0.20, 0.03), Vector3(0.0, 0.69, 0.10), STEEL, Vector3(0, 90, 90))
			b.box(Vector3(0.05, 0.08, 0.05), Vector3(0, 0.72, -0.045), DARK_STEEL)
		"machete":
			b.cyl(0.016, 0.016, 0.16, Vector3(0, 0.08, 0), RUBBER)
			b.box(Vector3(0.05, 0.015, 0.03), Vector3(0, 0.165, 0), DARK_STEEL)
			b.box(Vector3(0.01, 0.50, 0.075), Vector3(0, 0.43, 0.012), STEEL)
			b.prism(Vector3(0.075, 0.06, 0.01), Vector3(0, 0.71, 0.012), STEEL, Vector3(0, 90, 0))
		"kitchen_knife":
			b.box(Vector3(0.025, 0.11, 0.015), Vector3(0, 0.055, 0), DARK_WOOD)
			b.box(Vector3(0.006, 0.17, 0.034), Vector3(0, 0.195, 0), STEEL)
		"hunting_knife":
			b.cyl(0.015, 0.015, 0.11, Vector3(0, 0.055, 0), Color(0.25, 0.16, 0.10))
			b.box(Vector3(0.05, 0.012, 0.02), Vector3(0, 0.116, 0), BRASS)
			b.box(Vector3(0.007, 0.15, 0.03), Vector3(0, 0.20, 0), STEEL)
		"crowbar":
			b.cyl(0.013, 0.013, 0.62, Vector3(0, 0.31, 0), Color(0.12, 0.16, 0.30))
			b.cyl(0.013, 0.013, 0.16, Vector3(0, 0.66, 0.045), Color(0.12, 0.16, 0.30), Vector3(-30, 0, 0))
			b.box(Vector3(0.02, 0.06, 0.03), Vector3(0, 0.74, 0.085), Color(0.12, 0.16, 0.30))
			b.cyl(0.013, 0.013, 0.12, Vector3(0, -0.02, -0.03), Color(0.12, 0.16, 0.30), Vector3(25, 0, 0))
		"frying_pan":
			b.cyl(0.016, 0.014, 0.28, Vector3(0, 0.14, 0), RUBBER)
			b.cyl(0.14, 0.12, 0.04, Vector3(0, 0.40, 0), DARK_STEEL, Vector3(0, 0, 0), 14)
			b.cyl(0.115, 0.115, 0.01, Vector3(0, 0.425, 0), Color(0.08, 0.08, 0.09), Vector3(0, 0, 0), 14)
		"shovel":
			b.cyl(0.017, 0.017, 0.80, Vector3(0, 0.40, 0), WOOD)
			b.box(Vector3(0.09, 0.03, 0.03), Vector3(0, 0.81, 0), DARK_WOOD)
			b.prism(Vector3(0.20, 0.12, 0.012), Vector3(0, 0.04, 0.01), STEEL, Vector3(0, 0, 180))
			b.box(Vector3(0.20, 0.14, 0.012), Vector3(0, 0.15, 0.01), STEEL)
		"pipe":
			b.cyl(0.022, 0.022, 0.80, Vector3(0, 0.40, 0), Color(0.40, 0.40, 0.44), Vector3.ZERO, 8)
			b.cyl(0.028, 0.028, 0.03, Vector3(0, 0.79, 0), DARK_STEEL, Vector3.ZERO, 8)
			b.cyl(0.028, 0.028, 0.03, Vector3(0, 0.01, 0), DARK_STEEL, Vector3.ZERO, 8)
		"pitchfork":
			b.cyl(0.017, 0.017, 1.00, Vector3(0, 0.50, 0), WOOD)
			b.box(Vector3(0.20, 0.025, 0.02), Vector3(0, 1.00, 0), STEEL)
			for x in [-0.09, 0.0, 0.09]:
				b.box(Vector3(0.012, 0.22, 0.012), Vector3(x, 1.12, 0), STEEL)
		"nail_plank":
			b.box(Vector3(0.08, 0.80, 0.025), Vector3(0, 0.40, 0), Color(0.55, 0.42, 0.26))
			for i in 5:
				b.cyl(0.004, 0.004, 0.07, Vector3((float(i % 2) - 0.5) * 0.04, 0.58 + float(i) * 0.05, 0.04), Color(0.55, 0.55, 0.58), Vector3(90, 0, 0), 5)
		"golf_club":
			b.cyl(0.008, 0.011, 0.90, Vector3(0, 0.45, 0), Color(0.70, 0.70, 0.74), Vector3.ZERO, 6)
			b.cyl(0.013, 0.013, 0.25, Vector3(0, 0.12, 0), RUBBER, Vector3.ZERO, 6)
			b.box(Vector3(0.04, 0.05, 0.09), Vector3(0, 0.92, 0.04), STEEL)
		"sledgehammer":
			b.cyl(0.020, 0.018, 0.88, Vector3(0, 0.44, 0), WOOD)
			b.box(Vector3(0.20, 0.10, 0.10), Vector3(0, 0.90, 0), DARK_STEEL)
			b.box(Vector3(0.015, 0.10, 0.11), Vector3(0.10, 0.90, 0), STEEL)
			b.box(Vector3(0.015, 0.10, 0.11), Vector3(-0.10, 0.90, 0), STEEL)
		"hammer":
			b.cyl(0.015, 0.014, 0.30, Vector3(0, 0.15, 0), WOOD)
			b.box(Vector3(0.12, 0.04, 0.04), Vector3(0, 0.32, 0), DARK_STEEL)
			b.box(Vector3(0.04, 0.05, 0.045), Vector3(0.07, 0.32, 0), STEEL)
		"wrench":
			b.box(Vector3(0.03, 0.34, 0.012), Vector3(0, 0.17, 0), STEEL)
			b.cyl(0.04, 0.04, 0.012, Vector3(0, 0.36, 0), STEEL, Vector3(90, 0, 0), 8)
			b.box(Vector3(0.03, 0.05, 0.014), Vector3(0.03, 0.40, 0), DARK_STEEL)
		"pistol":
			b.box(Vector3(0.032, 0.20, 0.034), Vector3(0, 0.10, 0.045), DARK_STEEL)  # ferrolho
			b.box(Vector3(0.026, 0.19, 0.020), Vector3(0, 0.10, 0.018), GUN_BLACK)
			b.box(Vector3(0.030, 0.07, 0.085), Vector3(0, 0.00, -0.035), GUN_BLACK, Vector3(-12, 0, 0))  # empunhadura
			b.box(Vector3(0.008, 0.02, 0.03), Vector3(0, 0.07, -0.01), GUN_BLACK)  # gatilho
			b.box(Vector3(0.008, 0.012, 0.012), Vector3(0, 0.19, 0.067), STEEL)  # massa de mira
		"revolver":
			b.box(Vector3(0.034, 0.10, 0.050), Vector3(0, 0.05, 0.03), DARK_STEEL)
			b.cyl(0.032, 0.032, 0.07, Vector3(0, 0.06, 0.03), STEEL, Vector3.ZERO, 8)  # tambor
			b.cyl(0.011, 0.011, 0.20, Vector3(0, 0.20, 0.045), DARK_STEEL, Vector3.ZERO, 7)  # cano
			b.box(Vector3(0.028, 0.06, 0.09), Vector3(0, -0.01, -0.035), DARK_WOOD, Vector3(-18, 0, 0))
			b.box(Vector3(0.008, 0.012, 0.014), Vector3(0, 0.30, 0.062), STEEL)
		"shotgun":
			b.cyl(0.013, 0.013, 0.62, Vector3(0, 0.42, 0.030), DARK_STEEL, Vector3.ZERO, 8)  # cano
			b.cyl(0.011, 0.011, 0.40, Vector3(0, 0.34, 0.0), DARK_STEEL, Vector3.ZERO, 8)  # tubo do carregador
			b.box(Vector3(0.05, 0.20, 0.07), Vector3(0, 0.06, 0.015), DARK_WOOD)  # fórmula
			b.box(Vector3(0.05, 0.16, 0.05), Vector3(0, 0.34, -0.010), WOOD)  # pump
			b.box(Vector3(0.04, 0.28, 0.07), Vector3(0, -0.20, -0.012), DARK_WOOD, Vector3(-10, 0, 0))  # coronha
			b.box(Vector3(0.008, 0.012, 0.014), Vector3(0, 0.72, 0.048), BRASS)
		"hunting_rifle":
			b.cyl(0.011, 0.011, 0.62, Vector3(0, 0.42, 0.028), DARK_STEEL, Vector3.ZERO, 8)
			b.box(Vector3(0.045, 0.40, 0.065), Vector3(0, 0.12, 0.012), WOOD)
			b.box(Vector3(0.040, 0.30, 0.080), Vector3(0, -0.22, -0.010), WOOD, Vector3(-9, 0, 0))
			b.cyl(0.018, 0.018, 0.20, Vector3(0, 0.10, 0.082), GUN_BLACK, Vector3.ZERO, 8)  # luneta
			b.cyl(0.026, 0.020, 0.04, Vector3(0, 0.21, 0.082), GUN_BLACK, Vector3.ZERO, 8)
			b.box(Vector3(0.01, 0.025, 0.03), Vector3(0, 0.10, 0.052), DARK_STEEL)
		"rifle_22":
			b.cyl(0.009, 0.009, 0.58, Vector3(0, 0.38, 0.025), DARK_STEEL, Vector3.ZERO, 7)
			b.box(Vector3(0.040, 0.34, 0.055), Vector3(0, 0.08, 0.008), Color(0.58, 0.40, 0.22))
			b.box(Vector3(0.036, 0.26, 0.070), Vector3(0, -0.20, -0.008), Color(0.58, 0.40, 0.22), Vector3(-8, 0, 0))
			b.box(Vector3(0.008, 0.012, 0.016), Vector3(0, 0.66, 0.042), STEEL)
		_:
			var data := ItemDB.get_item(id)
			var length := float(data.get("len", 0.6))
			b.box(Vector3(0.05, length, 0.05), Vector3(0, length * 0.5, 0), ItemDB.color_of(id))


# --- Itens comuns (em pé / deitados no chão, base perto de y=0; o Builder ajusta o apoio) ---

static func _item(b: Builder, id: String) -> bool:
	match id:
		# Enlatados
		"canned_beans": _can(b, Color(0.55, 0.28, 0.12), Color(0.85, 0.75, 0.40))
		"canned_corn": _can(b, Color(0.90, 0.75, 0.15), Color(0.35, 0.55, 0.20))
		"canned_soup": _can(b, Color(0.75, 0.18, 0.15), WHITE)
		"canned_tuna": _can(b, Color(0.25, 0.45, 0.75), WHITE, 0.034, 0.05)
		"canned_meat": _can(b, Color(0.62, 0.22, 0.20), Color(0.85, 0.80, 0.70), 0.040, 0.075)
		"canned_peaches": _can(b, Color(0.95, 0.62, 0.20), Color(0.80, 0.30, 0.15))
		"can_empty": _can(b, Color(0.65, 0.66, 0.70), Color(0.65, 0.66, 0.70))
		# Comida embalada
		"cereal_bar": _pack(b, Vector3(0.12, 0.02, 0.04), Color(0.80, 0.55, 0.20), Color(0.40, 0.25, 0.10))
		"crackers": _pack(b, Vector3(0.10, 0.04, 0.16), Color(0.85, 0.30, 0.15), Color(0.95, 0.85, 0.45))
		"cereal": _pack(b, Vector3(0.20, 0.30, 0.07), Color(0.20, 0.50, 0.80), Color(0.95, 0.80, 0.20), true)
		"pasta": _pack(b, Vector3(0.09, 0.22, 0.04), Color(0.90, 0.80, 0.30), Color(0.75, 0.15, 0.15), true)
		"chocolate": _pack(b, Vector3(0.14, 0.015, 0.07), Color(0.35, 0.18, 0.10), Color(0.80, 0.20, 0.25))
		"jerky": _pack(b, Vector3(0.12, 0.03, 0.18), Color(0.45, 0.22, 0.12), Color(0.85, 0.65, 0.30))
		"bread":
			b.box(Vector3(0.24, 0.10, 0.12), Vector3(0, 0.05, 0), Color(0.75, 0.55, 0.30))
			b.sphere(0.07, Vector3(0, 0.10, 0), Color(0.78, 0.58, 0.32), Vector3(1.7, 0.6, 0.85))
			b.box(Vector3(0.05, 0.11, 0.125), Vector3(0.10, 0.055, 0), Color(0.85, 0.30, 0.20))  # fecho do saco
		"peanut_butter":
			b.cyl(0.045, 0.045, 0.10, Vector3(0, 0.05, 0), Color(0.80, 0.55, 0.25))
			b.cyl(0.048, 0.048, 0.03, Vector3(0, 0.115, 0), Color(0.75, 0.15, 0.12))
			b.cyl(0.0465, 0.0465, 0.05, Vector3(0, 0.05, 0), Color(0.90, 0.80, 0.55))
		"donut":
			b.torus(0.018, 0.05, Vector3(0, 0.02, 0), Color(0.80, 0.55, 0.30))
			b.torus(0.019, 0.050, Vector3(0, 0.03, 0), Color(0.92, 0.45, 0.62), Vector3.ZERO)
		"egg", "boiled_egg":
			b.sphere(0.03, Vector3(0, 0.04, 0), Color(0.93, 0.88, 0.76) if id == "egg" else Color(0.96, 0.95, 0.90), Vector3(0.85, 1.2, 0.85))
		"apple":
			b.sphere(0.045, Vector3(0, 0.045, 0), Color(0.75, 0.12, 0.10), Vector3(1, 0.92, 1))
			b.cyl(0.004, 0.004, 0.03, Vector3(0, 0.095, 0), Color(0.30, 0.20, 0.10), Vector3.ZERO, 4)
			b.box(Vector3(0.03, 0.006, 0.016), Vector3(0.018, 0.09, 0), Color(0.25, 0.55, 0.20), Vector3(0, 0, 20))
		"carrot":
			b.cyl(0.026, 0.004, 0.18, Vector3(0, 0.03, 0), Color(0.92, 0.50, 0.12), Vector3(0, 0, 90))
			b.box(Vector3(0.05, 0.012, 0.02), Vector3(0.11, 0.03, 0), Color(0.22, 0.55, 0.20))
		"potato", "cooked_potato":
			b.sphere(0.05, Vector3(0, 0.04, 0), Color(0.62, 0.48, 0.30) if id == "potato" else Color(0.85, 0.72, 0.42), Vector3(1.3, 0.8, 1.0))
		"tomato":
			b.sphere(0.045, Vector3(0, 0.04, 0), Color(0.82, 0.14, 0.10), Vector3(1.0, 0.85, 1.0))
			b.box(Vector3(0.04, 0.008, 0.012), Vector3(0, 0.082, 0), Color(0.25, 0.55, 0.18))
		"corn_cob", "cooked_corn":
			b.cyl(0.024, 0.02, 0.18, Vector3(0, 0.03, 0), Color(0.95, 0.78, 0.18), Vector3(0, 0, 90), 8)
			if id == "corn_cob":
				b.cyl(0.03, 0.01, 0.10, Vector3(-0.08, 0.035, 0), Color(0.45, 0.60, 0.25), Vector3(0, 0, 90), 6)
		"cooked_pasta":
			b.cyl(0.07, 0.06, 0.04, Vector3(0, 0.02, 0), WHITE, Vector3.ZERO, 12)
			b.sphere(0.05, Vector3(0, 0.05, 0), Color(0.92, 0.82, 0.45), Vector3(1.2, 0.5, 1.2))
		# Bebidas
		"water_bottle": _bottle(b, Color(0.70, 0.85, 0.95), Color(0.2, 0.45, 0.85), 0.032, 0.20)
		"dirty_water": _bottle(b, Color(0.50, 0.42, 0.25), Color(0.25, 0.25, 0.28), 0.032, 0.20)
		"bottle_empty": _bottle(b, Color(0.82, 0.90, 0.92), Color(0.2, 0.45, 0.85), 0.032, 0.20)
		"soda":
			_can(b, Color(0.78, 0.12, 0.12), Color(0.95, 0.95, 0.95), 0.032, 0.12)
		"juice": _pack(b, Vector3(0.06, 0.12, 0.04), Color(0.95, 0.60, 0.15), Color(0.30, 0.65, 0.25), true)
		"milk": _pack(b, Vector3(0.07, 0.17, 0.07), WHITE, Color(0.25, 0.45, 0.80), true)
		"sweet_tea": _bottle(b, Color(0.55, 0.30, 0.10), Color(0.90, 0.75, 0.20), 0.036, 0.22)
		"bourbon": _bottle(b, Color(0.50, 0.28, 0.08), Color(0.20, 0.12, 0.06), 0.036, 0.24, Color(0.95, 0.88, 0.70))
		# Medicina
		"bandage":
			b.cyl(0.04, 0.04, 0.05, Vector3(0, 0.025, 0), WHITE, Vector3.ZERO, 12)
			b.cyl(0.042, 0.042, 0.012, Vector3(0, 0.025, 0), Color(0.82, 0.78, 0.68), Vector3.ZERO, 12)
		"adhesive":
			b.box(Vector3(0.08, 0.008, 0.035), Vector3(0, 0.004, 0), Color(0.90, 0.75, 0.60))
			b.box(Vector3(0.03, 0.010, 0.03), Vector3(0, 0.006, 0), WHITE)
		"vitamins": _pill_bottle(b, Color(0.95, 0.60, 0.15), Color(0.95, 0.95, 0.90))
		"painkillers": _pill_bottle(b, Color(0.85, 0.35, 0.12), WHITE)
		"antibiotics": _pill_bottle(b, Color(0.22, 0.55, 0.65), WHITE)
		"antiseptic":
			b.cyl(0.032, 0.032, 0.12, Vector3(0, 0.06, 0), Color(0.55, 0.30, 0.12), Vector3.ZERO, 10)
			b.cyl(0.015, 0.02, 0.03, Vector3(0, 0.135, 0), Color(0.55, 0.30, 0.12), Vector3.ZERO, 8)
			b.cyl(0.018, 0.018, 0.025, Vector3(0, 0.16, 0), WHITE, Vector3.ZERO, 8)
			b.cyl(0.0335, 0.0335, 0.05, Vector3(0, 0.06, 0), WHITE, Vector3.ZERO, 10)
		"first_aid_kit":
			b.box(Vector3(0.22, 0.14, 0.09), Vector3(0, 0.07, 0), Color(0.88, 0.88, 0.86))
			b.box(Vector3(0.07, 0.07, 0.095), Vector3(0, 0.07, 0), RED)
			b.box(Vector3(0.15, 0.025, 0.095), Vector3(0, 0.07, 0), RED)
			b.box(Vector3(0.10, 0.02, 0.03), Vector3(0, 0.15, 0), Color(0.55, 0.55, 0.58))  # alça
		"splint":
			b.box(Vector3(0.40, 0.014, 0.05), Vector3(0, 0.007, 0), Color(0.60, 0.45, 0.28))
			b.box(Vector3(0.40, 0.014, 0.05), Vector3(0, 0.021, 0.03), Color(0.65, 0.50, 0.32))
			b.box(Vector3(0.05, 0.05, 0.09), Vector3(0.05, 0.02, 0.012), Color(0.85, 0.82, 0.74))
		"suture_kit":
			b.box(Vector3(0.14, 0.04, 0.09), Vector3(0, 0.02, 0), Color(0.25, 0.40, 0.60))
			b.box(Vector3(0.04, 0.045, 0.09), Vector3(0, 0.02, 0), Color(0.80, 0.80, 0.82))
			b.cyl(0.004, 0.004, 0.10, Vector3(0, 0.05, 0), STEEL, Vector3(90, 0, 0), 4)
		# Ferramentas e utilidades
		"flashlight":
			b.cyl(0.020, 0.020, 0.14, Vector3(0, 0.03, 0), Color(0.15, 0.15, 0.18), Vector3(0, 0, 90), 10)
			b.cyl(0.034, 0.022, 0.05, Vector3(0.10, 0.03, 0), Color(0.78, 0.60, 0.15), Vector3(0, 0, 90), 10)
			b.cyl(0.028, 0.028, 0.006, Vector3(0.127, 0.03, 0), Color(1.0, 0.95, 0.70), Vector3(0, 0, 90), 10)
			b.box(Vector3(0.02, 0.012, 0.016), Vector3(-0.01, 0.055, 0), RED)
		"battery":
			b.cyl(0.016, 0.016, 0.05, Vector3(0, 0.016, 0), Color(0.15, 0.15, 0.17), Vector3(0, 0, 90), 8)
			b.cyl(0.0165, 0.0165, 0.018, Vector3(0.015, 0.016, 0), BRASS, Vector3(0, 0, 90), 8)
			b.cyl(0.006, 0.006, 0.01, Vector3(-0.03, 0.016, 0), STEEL, Vector3(0, 0, 90), 6)
		"lighter":
			b.box(Vector3(0.03, 0.07, 0.012), Vector3(0, 0.035, 0), Color(0.80, 0.15, 0.15))
			b.box(Vector3(0.032, 0.015, 0.014), Vector3(0, 0.075, 0), STEEL)
		"matches":
			b.box(Vector3(0.05, 0.02, 0.035), Vector3(0, 0.01, 0), Color(0.75, 0.55, 0.15))
			b.box(Vector3(0.052, 0.008, 0.025), Vector3(0, 0.02, 0), Color(0.15, 0.15, 0.18))
		"rope":
			for i in 3:
				b.torus(0.012, 0.075 - float(i) * 0.008, Vector3(0, 0.014 + float(i) * 0.022, 0), Color(0.72, 0.60, 0.38))
		"duct_tape":
			b.torus(0.022, 0.05, Vector3(0, 0.025, 0), Color(0.55, 0.57, 0.60))
			b.torus(0.012, 0.035, Vector3(0, 0.025, 0), Color(0.30, 0.30, 0.32))
		"wire":
			b.torus(0.008, 0.06, Vector3(0, 0.012, 0), Color(0.55, 0.55, 0.60))
			b.torus(0.008, 0.05, Vector3(0, 0.028, 0), Color(0.60, 0.60, 0.65))
		"nails":
			b.box(Vector3(0.10, 0.05, 0.07), Vector3(0, 0.025, 0), Color(0.75, 0.65, 0.35))
			b.box(Vector3(0.102, 0.012, 0.072), Vector3(0, 0.03, 0), RED)
		"plank":
			b.box(Vector3(0.9, 0.025, 0.12), Vector3(0, 0.0125, 0), Color(0.62, 0.46, 0.28))
			b.box(Vector3(0.88, 0.005, 0.01), Vector3(0, 0.026, 0.02), Color(0.50, 0.36, 0.20))
		"saw":
			b.box(Vector3(0.45, 0.004, 0.07), Vector3(0, 0.002, 0), STEEL)
			b.box(Vector3(0.12, 0.03, 0.05), Vector3(-0.29, 0.015, 0), Color(0.80, 0.30, 0.10))
		"screwdriver":
			b.cyl(0.016, 0.014, 0.10, Vector3(-0.04, 0.016, 0), Color(0.88, 0.45, 0.10), Vector3(0, 0, 90), 8)
			b.cyl(0.004, 0.004, 0.12, Vector3(0.09, 0.016, 0), STEEL, Vector3(0, 0, 90), 5)
		"map":
			b.box(Vector3(0.22, 0.012, 0.16), Vector3(0, 0.006, 0), Color(0.85, 0.80, 0.62))
			b.box(Vector3(0.11, 0.003, 0.16), Vector3(0.055, 0.0135, 0), Color(0.80, 0.74, 0.55))
			b.box(Vector3(0.10, 0.003, 0.02), Vector3(-0.04, 0.0135, 0.03), Color(0.35, 0.55, 0.35))
		"radio":
			b.box(Vector3(0.18, 0.11, 0.06), Vector3(0, 0.055, 0), Color(0.25, 0.35, 0.28))
			b.cyl(0.032, 0.032, 0.005, Vector3(-0.04, 0.055, 0.032), Color(0.12, 0.12, 0.12), Vector3(90, 0, 0), 10)
			b.cyl(0.012, 0.012, 0.02, Vector3(0.05, 0.075, 0.03), Color(0.85, 0.80, 0.60), Vector3(90, 0, 0), 8)
			b.cyl(0.004, 0.004, 0.20, Vector3(0.07, 0.19, -0.02), STEEL, Vector3.ZERO, 4)
		"pot":
			b.cyl(0.09, 0.08, 0.10, Vector3(0, 0.05, 0), Color(0.45, 0.46, 0.50), Vector3.ZERO, 12)
			b.cyl(0.08, 0.08, 0.006, Vector3(0, 0.098, 0), Color(0.10, 0.10, 0.11), Vector3.ZERO, 12)
			b.box(Vector3(0.12, 0.015, 0.03), Vector3(0.15, 0.08, 0), Color(0.12, 0.12, 0.13))
		"gas_can":
			b.box(Vector3(0.20, 0.26, 0.10), Vector3(0, 0.13, 0), Color(0.75, 0.15, 0.10))
			b.cyl(0.02, 0.02, 0.07, Vector3(0.06, 0.295, 0), Color(0.15, 0.15, 0.16), Vector3(0, 0, -30), 8)
			b.box(Vector3(0.08, 0.02, 0.025), Vector3(-0.03, 0.27, 0), Color(0.55, 0.10, 0.08))  # alça
			b.box(Vector3(0.10, 0.08, 0.102), Vector3(0, 0.13, 0), Color(0.95, 0.85, 0.20))  # faixa
		"compass":
			b.cyl(0.04, 0.04, 0.016, Vector3(0, 0.008, 0), BRASS, Vector3.ZERO, 14)
			b.cyl(0.033, 0.033, 0.004, Vector3(0, 0.017, 0), Color(0.90, 0.90, 0.85), Vector3.ZERO, 14)
			b.box(Vector3(0.004, 0.003, 0.05), Vector3(0, 0.02, 0), RED, Vector3(0, 35, 0))
		"fishing_rod":
			b.cyl(0.006, 0.010, 0.95, Vector3(0, 0.02, 0), Color(0.15, 0.15, 0.18), Vector3(0, 0, 90), 6)
			b.cyl(0.02, 0.02, 0.03, Vector3(-0.25, 0.05, 0), Color(0.55, 0.55, 0.60), Vector3(90, 0, 0), 8)
			b.cyl(0.016, 0.016, 0.1, Vector3(-0.38, 0.02, 0), Color(0.60, 0.15, 0.12), Vector3(0, 0, 90), 6)
		"sleeping_bag":
			b.cyl(0.08, 0.08, 0.30, Vector3(0, 0.08, 0), Color(0.18, 0.35, 0.22), Vector3(90, 0, 0), 12)
			b.cyl(0.082, 0.082, 0.03, Vector3(0, 0.08, 0.08), Color(0.12, 0.12, 0.14), Vector3(90, 0, 0), 12)
			b.cyl(0.082, 0.082, 0.03, Vector3(0, 0.08, -0.08), Color(0.12, 0.12, 0.14), Vector3(90, 0, 0), 12)
		"circuit":
			b.box(Vector3(0.10, 0.006, 0.07), Vector3(0, 0.003, 0), Color(0.10, 0.45, 0.22))
			b.box(Vector3(0.03, 0.01, 0.03), Vector3(-0.01, 0.01, 0.0), Color(0.08, 0.08, 0.10))
			b.box(Vector3(0.012, 0.008, 0.02), Vector3(0.03, 0.009, -0.015), BRASS)
			b.box(Vector3(0.02, 0.008, 0.008), Vector3(0.02, 0.009, 0.02), Color(0.7, 0.7, 0.75))
		"scrap":
			b.box(Vector3(0.10, 0.012, 0.07), Vector3(0, 0.006, 0), Color(0.45, 0.46, 0.50), Vector3(0, 20, 0))
			b.box(Vector3(0.07, 0.012, 0.09), Vector3(0.02, 0.016, 0.01), Color(0.55, 0.40, 0.30), Vector3(0, -30, 4))
			b.box(Vector3(0.05, 0.01, 0.05), Vector3(-0.03, 0.025, 0.02), Color(0.60, 0.60, 0.64), Vector3(0, 50, -6))
		# Roupas e tecidos
		"rag": _cloth(b, Vector3(0.12, 0.03, 0.10), Color(0.72, 0.68, 0.58))
		"bedsheet": _cloth(b, Vector3(0.22, 0.05, 0.18), Color(0.85, 0.84, 0.80))
		"blanket": _cloth(b, Vector3(0.26, 0.07, 0.20), Color(0.55, 0.25, 0.22))
		"tshirt": _cloth(b, Vector3(0.20, 0.04, 0.18), Color(0.45, 0.55, 0.65))
		"curtain": _cloth(b, Vector3(0.20, 0.05, 0.16), Color(0.62, 0.50, 0.30))
		"jeans": _cloth(b, Vector3(0.22, 0.06, 0.15), Color(0.25, 0.35, 0.55))
		"hoodie":
			_cloth(b, Vector3(0.22, 0.07, 0.18), Color(0.30, 0.32, 0.38))
			b.cyl(0.04, 0.05, 0.03, Vector3(0, 0.085, -0.06), Color(0.26, 0.28, 0.33), Vector3.ZERO, 10)
		"jacket":
			_cloth(b, Vector3(0.24, 0.08, 0.20), Color(0.24, 0.34, 0.27))
			b.box(Vector3(0.014, 0.006, 0.19), Vector3(0, 0.083, 0), Color(0.75, 0.75, 0.78))
		"coat":
			_cloth(b, Vector3(0.28, 0.12, 0.22), Color(0.32, 0.23, 0.18))
			b.box(Vector3(0.10, 0.02, 0.05), Vector3(0, 0.125, -0.07), Color(0.20, 0.15, 0.12))
		"raincoat":
			_cloth(b, Vector3(0.24, 0.06, 0.20), Color(0.88, 0.76, 0.16))
		"beanie":
			b.cyl(0.05, 0.07, 0.07, Vector3(0, 0.05, 0), Color(0.55, 0.20, 0.18), Vector3.ZERO, 12)
			b.cyl(0.072, 0.072, 0.03, Vector3(0, 0.015, 0), Color(0.45, 0.16, 0.14), Vector3.ZERO, 12)
		"gloves":
			b.box(Vector3(0.07, 0.02, 0.10), Vector3(-0.045, 0.01, 0), Color(0.28, 0.22, 0.16), Vector3(0, 8, 0))
			b.box(Vector3(0.07, 0.02, 0.10), Vector3(0.045, 0.012, 0.01), Color(0.30, 0.24, 0.17), Vector3(0, -10, 0))
		"boots":
			for sx in [-0.05, 0.05]:
				b.box(Vector3(0.07, 0.05, 0.16), Vector3(sx, 0.025, 0.0), Color(0.30, 0.20, 0.12))
				b.box(Vector3(0.07, 0.10, 0.07), Vector3(sx, 0.08, -0.045), Color(0.34, 0.23, 0.14))
				b.box(Vector3(0.072, 0.012, 0.165), Vector3(sx, 0.006, 0.0), Color(0.10, 0.10, 0.10))
		_:
			# Munição: caixinha com projéteis
			if id.begins_with("ammo_"):
				_ammo(b, id)
				return true
			return false
	return true


static func _can(b: Builder, body: Color, label: Color, r: float = 0.038, h: float = 0.11) -> void:
	b.cyl(r, r, h, Vector3(0, h * 0.5, 0), body, Vector3.ZERO, 12)
	b.cyl(r * 1.04, r * 1.04, h * 0.04, Vector3(0, h * 0.02, 0), Color(0.70, 0.71, 0.75), Vector3.ZERO, 12)
	b.cyl(r * 1.04, r * 1.04, h * 0.04, Vector3(0, h * 0.98, 0), Color(0.70, 0.71, 0.75), Vector3.ZERO, 12)
	b.cyl(r * 1.01, r * 1.01, h * 0.48, Vector3(0, h * 0.5, 0), label, Vector3.ZERO, 12)
	b.cyl(r * 0.5, r * 0.5, 0.004, Vector3(0, h + 0.002, 0), Color(0.80, 0.81, 0.85), Vector3.ZERO, 8)


static func _bottle(b: Builder, body: Color, cap: Color, r: float, h: float, label: Color = Color(0, 0, 0, 0)) -> void:
	b.cyl(r, r, h * 0.62, Vector3(0, h * 0.31, 0), body, Vector3.ZERO, 12)
	b.cyl(r * 0.40, r, h * 0.16, Vector3(0, h * 0.70, 0), body, Vector3.ZERO, 12)
	b.cyl(r * 0.40, r * 0.40, h * 0.14, Vector3(0, h * 0.85, 0), body, Vector3.ZERO, 8)
	b.cyl(r * 0.46, r * 0.46, h * 0.08, Vector3(0, h * 0.96, 0), cap, Vector3.ZERO, 8)
	var l := label if label.a > 0.0 else Color(cap.r, cap.g, cap.b)
	b.cyl(r * 1.02, r * 1.02, h * 0.22, Vector3(0, h * 0.30, 0), l, Vector3.ZERO, 12)


static func _pill_bottle(b: Builder, body: Color, label: Color) -> void:
	b.cyl(0.027, 0.027, 0.08, Vector3(0, 0.04, 0), body, Vector3.ZERO, 10)
	b.cyl(0.030, 0.030, 0.022, Vector3(0, 0.091, 0), label, Vector3.ZERO, 10)
	b.cyl(0.0275, 0.0275, 0.035, Vector3(0, 0.04, 0), label, Vector3.ZERO, 10)


static func _pack(b: Builder, size: Vector3, body: Color, accent: Color, upright: bool = false) -> void:
	b.box(size, Vector3(0, size.y * 0.5, 0), body)
	if upright:
		b.box(Vector3(size.x * 0.8, size.y * 0.38, size.z + 0.004), Vector3(0, size.y * 0.5, 0), accent)
		b.box(Vector3(size.x * 0.4, size.y * 0.1, size.z + 0.008), Vector3(0, size.y * 0.85, 0), body.darkened(0.2))
	else:
		b.box(Vector3(size.x * 0.7, size.y + 0.004, size.z * 0.5), Vector3(0, size.y * 0.5, 0), accent)


static func _cloth(b: Builder, size: Vector3, color: Color) -> void:
	b.box(size, Vector3(0, size.y * 0.5, 0), color)
	b.box(Vector3(size.x * 0.96, size.y * 0.12, size.z * 0.96), Vector3(0, size.y * 0.35, 0), color.darkened(0.18))
	b.box(Vector3(size.x * 0.96, size.y * 0.12, size.z * 0.96), Vector3(0, size.y * 0.68, 0), color.lightened(0.08))


static func _ammo(b: Builder, id: String) -> void:
	var tint := Color(0.35, 0.40, 0.25)
	if id == "ammo_12ga":
		tint = Color(0.65, 0.18, 0.15)
	elif id == "ammo_3006":
		tint = Color(0.25, 0.35, 0.22)
	elif id == "ammo_22":
		tint = Color(0.75, 0.70, 0.55)
	b.box(Vector3(0.10, 0.05, 0.06), Vector3(0, 0.025, 0), tint)
	b.box(Vector3(0.102, 0.012, 0.062), Vector3(0, 0.03, 0), Color(0.90, 0.80, 0.30))
	var big := id == "ammo_12ga"
	for i in 3:
		var x := -0.025 + float(i) * 0.025
		if big:
			b.cyl(0.011, 0.011, 0.06, Vector3(x, 0.055, 0.0), Color(0.75, 0.15, 0.12), Vector3.ZERO, 6)
			b.cyl(0.0115, 0.0115, 0.014, Vector3(x, 0.03, 0.0), BRASS, Vector3.ZERO, 6)
		else:
			b.cyl(0.006, 0.006, 0.03, Vector3(x, 0.065, 0.0), BRASS, Vector3.ZERO, 6)
			b.cyl(0.002, 0.006, 0.014, Vector3(x, 0.087, 0.0), Color(0.60, 0.42, 0.20), Vector3.ZERO, 6)


# --- Armas com silhueta de verdade (referência: armas históricas dos EUA) ---
# Eixos: cano para +Y, "para cima" é +Z, a empunhadura fica perto da origem.

static func _shaped(b: Builder, id: String) -> bool:
	match id:
		"pistol":  # estilo M1911
			b.profile([Vector2(-0.050, 0.045), Vector2(-0.078, -0.095), Vector2(-0.022, -0.095), Vector2(0.002, 0.005), Vector2(0.050, 0.005), Vector2(0.078, 0.014), Vector2(0.072, 0.032), Vector2(0.17, 0.032), Vector2(0.17, 0.046)], 0.026, DARK_STEEL, 0.0, 1)
			b.profile([Vector2(-0.048, 0.044), Vector2(-0.046, 0.082), Vector2(-0.030, 0.084), Vector2(-0.018, 0.074), Vector2(0.155, 0.074), Vector2(0.165, 0.082), Vector2(0.205, 0.080), Vector2(0.205, 0.044)], 0.030, Color(0.30, 0.31, 0.34))
			b.profile([Vector2(-0.040, 0.030), Vector2(-0.070, -0.085), Vector2(-0.030, -0.085), Vector2(-0.006, 0.010)], 0.034, Color(0.42, 0.22, 0.10), 0.0, 1)
			b.box(Vector3(0.008, 0.02, 0.02), Vector3(0, -0.058, 0.07), DARK_STEEL)  # cão
			b.box(Vector3(0.006, 0.014, 0.022), Vector3(0, 0.032, 0.02), STEEL, Vector3(-20, 0, 0))  # gatilho
			b.cyl(0.010, 0.010, 0.04, Vector3(0, 0.205, 0.058), STEEL, Vector3.ZERO, 8)  # bucha do cano
			for i in 6:
				b.box(Vector3(0.032, 0.003, 0.012), Vector3(0, -0.035 + float(i) * 0.008, 0.078), GUN_BLACK)  # serrilha
			return true
		"revolver":  # estilo Colt M1917
			b.profile([Vector2(-0.040, 0.092), Vector2(-0.060, 0.050), Vector2(-0.012, 0.012), Vector2(0.040, 0.004), Vector2(0.040, 0.022), Vector2(0.090, 0.022), Vector2(0.090, 0.060), Vector2(0.130, 0.060), Vector2(0.130, 0.092)], 0.030, Color(0.28, 0.29, 0.33))
			b.profile([Vector2(-0.045, 0.040), Vector2(-0.092, -0.080), Vector2(-0.030, -0.088), Vector2(0.000, 0.006)], 0.034, Color(0.40, 0.20, 0.10), 0.0, 1)
			b.cyl(0.036, 0.036, 0.062, Vector3(0, 0.060, 0.052), Color(0.45, 0.46, 0.50), Vector3.ZERO, 12)
			for i in 6:
				var a := float(i) / 6.0 * TAU
				b.cyl(0.0065, 0.0065, 0.064, Vector3(sin(a) * 0.024, 0.060, 0.052 + cos(a) * 0.024), Color(0.15, 0.15, 0.17), Vector3.ZERO, 6)
			b.cyl(0.012, 0.012, 0.19, Vector3(0, 0.222, 0.074), Color(0.28, 0.29, 0.33), Vector3.ZERO, 8)  # cano
			b.cyl(0.006, 0.006, 0.12, Vector3(0, 0.19, 0.046), STEEL, Vector3.ZERO, 6)  # vareta extratora
			b.box(Vector3(0.008, 0.016, 0.014), Vector3(0, 0.31, 0.092), STEEL)  # massa de mira
			b.box(Vector3(0.009, 0.022, 0.024), Vector3(0, -0.050, 0.100), DARK_STEEL, Vector3(25, 0, 0))  # cão
			return true
		"shotgun":  # estilo Winchester 1897 (pump)
			b.profile([Vector2(-0.50, 0.040), Vector2(-0.488, -0.100), Vector2(-0.30, -0.052), Vector2(-0.14, -0.048), Vector2(-0.098, -0.092), Vector2(-0.056, -0.086), Vector2(-0.034, -0.030), Vector2(0.06, -0.030), Vector2(0.06, 0.0), Vector2(0.15, 0.0), Vector2(0.15, 0.078), Vector2(-0.06, 0.078), Vector2(-0.20, 0.072), Vector2(-0.40, 0.064)], 0.040, Color(0.46, 0.28, 0.14), 0.0, 1)
			b.profile([Vector2(-0.03, 0.0), Vector2(0.15, 0.0), Vector2(0.15, 0.080), Vector2(-0.03, 0.080)], 0.044, DARK_STEEL)  # carcaça
			b.cyl(0.0145, 0.0145, 0.64, Vector3(0, 0.46, 0.060), Color(0.20, 0.21, 0.24), Vector3.ZERO, 12)
			b.cyl(0.011, 0.011, 0.46, Vector3(0, 0.38, 0.030), Color(0.28, 0.29, 0.32), Vector3.ZERO, 10)
			b.cyl(0.030, 0.030, 0.20, Vector3(0, 0.36, 0.040), Color(0.50, 0.30, 0.15), Vector3.ZERO, 12)  # pump
			b.box(Vector3(0.007, 0.014, 0.016), Vector3(0, 0.77, 0.080), BRASS)
			b.box(Vector3(0.010, 0.020, 0.024), Vector3(0, -0.04, 0.095), DARK_STEEL, Vector3(20, 0, 0))  # cão
			b.box(Vector3(0.008, 0.075, 0.008), Vector3(0, 0.010, -0.040), DARK_STEEL)  # guarda do gatilho
			b.box(Vector3(0.008, 0.008, 0.030), Vector3(0, 0.048, -0.020), DARK_STEEL)
			b.box(Vector3(0.008, 0.008, 0.030), Vector3(0, -0.020, -0.020), DARK_STEEL)
			return true
		"hunting_rifle":  # estilo M1903A4 com luneta
			b.profile([Vector2(-0.42, 0.040), Vector2(-0.410, -0.085), Vector2(-0.26, -0.055), Vector2(-0.11, -0.050), Vector2(-0.075, -0.095), Vector2(-0.030, -0.090), Vector2(-0.010, -0.040), Vector2(0.06, -0.034), Vector2(0.50, -0.030), Vector2(0.50, 0.024), Vector2(0.12, 0.030), Vector2(-0.02, 0.038), Vector2(-0.10, 0.052), Vector2(-0.26, 0.070)], 0.040, Color(0.42, 0.26, 0.13), 0.0, 1)
			b.profile([Vector2(-0.08, 0.020), Vector2(0.12, 0.020), Vector2(0.12, 0.068), Vector2(-0.08, 0.068)], 0.034, DARK_STEEL)
			b.cyl(0.0115, 0.0115, 0.70, Vector3(0, 0.40, 0.050), Color(0.22, 0.23, 0.26), Vector3.ZERO, 10)
			b.cyl(0.018, 0.018, 0.22, Vector3(0, 0.05, 0.108), GUN_BLACK, Vector3.ZERO, 12)  # luneta
			b.cyl(0.026, 0.018, 0.05, Vector3(0, 0.185, 0.108), GUN_BLACK, Vector3.ZERO, 12)
			b.cyl(0.020, 0.026, 0.05, Vector3(0, -0.085, 0.108), GUN_BLACK, Vector3.ZERO, 12)
			b.box(Vector3(0.012, 0.025, 0.030), Vector3(0, 0.0, 0.085), DARK_STEEL)  # suportes
			b.box(Vector3(0.012, 0.025, 0.030), Vector3(0, 0.10, 0.085), DARK_STEEL)
			b.cyl(0.005, 0.005, 0.07, Vector3(0.035, -0.04, 0.060), STEEL, Vector3(0, 0, 90), 6)  # ferrolho
			b.sphere(0.012, Vector3(0.072, -0.04, 0.060), STEEL)
			b.box(Vector3(0.008, 0.07, 0.008), Vector3(0, 0.015, -0.045), DARK_STEEL)
			return true
		"rifle_22":  # estilo M1 Carbine
			b.profile([Vector2(-0.38, 0.035), Vector2(-0.372, -0.078), Vector2(-0.22, -0.050), Vector2(-0.10, -0.046), Vector2(-0.066, -0.088), Vector2(-0.028, -0.084), Vector2(-0.010, -0.036), Vector2(0.05, -0.030), Vector2(0.42, -0.024), Vector2(0.42, 0.030), Vector2(0.10, 0.036), Vector2(-0.02, 0.040), Vector2(-0.10, 0.056), Vector2(-0.22, 0.064)], 0.036, Color(0.60, 0.40, 0.22), 0.0, 1)
			b.profile([Vector2(-0.07, 0.030), Vector2(0.10, 0.030), Vector2(0.10, 0.070), Vector2(-0.07, 0.070)], 0.030, DARK_STEEL)
			b.profile([Vector2(0.10, 0.024), Vector2(0.40, 0.024), Vector2(0.40, 0.056), Vector2(0.10, 0.060)], 0.034, Color(0.66, 0.46, 0.26))  # guarda-mão
			b.cyl(0.0095, 0.0095, 0.62, Vector3(0, 0.40, 0.056), Color(0.22, 0.23, 0.26), Vector3.ZERO, 8)
			b.box(Vector3(0.020, 0.075, 0.12), Vector3(0, 0.030, -0.110), GUN_BLACK, Vector3(-4, 0, 0))  # carregador
			b.box(Vector3(0.008, 0.016, 0.018), Vector3(0, 0.66, 0.072), STEEL)  # massa de mira
			b.box(Vector3(0.012, 0.016, 0.016), Vector3(0, 0.0, 0.080), STEEL)  # alça de mira
			b.box(Vector3(0.008, 0.07, 0.008), Vector3(0, 0.012, -0.040), DARK_STEEL)
			return true
		"axe":
			b.cyl(0.018, 0.015, 0.78, Vector3(0, 0.39, 0), Color(0.50, 0.34, 0.18), Vector3.ZERO, 8)
			b.profile([Vector2(0.60, -0.012), Vector2(0.60, 0.040), Vector2(0.72, 0.075), Vector2(0.78, 0.115), Vector2(0.78, -0.115), Vector2(0.72, -0.075), Vector2(0.60, -0.040)].map(func(p): return Vector2(p.x, p.y)), 0.024, Color(0.60, 0.62, 0.66))
			b.box(Vector3(0.03, 0.06, 0.07), Vector3(0, 0.66, -0.04), DARK_STEEL)
			return true
		"machete":
			b.cyl(0.016, 0.017, 0.16, Vector3(0, 0.08, 0), RUBBER, Vector3.ZERO, 8)
			b.box(Vector3(0.045, 0.014, 0.034), Vector3(0, 0.165, 0), DARK_STEEL)
			b.profile([Vector2(0.17, -0.020), Vector2(0.17, 0.020), Vector2(0.60, 0.040), Vector2(0.70, 0.030), Vector2(0.72, -0.020)], 0.008, Color(0.70, 0.72, 0.76))
			return true
		"kitchen_knife":
			b.box(Vector3(0.024, 0.11, 0.016), Vector3(0, 0.055, 0), Color(0.12, 0.12, 0.13))
			b.profile([Vector2(0.11, -0.012), Vector2(0.11, 0.020), Vector2(0.25, 0.022), Vector2(0.285, -0.008)], 0.005, Color(0.80, 0.82, 0.86))
			return true
		"hunting_knife":
			b.cyl(0.015, 0.016, 0.11, Vector3(0, 0.055, 0), Color(0.30, 0.18, 0.10), Vector3.ZERO, 8)
			b.box(Vector3(0.05, 0.012, 0.024), Vector3(0, 0.116, 0), BRASS)
			b.profile([Vector2(0.12, -0.014), Vector2(0.12, 0.018), Vector2(0.24, 0.020), Vector2(0.29, 0.0), Vector2(0.25, -0.014)], 0.006, Color(0.75, 0.77, 0.81))
			return true
		"shovel":
			b.cyl(0.017, 0.017, 0.82, Vector3(0, 0.45, 0), Color(0.50, 0.34, 0.18), Vector3.ZERO, 8)
			b.box(Vector3(0.10, 0.03, 0.03), Vector3(0, 0.87, 0), DARK_WOOD)
			b.profile([Vector2(-0.30, 0.0), Vector2(-0.22, 0.095), Vector2(0.02, 0.105), Vector2(0.02, -0.105), Vector2(-0.22, -0.095)].map(func(p): return Vector2(p.x, p.y)), 0.010, Color(0.66, 0.68, 0.72))
			return true
	return false
