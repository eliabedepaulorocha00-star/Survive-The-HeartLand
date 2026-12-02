extends Control
## Atmosfera do menu: névoa à deriva, poeira no ar, janela tremulando, relâmpago com trovão
## e zumbis em silhueta andando devagar no horizonte.

var _t: float = 0.0
var _next_flash: float = 6.0
var _flash: ColorRect
var _fogs: Array = []
var _zombies: Array = []
var _window: Polygon2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vp := get_viewport_rect().size
	var base_y := vp.y * 0.74
	# zumbis no horizonte (atrás da névoa)
	for i in 4:
		var z := Node2D.new()
		z.position = Vector2(randf_range(0.0, vp.x), base_y + randf_range(-4.0, 4.0))
		var sc := randf_range(0.5, 0.85)
		z.scale = Vector2(sc, sc)
		var col := Color(0.02, 0.03, 0.03)
		for poly in [
			[Vector2(-7, 0), Vector2(7, 0), Vector2(6, -34), Vector2(-6, -34)],
			[Vector2(-5, -34), Vector2(5, -34), Vector2(5, -46), Vector2(-5, -46)],
			[Vector2(4, -30), Vector2(30, -34), Vector2(30, -29), Vector2(4, -24)],
		]:
			var p := Polygon2D.new()
			p.color = col
			p.polygon = PackedVector2Array(poly)
			z.add_child(p)
		add_child(z)
		_zombies.append({"n": z, "v": randf_range(6.0, 12.0) * (1.0 if randf() < 0.5 else -1.0), "ph": randf() * TAU})
	# camadas de névoa que passam devagar
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	grad.colors = PackedColorArray([Color(0.7, 0.75, 0.8, 0.0), Color(0.7, 0.75, 0.8, 0.22), Color(0.7, 0.75, 0.8, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	tex.width = 8
	tex.height = 128
	for i in 3:
		var f := TextureRect.new()
		f.texture = tex
		f.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		f.stretch_mode = TextureRect.STRETCH_SCALE
		f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		f.size = Vector2(vp.x * 1.6, vp.y * 0.16)
		f.position = Vector2(-vp.x * 0.3, base_y - vp.y * (0.06 + 0.07 * i))
		add_child(f)
		_fogs.append({"n": f, "v": randf_range(6.0, 16.0) * (1.0 if i % 2 == 0 else -1.0), "x0": f.position.x})
	# poeira
	var dust := CPUParticles2D.new()
	dust.position = Vector2(vp.x * 0.5, vp.y * 0.5)
	dust.amount = 60
	dust.lifetime = 9.0
	dust.preprocess = 9.0
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(vp.x * 0.55, vp.y * 0.5)
	dust.direction = Vector2(1, -0.3)
	dust.spread = 40.0
	dust.initial_velocity_min = 6.0
	dust.initial_velocity_max = 18.0
	dust.scale_amount_min = 1.0
	dust.scale_amount_max = 2.6
	dust.color = Color(0.85, 0.85, 0.8, 0.35)
	add_child(dust)
	# janela da casa (mesma posição de main_menu: x=0.66*w+60..110, y=base-105..-60)
	_window = Polygon2D.new()
	_window.position = Vector2(vp.x * 0.66, base_y)
	_window.polygon = PackedVector2Array([Vector2(60, -105), Vector2(110, -105), Vector2(110, -60), Vector2(60, -60)])
	_window.color = Color(1.0, 0.8, 0.4, 0.0)
	add_child(_window)
	_flash = ColorRect.new()
	_flash.color = Color(0.85, 0.9, 1.0, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_flash)


func _process(delta: float) -> void:
	_t += delta
	var vp := get_viewport_rect().size
	for z in _zombies:
		var n: Node2D = z["n"]
		n.position.x += z["v"] * delta
		n.rotation = sin(_t * 1.4 + z["ph"]) * 0.05
		n.scale.x = absf(n.scale.x) * (1.0 if z["v"] > 0.0 else -1.0)
		if n.position.x > vp.x + 40.0:
			n.position.x = -40.0
		elif n.position.x < -40.0:
			n.position.x = vp.x + 40.0
	for f in _fogs:
		var n: TextureRect = f["n"]
		n.position.x += f["v"] * delta
		if n.position.x > 0.0 or n.position.x < -vp.x * 0.6:
			f["v"] = -f["v"]
	var flick := 0.5 + 0.5 * sin(_t * 7.0) * sin(_t * 2.3) + (0.3 if randf() < 0.03 else 0.0)
	_window.color.a = clampf(0.25 + flick * 0.45, 0.0, 0.8)
	_next_flash -= delta
	if _next_flash <= 0.0:
		_next_flash = randf_range(9.0, 20.0)
		_lightning()


func _lightning() -> void:
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 0.55, 0.04)
	tw.tween_property(_flash, "color:a", 0.05, 0.08)
	tw.tween_property(_flash, "color:a", 0.35, 0.05)
	tw.tween_property(_flash, "color:a", 0.0, 0.5)
	get_tree().create_timer(randf_range(0.8, 2.2)).timeout.connect(func(): AudioManager.play("thunder", -10.0))
