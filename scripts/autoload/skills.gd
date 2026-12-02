extends Node
## Habilidades por prática: cada uma ganha XP quando você faz a coisa. Livros dobram o XP daquela habilidade.

signal leveled(id: String, level: int)

const MAX_LEVEL := 10
const NAMES := {
	"carpentry": "Carpintaria",
	"aim": "Mira e recarga",
	"stealth": "Furtividade",
	"firstaid": "Primeiros socorros",
	"mechanics": "Mecânica",
}
const EFFECTS := {
	"carpentry": "estruturas mais resistentes",
	"aim": "menos tremor e recarga mais rápida",
	"stealth": "menos barulho ao andar",
	"firstaid": "cura mais com remédios",
	"mechanics": "ligação direta e economia de gasolina",
}

var xp: Dictionary = {}
var book: Dictionary = {}  # multiplicador de XP por habilidade (livro lido = 2x)


func _ready() -> void:
	reset()


func reset() -> void:
	xp = {}
	book = {}
	for k in NAMES:
		xp[k] = 0.0
		book[k] = 1.0


## XP total acumulado para chegar ao nível L.
func xp_for(level: int) -> float:
	return 50.0 * float(level) * float(level + 1) * 0.5


func level(id: String) -> int:
	var x: float = float(xp.get(id, 0.0))
	var l := 0
	while l < MAX_LEVEL and x >= xp_for(l + 1):
		l += 1
	return l


## Fração 0..1 do nível atual até o próximo.
func progress(id: String) -> float:
	var l := level(id)
	if l >= MAX_LEVEL:
		return 1.0
	var a := xp_for(l)
	var b := xp_for(l + 1)
	return clampf((float(xp.get(id, 0.0)) - a) / (b - a), 0.0, 1.0)


## 0..1 (nível / 10): base dos efeitos.
func f(id: String) -> float:
	return float(level(id)) / float(MAX_LEVEL)


func add_xp(id: String, amount: float) -> void:
	if not NAMES.has(id) or amount <= 0.0:
		return
	var before := level(id)
	xp[id] = float(xp[id]) + amount * float(book.get(id, 1.0))
	var after := level(id)
	if after > before:
		GameManager.notify("%s subiu para o nível %d!" % [NAMES[id], after])
		leveled.emit(id, after)


## Lê um livro: dobra o XP daquela habilidade (só vale uma vez por habilidade).
func read_book(id: String) -> bool:
	if not NAMES.has(id) or float(book.get(id, 1.0)) >= 2.0:
		return false
	book[id] = 2.0
	return true


func export_state() -> Dictionary:
	return {"xp": xp.duplicate(), "book": book.duplicate()}


func import_state(d: Dictionary) -> void:
	reset()
	for k in d.get("xp", {}):
		if xp.has(k):
			xp[k] = float(d["xp"][k])
	for k in d.get("book", {}):
		if book.has(k):
			book[k] = float(d["book"][k])
