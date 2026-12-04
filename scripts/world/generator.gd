extends Node3D
## Gerador a gasolina no quintal: mantém as luzes das casas próximas acesas sem a rede
## elétrica e faz barulho (atrai zumbis). Cada galão rende ~10 minutos.

const GAS_SECONDS := 600.0
const MAX_FUEL := 1800.0
const LIGHT_RADIUS := 34.0

var running: bool = false
var fuel: float = 0.0
var blocks: bool = false
var kind: String = "generator"

var _noise_t: float = 0.0
var _light: OmniLight3D
var _hum: AudioStreamPlayer3D


func _ready() -> void:
	add_to_group("doors")
	add_to_group("generators")
	fuel = [0.0, 0.0, 120.0, 300.0, 600.0][randi() % 5]
	_hum = AudioManager.loop_3d("gen_loop", -10.0, 6.0, 55.0)
	_hum.autoplay = false
	add_child(_hum)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.6, 0.3)
	_light.omni_range = 3.0
	_light.light_energy = 0.0
	_light.position = Vector3(0, 1.0, 0)
	add_child(_light)


func title() -> String:
	var m := int(fuel / 60.0)
	return "Gerador (%s, combustível ~%d min)" % ["ligado" if running else "desligado", m]


func action_label(player = null) -> String:
	if player != null and fuel <= 0.0 and player.inventory.has_item("gas_can"):
		return "ABASTECER"
	return "DESLIGAR" if running else "LIGAR"


func interact(player) -> void:
	if fuel <= 0.0 and player.inventory.has_item("gas_can"):
		player.inventory.consume_one("gas_can")
		fuel = minf(MAX_FUEL, fuel + GAS_SECONDS)
		GameManager.notify("Gerador abastecido")
		return
	if running:
		running = false
		GameManager.notify("Gerador desligado")
		return
	if fuel <= 0.0:
		GameManager.notify("Sem combustível. Traga um galão de gasolina.")
		return
	running = true
	GameManager.emit_sound(global_position, 55.0)
	GameManager.notify("Gerador ligado (barulhento!)")


func damage(_a: float) -> bool:
	return false


func _process(delta: float) -> void:
	if not running:
		_light.light_energy = 0.0
		if _hum.playing:
			_hum.stop()
		return
	if not _hum.playing:
		_hum.play()
	fuel -= delta
	if fuel <= 0.0:
		fuel = 0.0
		running = false
		GameManager.notify("O gerador ficou sem combustível")
		return
	_light.light_energy = 0.4 + 0.1 * sin(Time.get_ticks_msec() * 0.03)
	_noise_t -= delta
	if _noise_t <= 0.0:
		_noise_t = 4.0
		GameManager.emit_sound(global_position, 55.0)


## Há um gerador ligado perto de `pos`?
static func powered_near(tree: SceneTree, pos: Vector3, radius: float = LIGHT_RADIUS) -> bool:
	for g in tree.get_nodes_in_group("generators"):
		if g.running and g.global_position.distance_to(pos) <= radius:
			return true
	return false
