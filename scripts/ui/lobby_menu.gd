extends Control
## Tela "Nova partida": predefinições de dificuldade + regras individuais.

var _values: Dictionary = {}
var _labels: Dictionary = {}
var _preset_label: Label
var _world_label: Label
var _seed: int = 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_values = GameManager.PRESETS["Normal"].duplicate()
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.03, 0.03, 0.94)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 48.0
	root.offset_right = -48.0
	root.offset_top = 24.0
	root.offset_bottom = -24.0
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	var title := Label.new()
	title.text = "NOVA PARTIDA"
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.85, 0.85, 0.8))
	root.add_child(title)

	var pr := HBoxContainer.new()
	pr.add_theme_constant_override("separation", 8)
	root.add_child(pr)
	for name in GameManager.PRESETS:
		var b := _btn(name, 130.0)
		b.pressed.connect(func(): _apply_preset(name))
		pr.add_child(b)

	var wr := HBoxContainer.new()
	wr.add_theme_constant_override("separation", 8)
	root.add_child(wr)
	_world_label = Label.new()
	_world_label.custom_minimum_size = Vector2(380.0, 0.0)
	_world_label.add_theme_font_size_override("font_size", 20)
	_world_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.45))
	wr.add_child(_world_label)
	var classic := _btn("CLÁSSICO", 150.0)
	classic.pressed.connect(func(): _set_seed(0))
	wr.add_child(classic)
	var roll := _btn("SORTEAR MUNDO", 220.0)
	roll.pressed.connect(func(): _set_seed(randi_range(100000, 999999)))
	wr.add_child(roll)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)

	for d in GameManager.RULE_DEFS:
		var key: String = d["key"]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		list.add_child(row)
		var l := Label.new()
		l.text = d["label"]
		l.custom_minimum_size = Vector2(300.0, 0.0)
		l.add_theme_font_size_override("font_size", 20)
		row.add_child(l)
		var left := _btn("<", 56.0)
		left.pressed.connect(func(): _step(key, -1))
		row.add_child(left)
		var v := Label.new()
		v.custom_minimum_size = Vector2(230.0, 0.0)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_theme_font_size_override("font_size", 20)
		v.add_theme_color_override("font_color", Color(1.0, 0.8, 0.45))
		row.add_child(v)
		_labels[key] = v
		var right := _btn(">", 56.0)
		right.pressed.connect(func(): _step(key, 1))
		row.add_child(right)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	root.add_child(bottom)
	var back := _btn("VOLTAR", 180.0)
	back.pressed.connect(queue_free)
	bottom.add_child(back)
	var go := _btn("COMEÇAR", 240.0)
	go.pressed.connect(_start)
	bottom.add_child(go)
	_preset_label = Label.new()
	_preset_label.add_theme_font_size_override("font_size", 18)
	_preset_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.68))
	bottom.add_child(_preset_label)
	_refresh()


func _btn(text: String, w: float) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, 48.0)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(func(): AudioManager.play("click", -6.0))
	return b


func _apply_preset(name: String) -> void:
	_values = GameManager.PRESETS[name].duplicate()
	_refresh()


func _step(key: String, dir: int) -> void:
	for d in GameManager.RULE_DEFS:
		if d["key"] == key:
			var n: int = d["opts"].size()
			_values[key] = posmod(int(_values[key]) + dir, n)
	_refresh()


func _set_seed(v: int) -> void:
	_seed = v
	_refresh()


func _refresh() -> void:
	_world_label.text = "Mundo: Millbrook (clássico)" if _seed == 0 else "Mundo aleatório #%d" % _seed
	for d in GameManager.RULE_DEFS:
		_labels[d["key"]].text = d["opts"][int(_values[d["key"]])][0]
	var found := "Personalizado"
	for name in GameManager.PRESETS:
		if GameManager.PRESETS[name] == _values:
			found = name
	_preset_label.text = "Dificuldade: " + found


func _start() -> void:
	GameManager.rules = _values.duplicate()
	GameManager.world_seed = _seed
	SaveManager.delete_save()
	SaveManager.pending = {}
	GameManager.start_game()
