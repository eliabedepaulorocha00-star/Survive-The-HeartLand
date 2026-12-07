extends CanvasLayer
## HUD: barras de vida, stamina, fome e sede, arma equipada, FPS, abates, dica
## contextual, avisos rápidos e telas de pausa / morte / mochila.
## Também cria os controles touch.

const TouchControlsScript = preload("res://scripts/ui/touch_controls.gd")
const SettingsMenuScript = preload("res://scripts/ui/settings_menu.gd")
const MapScreenScript = preload("res://scripts/ui/map_screen.gd")
const InventoryScreenScript = preload("res://scripts/ui/inventory_screen.gd")

const CrosshairScript = preload("res://scripts/ui/crosshair.gd")
var _crosshair
var player
var controls

var _stamina_fill: Panel
var _health_fill: Panel
var _hunger_fill: Panel
var _thirst_fill: Panel
var _weapon_label: Label
var _inv_screen
var _map_screen
var _moodle_box: HBoxContainer
var _moodle_key: String = ""
var _fps_label: Label
var _kills_label: Label
var _wet_label: Label
var _clock_label: Label
var _compass_label: Label
var _hint_label: Label
var _toast_label: Label
var _toast_tween: Tween
var _pause_panel: Control
var _dead_panel: Control
var _dead_info: Label
var _vignette: TextureRect
var _sleep_overlay: ColorRect
var _sleep_label: Label
var _lid_top: ColorRect
var _lid_bot: ColorRect
var _lids: float = 0.0
var _flash: float = 0.0
var _last_hp: float = -1.0
var _shown := {}  # fração exibida de cada barra (suaviza)
var _pulse: float = 0.0


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS

	controls = TouchControlsScript.new()
	controls.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(controls)

	var ch = CrosshairScript.new()
	ch.player = player
	ch.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(ch)
	_crosshair = ch

	_make_vignette()
	_make_sleep_layers()
	_health_fill = _make_bar(24.0, Color(0.75, 0.12, 0.12), "Vida")
	_stamina_fill = _make_bar(44.0, Color(0.90, 0.78, 0.20), "Fôlego")
	_hunger_fill = _make_bar(64.0, Color(0.80, 0.52, 0.18), "Fome")
	_thirst_fill = _make_bar(84.0, Color(0.28, 0.58, 0.92), "Sede")
	_fps_label = _make_label(Vector2(24.0, 108.0), 15, Color(0.8, 0.85, 0.8, 0.8))
	_kills_label = _make_label(Vector2(24.0, 130.0), 18, Color(0.9, 0.9, 0.85))
	_wet_label = _make_label(Vector2(24.0, 156.0), 16, Color(0.6, 0.8, 1.0))
	_weapon_label = _make_label(Vector2(24.0, 180.0), 16, Color(0.92, 0.90, 0.80))
	_moodle_box = HBoxContainer.new()
	_moodle_box.position = Vector2(24.0, 208.0)
	_moodle_box.add_theme_constant_override("separation", 6)
	_moodle_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_moodle_box)
	_clock_label = _make_label(Vector2(0.0, 16.0), 20, Color(0.92, 0.90, 0.80))
	_compass_label = _make_label(Vector2(0.0, 52.0), 17, Color(0.85, 0.88, 0.92))
	_style_pill_label(_clock_label)
	_hint_label = _make_label(Vector2(0.0, 0.0), 22, Color(1.0, 0.9, 0.6))
	_style_pill_label(_hint_label)
	_toast_label = _make_label(Vector2(0.0, 0.0), 22, Color(0.95, 0.75, 0.35))
	_style_pill_label(_toast_label)
	_toast_label.modulate.a = 0.0

	var pause_parts := _make_panel("PAUSADO", [
		["CONTINUAR", func(): GameManager.change_state(GameManager.State.IN_GAME)],
		["CONFIGURAÇÕES", func(): _open_settings()],
		["[TESTE] MUDAR CLIMA", func(): GameManager.debug_command.emit("next_weather")],
		["[TESTE] AVANÇAR 3 HORAS", func(): GameManager.debug_command.emit("advance_3h")],
		["MENU PRINCIPAL", func(): GameManager.back_to_menu()],
	])
	_pause_panel = pause_parts["panel"]

	var dead_parts := _make_panel("VOCÊ MORREU", [
		["TENTAR DE NOVO", func(): GameManager.start_game()],
		["MENU PRINCIPAL", func(): GameManager.back_to_menu()],
	])
	_dead_panel = dead_parts["panel"]
	_dead_info = Label.new()
	_dead_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dead_info.add_theme_font_size_override("font_size", 22)
	dead_parts["box"].add_child(_dead_info)
	dead_parts["box"].move_child(_dead_info, 1)

	GameManager.state_changed.connect(_on_state_changed)
	GameManager.message.connect(_show_toast)
	get_viewport().size_changed.connect(_reposition)
	_reposition()


func _process(_delta: float) -> void:
	_fps_label.visible = GameSettings.show_stats
	if GameSettings.show_stats:
		var ram_mb := int(OS.get_static_memory_usage() / 1048576.0)
		var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		_fps_label.text = "FPS %d  |  RAM %d MB  |  Draw %d" % [Engine.get_frames_per_second(), ram_mb, draws]
	_kills_label.text = "Zumbis abatidos: %d" % GameManager.kills
	_clock_label.text = GameManager.clock_text
	if player == null or not is_instance_valid(player):
		return
	# bússola: norte = -Z; bearing cresce para leste
	var bearing := fposmod(rad_to_deg(-player.rig.yaw), 360.0)
	var names := ["N", "NE", "L", "SE", "S", "SO", "O", "NO"]
	_compass_label.text = "%s  %d°" % [names[int(roundf(bearing / 45.0)) % 8], int(bearing)]
	_wet_label.text = ("Molhado: %d%%" % int(player.wetness * 100.0)) if player.wetness > 0.05 else ""
	_pulse += _delta
	_update_sleep_fx(_delta)
	var hp_frac := clampf(player.health / player.max_health, 0.0, 1.0)
	_set_bar(_health_fill, hp_frac, Color(0.80, 0.14, 0.14), _delta, hp_frac < 0.25)
	_set_bar(_stamina_fill, clampf(player.stamina / player.max_stamina, 0.0, 1.0), Color(0.85, 0.35, 0.15) if player.exhausted else Color(0.92, 0.80, 0.22), _delta)
	_set_bar(_hunger_fill, clampf(player.hunger / 100.0, 0.0, 1.0), Color(0.85, 0.20, 0.15) if player.hunger < 12.0 else Color(0.82, 0.54, 0.20), _delta, player.hunger < 12.0)
	_set_bar(_thirst_fill, clampf(player.thirst / 100.0, 0.0, 1.0), Color(0.85, 0.20, 0.15) if player.thirst < 12.0 else Color(0.30, 0.60, 0.94), _delta, player.thirst < 12.0)
	if _last_hp >= 0.0 and player.health < _last_hp - 0.01:
		_flash = minf(1.0, _flash + (_last_hp - player.health) / 20.0 + 0.25)
	_last_hp = player.health
	_flash = maxf(0.0, _flash - _delta * 1.6)
	var low := clampf((0.35 - hp_frac) / 0.35, 0.0, 1.0)
	if _vignette != null:
		_vignette.modulate.a = clampf(_flash * 0.9 + low * (0.30 + 0.12 * sin(_pulse * 4.0)), 0.0, 0.95)
	_weapon_label.text = "%s  |  Mochila %.1f/%.0f kg" % [player.weapon_status(), player.inventory.total_weight(), player.inventory.capacity]
	_hint_label.text = player.hint_text
	_hint_label.visible = player.hint_text != ""
	_update_moodles()


## Moodles: avisos de estado (fome, dor, sangramento...). Gravidade 1 = amarelo, 2 = vermelho.
func _update_moodles() -> void:
	var list: Array = []
	if player.hunger < 12.0:
		list.append(["Faminto", 2])
	elif player.hunger < 30.0:
		list.append(["Fome", 1])
	if player.thirst < 12.0:
		list.append(["Sedento", 2])
	elif player.thirst < 30.0:
		list.append(["Sede", 1])
	if player.exhausted:
		list.append(["Exausto", 2])
	elif player.stamina < 25.0:
		list.append(["Cansado", 1])
	var b = player.body
	if b.has_bite():
		list.append(["Mordido", 2])
	if b.bleeding_count() > 0:
		list.append(["Sangrando x%d" % b.bleeding_count(), 2])
	if b.infection > 0.5:
		list.append(["Infecção", 2])
	elif b.infection > 0.05:
		list.append(["Infecção leve", 1])
	if int(b.fractures["legs"]) != 0 or int(b.fractures["arms"]) != 0:
		list.append(["Fratura", 2 if (int(b.fractures["legs"]) == 1 or int(b.fractures["arms"]) == 1) else 1])
	if b.pain() > 0.5:
		list.append(["Dor forte", 2])
	elif b.pain() > 0.05:
		list.append(["Dor", 1])
	if player.wetness > 0.5:
		list.append(["Molhado", 1])
	if player.warmth < -0.7:
		list.append(["Congelando", 2])
	elif player.warmth < -0.35:
		list.append(["Frio", 1])
	elif player.warmth > 0.8:
		list.append(["Insolação", 2])
	elif player.warmth > 0.45:
		list.append(["Calor", 1])
	if player.energy <= 0.0:
		list.append(["Desmaiando", 2])
	elif player.energy < 12.0:
		list.append(["Exausto de sono", 2])
	elif player.energy < 30.0:
		list.append(["Sonolento", 1])
	if player.panic > 0.8:
		list.append(["Pânico", 2])
	elif player.panic > 0.45:
		list.append(["Nervoso", 1])
	var key := str(list)
	if key == _moodle_key:
		return
	_moodle_key = key
	for c in _moodle_box.get_children():
		_moodle_box.remove_child(c)
		c.queue_free()
	for m in list:
		var l := Label.new()
		l.text = " %s " % m[0]
		l.add_theme_font_size_override("font_size", 14)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.65, 0.12, 0.10, 0.85) if int(m[1]) == 2 else Color(0.70, 0.55, 0.12, 0.85)
		sb.set_corner_radius_all(3)
		l.add_theme_stylebox_override("normal", sb)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_moodle_box.add_child(l)


func _reposition() -> void:
	var vp := get_viewport().get_visible_rect().size
	for l in [_hint_label, _toast_label, _clock_label, _compass_label]:
		l.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		l.anchor_left = 0.5
		l.anchor_right = 0.5
	_hint_label.position.y = vp.y * 0.62
	_toast_label.position.y = vp.y * 0.18
	_clock_label.position.y = 14.0
	_compass_label.position.y = 50.0


func _pill(color: Color, radius: int = 7, border: Color = Color(0, 0, 0, 0), bw: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	if bw > 0:
		sb.border_color = border
		sb.set_border_width_all(bw)
	return sb


func _make_bar(top: float, color: Color, caption: String = "") -> Panel:
	var bg := Panel.new()
	bg.add_theme_stylebox_override("panel", _pill(Color(0.02, 0.02, 0.03, 0.55), 8, Color(1, 1, 1, 0.16), 1))
	bg.position = Vector2(24.0, top)
	bg.size = Vector2(240.0, 14.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var fill := Panel.new()
	fill.add_theme_stylebox_override("panel", _pill(color, 6))
	fill.position = Vector2(2.0, 2.0)
	fill.size = Vector2(236.0, 10.0)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_child(fill)
	if caption != "":
		var cap := Label.new()
		cap.text = caption
		cap.position = Vector2(248.0, -4.0)
		cap.add_theme_font_size_override("font_size", 14)
		cap.add_theme_color_override("font_color", Color(0.9, 0.9, 0.85, 0.85))
		cap.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		cap.add_theme_constant_override("shadow_offset_x", 1)
		cap.add_theme_constant_override("shadow_offset_y", 1)
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.add_child(cap)
	return fill


## Atualiza uma barra: a largura anima suavemente e a cor muda sem recriar nada.
func _set_bar(fill: Panel, frac: float, color: Color, delta: float, pulse: bool = false) -> void:
	var key := fill.get_instance_id()
	var cur: float = _shown.get(key, frac)
	cur = lerpf(cur, frac, clampf(8.0 * delta, 0.0, 1.0))
	_shown[key] = cur
	fill.size.x = maxf(10.0, 236.0 * cur) if cur > 0.01 else 0.0
	var sb: StyleBoxFlat = fill.get_theme_stylebox("panel")
	var c := color
	if pulse:
		c = color.lerp(Color(1, 1, 1), 0.25 + 0.25 * sin(_pulse * 7.0))
	sb.bg_color = c


## Etiqueta com fundo arredondado (some quando está vazia).
func _style_pill_label(l: Label) -> void:
	var sb := _pill(Color(0.03, 0.03, 0.04, 0.55), 12, Color(1, 1, 1, 0.12), 1)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	l.add_theme_stylebox_override("normal", sb)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## Vinheta vermelha nas bordas: pisca ao levar dano e pulsa com a vida baixa.
func _make_sleep_layers() -> void:
	_lid_top = ColorRect.new()
	_lid_bot = ColorRect.new()
	for l in [_lid_top, _lid_bot]:
		l.color = Color(0, 0, 0, 0.96)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(l)
		move_child(l, 1)
	_sleep_overlay = ColorRect.new()
	_sleep_overlay.color = Color(0.0, 0.0, 0.02, 1.0)
	_sleep_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sleep_overlay.modulate.a = 0.0
	add_child(_sleep_overlay)
	move_child(_sleep_overlay, 2)
	_sleep_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sleep_label = Label.new()
	_sleep_label.text = "Zzz...\nDormindo (toque em AÇÃO ou mova-se para acordar)"
	_sleep_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sleep_label.add_theme_font_size_override("font_size", 22)
	_sleep_label.add_theme_color_override("font_color", Color(0.75, 0.8, 0.9))
	_sleep_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sleep_overlay.add_child(_sleep_label)
	_sleep_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_sleep_label.grow_horizontal = Control.GROW_DIRECTION_BOTH


## Pálpebras pesadas quando o sono aperta; tela preta enquanto dorme.
func _update_sleep_fx(delta: float) -> void:
	var vp := get_viewport().get_visible_rect().size
	var target_overlay := 1.0 if player.sleeping else 0.0
	_sleep_overlay.modulate.a = lerpf(_sleep_overlay.modulate.a, target_overlay, 1.0 - exp(-4.0 * delta))
	_sleep_overlay.visible = _sleep_overlay.modulate.a > 0.01
	var lid_target := 0.0
	if player.drowsy > 0.0 and not player.sleeping:
		# fecha e abre devagar; quanto mais sono, mais fecha
		lid_target = player.drowsy * (0.10 + 0.18 * (0.5 + 0.5 * sin(_pulse * (0.9 + player.drowsy))))
	_lids = lerpf(_lids, lid_target, 1.0 - exp(-3.0 * delta))
	_lid_top.size = Vector2(vp.x, vp.y * 0.5 * _lids)
	_lid_top.position = Vector2.ZERO
	_lid_bot.size = Vector2(vp.x, vp.y * 0.5 * _lids)
	_lid_bot.position = Vector2(0.0, vp.y - _lid_bot.size.y)
	_lid_top.visible = _lids > 0.005
	_lid_bot.visible = _lid_top.visible


func _make_vignette() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(0.6, 0.0, 0.0, 0.0))
	g.set_color(1, Color(0.6, 0.0, 0.0, 0.85))
	g.set_offset(0, 0.45)
	g.set_offset(1, 1.0)
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 256
	t.height = 256
	_vignette = TextureRect.new()
	_vignette.texture = t
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.modulate.a = 0.0
	add_child(_vignette)
	move_child(_vignette, 0)
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _make_label(pos: Vector2, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _make_panel(title: String, entries: Array) -> Dictionary:
	var panel := ColorRect.new()
	panel.color = Color(0, 0, 0, 0.68)
	panel.visible = false
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	center.add_child(box)

	var lbl := Label.new()
	lbl.text = title
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 52)
	box.add_child(lbl)

	for e in entries:
		var b := Button.new()
		b.text = e[0]
		b.custom_minimum_size = Vector2(340.0, 60.0)
		b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(func(): AudioManager.play("click", -6.0))
		b.pressed.connect(e[1])
		box.add_child(b)

	return {"panel": panel, "box": box}


func _on_state_changed(_old_state: int, new_state: int) -> void:
	if new_state != GameManager.State.IN_GAME and _inv_screen != null:
		_inv_screen.close()  # pausou ou morreu com a mochila aberta
	_fade_panel(_pause_panel, new_state == GameManager.State.PAUSED)
	_fade_panel(_dead_panel, new_state == GameManager.State.PLAYER_DEAD)
	if new_state == GameManager.State.PLAYER_DEAD:
		_dead_info.text = "%s\nZumbis abatidos: %d" % [player.death_cause, GameManager.kills]


func _fade_panel(p: Control, show: bool) -> void:
	if show and not p.visible:
		p.modulate.a = 0.0
		p.visible = true
		var tw := create_tween()
		tw.tween_property(p, "modulate:a", 1.0, 0.25)
	elif not show:
		p.visible = false


func _open_settings() -> void:
	var s = SettingsMenuScript.new()
	add_child(s)


## Abre a mochila; se `cont` (nó de container.gd) vier, mostra também o conteúdo dele.
func open_inventory(cont = null) -> void:
	if _inv_screen != null or player == null or not is_instance_valid(player) or player.dead:
		return
	if GameManager.state != GameManager.State.IN_GAME:
		return
	if cont != null:
		AudioManager.play("rustle", -6.0)
		cont.open_loot()  # o loot só é sorteado na primeira abertura
	_inv_screen = InventoryScreenScript.new()
	_inv_screen.player = player
	_inv_screen.container = cont
	_inv_screen.closed.connect(_on_inventory_closed)
	add_child(_inv_screen)
	controls.blocked = true
	player.ui_locked = true


## Abre o mapa (item "Mapa"). Precisa estar na mochila.
func open_map() -> void:
	if player == null or not is_instance_valid(player) or player.dead or GameManager.state != GameManager.State.IN_GAME:
		return
	if _map_screen != null:
		return
	if _inv_screen != null:
		_inv_screen.close()
	var ms = MapScreenScript.new()
	ms.player = player
	ms.chunks = get_tree().root.find_child("Chunks", true, false)
	ms.closed.connect(func():
		_map_screen = null
		controls.blocked = false
		if player != null and is_instance_valid(player):
			player.ui_locked = false)
	_map_screen = ms
	add_child(ms)
	controls.blocked = true
	player.ui_locked = true


func _on_inventory_closed() -> void:
	_inv_screen = null
	controls.blocked = false
	if player != null and is_instance_valid(player):
		player.ui_locked = false


func _show_toast(text: String) -> void:
	_toast_label.text = text
	_toast_label.visible = true
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_label.modulate.a = 0.0
	var base_y: float = get_viewport().get_visible_rect().size.y * 0.18
	_toast_label.position.y = base_y + 14.0
	_toast_tween = create_tween()
	_toast_tween.set_parallel(true)
	_toast_tween.tween_property(_toast_label, "modulate:a", 1.0, 0.18)
	_toast_tween.tween_property(_toast_label, "position:y", base_y, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_toast_tween.chain().tween_interval(2.0)
	_toast_tween.chain().tween_property(_toast_label, "modulate:a", 0.0, 0.5)
