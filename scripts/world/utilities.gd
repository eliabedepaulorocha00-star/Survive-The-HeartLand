extends Node
## Liga e desliga as luzes das construções quando a rede elétrica cai.
## Na queda, as lâmpadas piscam por alguns segundos antes de apagar de vez.

const GeneratorScript = preload("res://scripts/world/generator.gd")

var _flicker: float = 0.0
var _poll: float = 0.0


func _ready() -> void:
	GameManager.utilities_changed.connect(_on_changed)
	_apply(GameManager.power_on)


func _on_changed() -> void:
	if GameManager.power_on:
		_apply(true)
	else:
		_flicker = 3.0


func _process(delta: float) -> void:
	if _flicker <= 0.0:
		# sem rede: a cada segundo reavalia lâmpadas perto de geradores
		if not GameManager.power_on:
			_poll -= delta
			if _poll <= 0.0:
				_poll = 1.0
				_apply(false)
		return
	_flicker -= delta
	var on := true
	if _flicker > 0.0:
		on = sin(_flicker * 38.0) * sin(_flicker * 17.0) > -0.2 and _flicker > 0.6
		AudioManager.play("click", -14.0, 0.6) if randf() < 0.05 else null
	else:
		on = false
	_apply(on)


func _apply(on: bool) -> void:
	for l in get_tree().get_nodes_in_group("power_lamps"):
		l.visible = on or GeneratorScript.powered_near(get_tree(), l.global_position)
