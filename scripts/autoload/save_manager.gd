extends Node
## Autoload "SaveManager": salva e carrega o jogo (jogador, mochila, ferimentos, hora/clima e o estado do
## mundo: recipientes já abertos, itens soltos e quantos zumbis restam em cada chunk).
## Um único espaço de save, criptografado em user://savegame.dat (o Android guarda isso no app).
## Salva sozinho a cada 45 s, ao pausar, ao voltar ao menu e quando o app vai para o segundo plano.

const PATH := "user://savegame.dat"
const KEY := "heartland-save-v1-9f3a"
const VERSION := 1
const AUTOSAVE_S := 45.0

var world = null  # registrado por world.gd
var pending: Dictionary = {}  # dados lidos do disco, aplicados quando o mundo nascer
var _timer: float = AUTOSAVE_S


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func has_save() -> bool:
	return FileAccess.file_exists(PATH)


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


## Lê o save e começa o jogo a partir dele.
func continue_game() -> bool:
	var d := read_save()
	if d.is_empty():
		return false
	pending = d
	GameManager.start_game()
	return true


func take_pending() -> Dictionary:
	var d := pending
	pending = {}
	return d


func read_save() -> Dictionary:
	if not has_save():
		return {}
	var f := FileAccess.open_encrypted_with_pass(PATH, FileAccess.READ, KEY)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary and int(parsed.get("version", 0)) == VERSION:
		return parsed
	return {}


func save_now() -> bool:
	if world == null or not is_instance_valid(world):
		return false
	if GameManager.state != GameManager.State.IN_GAME and GameManager.state != GameManager.State.PAUSED:
		return false
	var data: Dictionary = world.collect_save()
	if data.is_empty():
		return false
	data["version"] = VERSION
	data["saved_at"] = Time.get_unix_time_from_system()
	var f := FileAccess.open_encrypted_with_pass(PATH, FileAccess.WRITE, KEY)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	return true


func _process(delta: float) -> void:
	if GameManager.state != GameManager.State.IN_GAME:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = AUTOSAVE_S
		save_now()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_now()


# --- Conversões (JSON não guarda Vector3 nem chaves inteiras) ---

static func vec(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


static func unvec(a) -> Vector3:
	if a is Array and a.size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO
