extends Node
## Atmosfera de interior: suaviza "dentro/fora" (player.sheltered) e faz os olhos se adaptarem:
## entrar num lugar escuro escurece a tela por um instante; sair para a luz do dia ofusca.
## Também abafa o som (filtro passa-baixa e eco leve) via AudioManager.

var player
var _was_in: bool = false
var _started: bool = false


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var inside: bool = bool(player.sheltered)
	if not _started:
		_started = true
		_was_in = inside
		GameManager.indoor_k = 1.0 if inside else 0.0
	GameManager.indoor_k = move_toward(GameManager.indoor_k, 1.0 if inside else 0.0, delta * 2.0)
	if inside != _was_in:
		_was_in = inside
		var daylight := _daylight()
		if inside:
			GameManager.eye_exposure = 0.55  # escuro de repente
		elif daylight > 0.5:
			GameManager.eye_exposure = 1.9  # saiu para a claridade: ofuscado
	GameManager.eye_exposure = move_toward(GameManager.eye_exposure, 1.0, delta * 0.55)


func _daylight() -> float:
	var tw = get_parent().get("_time_weather")
	if tw == null:
		return 1.0
	var h: float = tw.hour
	return 1.0 if (h >= 6.5 and h <= 18.0) else 0.0
