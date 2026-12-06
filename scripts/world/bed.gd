extends Node3D
## Cama: dormir restaura energia e faz o tempo passar rápido. Só deixa dormir sem zumbis por perto.

var blocks: bool = false
var kind: String = "bed"


func _ready() -> void:
	add_to_group("doors")


func title() -> String:
	return "Cama"


func action_label(_p = null) -> String:
	return "DORMIR"


func interact(player) -> void:
	player.try_sleep(1.0)


func damage(_a: float) -> bool:
	return false
