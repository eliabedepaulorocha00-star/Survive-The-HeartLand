extends Node
## Autoload "GameManager": máquina de estados global do jogo.
## Estados: MainMenu, LobbySetup, LoadingWorld, InGame, Paused, PlayerDead.

enum State { MAIN_MENU, LOBBY_SETUP, LOADING_WORLD, IN_GAME, PAUSED, PLAYER_DEAD }

signal state_changed(old_state: int, new_state: int)
signal message(text: String)
signal debug_command(cmd: String)
signal sound_emitted(pos: Vector3, radius: float)

const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
const GAME_SCENE := "res://scenes/game.tscn"

var state: int = State.MAIN_MENU
var kills: int = 0

# Publicados pelo sistema de dia/noite e clima (time_weather.gd)
var visibility_factor: float = 1.0  # multiplica o alcance de visão dos zumbis
var noise_factor: float = 1.0  # multiplica o ruído dos passos (chuva abafa)
var rain_amount: float = 0.0
var weather_name: String = "Nublado"
var clock_text: String = ""

# Serviços públicos: a rede elétrica e a água caem em dias sorteados a cada jogo novo
signal utilities_changed
var power_on: bool = true
var water_on: bool = true
var power_off_day: int = 5
var water_off_day: int = 3
var drained_taps: Dictionary = {}  # torneiras que já cuspiram o resto de água (chave = posição)

# Atmosfera interna (indoor.gd): 0 = ao ar livre, 1 = dentro de casa
var indoor_k: float = 0.0
var eye_exposure: float = 1.0  # adaptação dos olhos ao entrar/sair de ambientes escuros


## Regras do jogo (escolhidas na tela "Nova partida"): chave -> índice da opção.
const RULE_DEFS := [
	{"key": "pop", "label": "População de zumbis", "opts": [["Nenhum", 0.0], ["Poucos", 0.5], ["Normal", 1.0], ["Muitos", 1.6], ["Infestado", 2.4]]},
	{"key": "horde", "label": "Hordas", "opts": [["Nunca", 0.0], ["Raras", 0.6], ["Normais", 1.0], ["Frequentes", 1.7]]},
	{"key": "zspeed", "label": "Velocidade dos zumbis", "opts": [["Lentos", 0.7], ["Normais", 1.0], ["Rápidos", 1.4]]},
	{"key": "loot", "label": "Quantidade de loot", "opts": [["Escasso", 0.5], ["Normal", 1.0], ["Abundante", 1.6]]},
	{"key": "needs", "label": "Fome e sede", "opts": [["Lentas", 0.6], ["Normais", 1.0], ["Rápidas", 1.6]]},
	{"key": "power", "label": "Queda da luz", "opts": [["Logo (dia 2–3)", [2, 3]], ["Normal (dia 4–7)", [4, 7]], ["Tarde (dia 8–12)", [8, 12]], ["Nunca", [99999, 99999]]]},
	{"key": "water", "label": "Queda da água", "opts": [["Logo (dia 1–2)", [1, 2]], ["Normal (dia 2–4)", [2, 4]], ["Tarde (dia 5–8)", [5, 8]], ["Nunca", [99999, 99999]]]},
]
const PRESETS := {
	"Fácil": {"pop": 1, "horde": 1, "zspeed": 0, "loot": 2, "needs": 0, "power": 2, "water": 2},
	"Normal": {"pop": 2, "horde": 2, "zspeed": 1, "loot": 1, "needs": 1, "power": 1, "water": 1},
	"Difícil": {"pop": 3, "horde": 3, "zspeed": 1, "loot": 0, "needs": 2, "power": 0, "water": 0},
	"Pesadelo": {"pop": 4, "horde": 3, "zspeed": 2, "loot": 0, "needs": 2, "power": 0, "water": 0},
}
var rules: Dictionary = PRESETS["Normal"].duplicate()
var world_seed: int = 0  # 0 = cidade clássica (Millbrook); outro valor = mundo aleatório gerado dessa semente
var hour_of_day: float = 12.0
var game_hours: float = 0.0  # horas de jogo desde o dia 1 (para estragar comida)
var time_mult: float = 1.0  # >1 enquanto o jogador dorme (o relógio do jogo corre mais rápido)
var ambient_temp: float = 20.0  # °C ao ar livre (dia/noite, clima, estação que esfria a cada dia)


func rule_val(key: String):
	for d in RULE_DEFS:
		if d["key"] == key:
			var i := clampi(int(rules.get(key, 0)), 0, d["opts"].size() - 1)
			return d["opts"][i][1]
	return 1.0


func roll_utilities() -> void:
	var w: Array = rule_val("water")
	var pw: Array = rule_val("power")
	water_off_day = randi_range(int(w[0]), int(w[1]))
	power_off_day = randi_range(int(pw[0]), int(pw[1]))
	power_on = true
	water_on = true
	drained_taps.clear()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := get_tree().root
	if root.has_signal("go_back_requested"):
		root.connect("go_back_requested", _on_go_back)


## Troca de estado. As cenas antigas são liberadas pelo próprio Godot ao trocar de cena.
func change_state(new_state: int) -> void:
	if new_state == state:
		return
	var old: int = state
	state = new_state
	match new_state:
		State.MAIN_MENU:
			get_tree().paused = false
			get_tree().change_scene_to_file(MAIN_MENU_SCENE)
		State.LOADING_WORLD:
			get_tree().paused = false
			kills = 0
			visibility_factor = 1.0
			noise_factor = 1.0
			rain_amount = 0.0
			get_tree().change_scene_to_file(GAME_SCENE)
		State.IN_GAME:
			get_tree().paused = false
		State.PAUSED:
			SaveManager.save_now()
			get_tree().paused = true
		_:
			pass
	state_changed.emit(old, new_state)


func start_game() -> void:
	change_state(State.LOADING_WORLD)


func back_to_menu() -> void:
	SaveManager.save_now()
	change_state(State.MAIN_MENU)


## Barulho no mundo (tiro, vidro quebrando, alarme): os zumbis dentro do raio vão investigar.
func emit_sound(pos: Vector3, radius: float) -> void:
	sound_emitted.emit(pos, radius)


func notify(text: String) -> void:
	message.emit(text)


## Botão "voltar" do Android.
func _on_go_back() -> void:
	match state:
		State.IN_GAME:
			change_state(State.PAUSED)
		State.PAUSED:
			change_state(State.IN_GAME)
		State.PLAYER_DEAD:
			change_state(State.MAIN_MENU)
		State.MAIN_MENU:
			get_tree().quit()
