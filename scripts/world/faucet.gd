extends Node3D
## Torneira de pia. Com a água da rede ligada: enche garrafas vazias (uma por toque) ou mata a sede.
## Depois que a água cai, cada torneira ainda cospe uma garrafa de água turva e depois seca de vez.

const REACH := 2.2


func _ready() -> void:
	add_to_group("faucets")


func key() -> String:
	return "%d,%d" % [roundi(global_position.x), roundi(global_position.z)]


func title() -> String:
	if GameManager.water_on:
		return "Torneira"
	return "Torneira (seca)" if GameManager.drained_taps.has(key()) else "Torneira (fio de água)"


func action_label() -> String:
	return "USAR"


func interact(player) -> void:
	var has_empty: bool = player.inventory.count("bottle_empty") > 0
	if GameManager.water_on:
		if has_empty:
			player.inventory.consume_one("bottle_empty")
			var got: int = player.inventory.add("water_bottle", 1)
			if got <= 0:
				player.inventory.add("bottle_empty", 1)
				GameManager.notify("Mochila pesada demais para a garrafa cheia.")
				return
			AudioManager.play("pickup", -6.0, 0.6)
			GameManager.notify("Encheu uma garrafa com água limpa.")
		elif player.thirst < 97.0:
			player.thirst = minf(100.0, player.thirst + 30.0)
			AudioManager.play("pickup", -6.0, 0.6)
			GameManager.notify("Bebeu direto da torneira.")
		else:
			GameManager.notify("Você não está com sede e não tem garrafa vazia.")
		return
	# Sem água na rede
	var k := key()
	if GameManager.drained_taps.has(k):
		GameManager.notify("A torneira está seca.")
		return
	if not has_empty:
		GameManager.notify("Sai um fio de água turva. Traga uma garrafa vazia.")
		return
	player.inventory.consume_one("bottle_empty")
	if player.inventory.add("dirty_water", 1) <= 0:
		player.inventory.add("bottle_empty", 1)
		GameManager.notify("Mochila pesada demais.")
		return
	GameManager.drained_taps[k] = true
	AudioManager.play("pickup", -6.0, 0.5)
	GameManager.notify("Pegou o resto da água turva. Ferva antes de beber.")
