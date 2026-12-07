extends Control
## Mapa da região (item "Mapa"): estradas, prédios e a sua posição, com o norte para cima.
## Áreas já visitadas ficam mais claras. Arraste para mover, botões para dar zoom.

signal closed

const LABELS := {
	"gas": "Posto", "diner": "Lanchonete", "pharmacy": "Farmácia", "store": "Mercado",
	"police": "Delegacia", "hardware": "Ferragens", "church": "Igreja", "watertower": "Caixa d'água",
	"farmhouse": "Fazenda", "barn": "Celeiro", "silo": "Silo", "start": "Início",
}
const COLORS := {
	"gas": Color(0.85, 0.35, 0.15), "diner": Color(0.85, 0.55, 0.15), "pharmacy": Color(0.20, 0.65, 0.35),
	"store": Color(0.25, 0.50, 0.80), "police": Color(0.20, 0.25, 0.60), "hardware": Color(0.60, 0.40, 0.20),
	"church": Color(0.55, 0.30, 0.60), "watertower": Color(0.35, 0.55, 0.70),
}
const WORLD := 700.0
const ZOOMS := [1.0, 2.0, 4.0]

var player
var chunks
var _zoom_i: int = 0
var _center := Vector2.ZERO  # metros (x, z)
var _data: Dictionary = {}
var _t: float = 0.0
var _drag: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_data = chunks.map_data() if chunks != null else {}
	_buttons()


func _buttons() -> void:
	var specs := [["FECHAR", Vector2(-170.0, 16.0), 0], ["+", Vector2(-170.0, 90.0), 1], ["−", Vector2(-170.0, 150.0), 2], ["EU", Vector2(-170.0, 210.0), 3]]
	for s in specs:
		var b := Button.new()
		b.text = s[0]
		b.add_theme_font_size_override("font_size", 22)
		b.custom_minimum_size = Vector2(150.0, 54.0)
		b.anchor_left = 1.0
		b.anchor_right = 1.0
		b.offset_left = s[1].x
		b.offset_top = s[1].y
		b.offset_right = s[1].x + 150.0
		b.offset_bottom = s[1].y + 54.0
		var kind: int = s[2]
		b.pressed.connect(func(): _on_button(kind))
		add_child(b)


func _on_button(kind: int) -> void:
	AudioManager.play("click", -6.0)
	match kind:
		0:
			closed.emit()
			queue_free()
		1:
			_zoom_i = mini(_zoom_i + 1, ZOOMS.size() - 1)
		2:
			_zoom_i = maxi(_zoom_i - 1, 0)
			if _zoom_i == 0:
				_center = Vector2.ZERO
		3:
			_center = _player_xz()
	queue_redraw()


func _player_xz() -> Vector2:
	if player == null or not is_instance_valid(player):
		return Vector2.ZERO
	return Vector2(player.global_position.x, player.global_position.z)


func _scale() -> float:
	var vp := size
	return minf(vp.x, vp.y) * 0.94 / WORLD * float(ZOOMS[_zoom_i])


func _w2s(p: Vector2) -> Vector2:
	return size * 0.5 + (p - _center) * _scale()


func _process(delta: float) -> void:
	_t += delta
	if _t > 0.25:
		_t = 0.0
		queue_redraw()


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_drag = ev.pressed
	elif ev is InputEventMouseMotion and _drag and _zoom_i > 0:
		_center -= ev.relative / _scale()
		_center = _center.clamp(Vector2(-WORLD * 0.5, -WORLD * 0.5), Vector2(WORLD * 0.5, WORLD * 0.5))
		queue_redraw()
	elif ev is InputEventScreenDrag and _zoom_i > 0:
		_center -= ev.relative / _scale()
		_center = _center.clamp(Vector2(-WORLD * 0.5, -WORLD * 0.5), Vector2(WORLD * 0.5, WORLD * 0.5))
		queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var sc := _scale()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.10, 0.09, 0.07, 0.96))
	# papel
	var tl := _w2s(Vector2(-WORLD * 0.5, -WORLD * 0.5))
	draw_rect(Rect2(tl, Vector2(WORLD, WORLD) * sc), Color(0.72, 0.66, 0.50))
	# áreas já visitadas (mais claras)
	var ex: PackedByteArray = _data.get("explored", PackedByteArray())
	var cell: float = float(_data.get("cell", 25.0))
	var cells: int = int(_data.get("cells", 28))
	if ex.size() == cells * cells:
		for j in cells:
			for i in cells:
				if ex[j * cells + i] != 0:
					var p := _w2s(Vector2(-WORLD * 0.5 + i * cell, -WORLD * 0.5 + j * cell))
					draw_rect(Rect2(p, Vector2(cell, cell) * sc + Vector2(0.6, 0.6)), Color(0.86, 0.81, 0.65))
	# campos
	for lot in _data.get("lots", []):
		if lot["type"] == "field":
			var ex2: Dictionary = lot["extra"]
			var w := float(ex2.get("w", 40.0))
			var d := float(ex2.get("d", 40.0))
			var c: Color = ex2.get("col", Color(0.4, 0.4, 0.2))
			draw_rect(Rect2(_w2s(Vector2(float(lot["x"]) - w * 0.5, float(lot["z"]) - d * 0.5)), Vector2(w, d) * sc), Color(c.r, c.g, c.b, 0.35))
	# estradas
	for r in _data.get("roads", []):
		var col: Color = Color(0.30, 0.28, 0.26) if r["col"].v < 0.2 else Color(0.55, 0.46, 0.32)
		var wpx := maxf(float(r["w"]) * sc, 2.0)
		var a := float(r["a"])
		var b := float(r["b"])
		var c2 := float(r["c"])
		if r["h"]:
			draw_line(_w2s(Vector2(a, c2)), _w2s(Vector2(b, c2)), col, wpx)
		else:
			draw_line(_w2s(Vector2(c2, a)), _w2s(Vector2(c2, b)), col, wpx)
	# prédios
	for lot in _data.get("lots", []):
		var t: String = lot["type"]
		if t == "field" or t == "truck":
			continue
		var p2 := _w2s(Vector2(float(lot["x"]), float(lot["z"])))
		var px := clampf(float(lot["r"]) * 0.9 * sc, 3.5, 22.0)
		if t == "house":
			draw_rect(Rect2(p2 - Vector2(px, px) * 0.5, Vector2(px, px)), Color(0.40, 0.34, 0.28))
		elif t == "start":
			draw_circle(p2, maxf(px * 0.6, 5.0), Color(0.95, 0.85, 0.2))
		else:
			var cc: Color = COLORS.get(t, Color(0.45, 0.40, 0.35))
			draw_rect(Rect2(p2 - Vector2(px, px) * 0.6, Vector2(px, px) * 1.2), cc)
			draw_rect(Rect2(p2 - Vector2(px, px) * 0.6, Vector2(px, px) * 1.2), Color(0.1, 0.1, 0.1), false, 1.0)
		if LABELS.has(t) and (_zoom_i >= 1 or t in ["church", "gas", "start", "watertower", "police", "pharmacy", "farmhouse"]):
			var txt: String = LABELS[t]
			var fs := 13 if _zoom_i == 0 else 16
			draw_string(font, p2 + Vector2(-20.0, -px * 0.8 - 3.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.12, 0.10, 0.08))
	# jogador: seta apontando para onde olha (norte = -Z)
	if player != null and is_instance_valid(player):
		var pp := _w2s(_player_xz())
		var yaw: float = player.rig.yaw
		var dir := Vector2(-sin(yaw), -cos(yaw))
		var perp := Vector2(-dir.y, dir.x)
		var pts := PackedVector2Array([pp + dir * 13.0, pp - dir * 8.0 + perp * 8.0, pp - dir * 3.0, pp - dir * 8.0 - perp * 8.0])
		draw_colored_polygon(pts, Color(0.85, 0.12, 0.12))
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0.1, 0.0, 0.0), 1.5)
	# norte
	draw_string(font, Vector2(30.0, 50.0), "N ↑", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(0.95, 0.9, 0.75))
	draw_string(font, Vector2(30.0, size.y - 24.0), "Arraste para mover (com zoom). Vermelho = você, amarelo = início.", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.8, 0.78, 0.7))
