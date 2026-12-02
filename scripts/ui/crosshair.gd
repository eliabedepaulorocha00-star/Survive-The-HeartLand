extends Control
## Mira no centro da tela: aparece com arma de fogo e abre conforme a dispersão (movimento, coice, pânico).

var player
var _gap: float = 8.0
var _show: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	player = get_parent().player
	var want := false
	var spread := 0.0
	if player != null and is_instance_valid(player) and not player.dead and player.driving == null and not player.ui_locked:
		var e: Dictionary = player.inventory.equipped_entry()
		if not e.is_empty() and ItemDB.is_firearm(str(e["id"])):
			want = true
			spread = player.crosshair_spread()
	if want != _show:
		_show = want
		queue_redraw()
	if not _show:
		return
	var target := 7.0 + spread * 7.0
	_gap = lerpf(_gap, target, 1.0 - exp(-14.0 * delta))
	queue_redraw()


func _draw() -> void:
	if not _show:
		return
	var c := size * 0.5
	var col := Color(1.0, 1.0, 1.0, 0.85)
	var shade := Color(0.0, 0.0, 0.0, 0.55)
	var len := 11.0
	for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var a: Vector2 = c + dir * _gap
		var b: Vector2 = c + dir * (_gap + len)
		draw_line(a + Vector2(1, 1), b + Vector2(1, 1), shade, 3.0)
		draw_line(a, b, col, 2.5)
	draw_circle(c + Vector2(1, 1), 2.2, shade)
	draw_circle(c, 1.8, col)
