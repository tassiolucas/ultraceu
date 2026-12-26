class_name PlayerState extends RefCounted
## Um jogador: água na base (moeda e propelente), patentes na mão e pilhas no mapa.

var name: String = ""
var water: int = 0
var hand: Array[String] = []       # ids de tecnologia: ideias, abertas a todos
var stacks: Array[StackState] = []
var kind: String = "humano"        # "humano" ou "robo"
var level: int = 1                 # nível do robô: 0, 1 ou 2
var aboard: Array[String] = []     # amostras na nave
var delivered: Array[String] = []  # amostras entregues
var finished: int = 0              # ano em que completou a corrida
var losses: int = 0
var operation_done: bool = false   # uma operação por ano


func base() -> StackState:
	return _first("base")


func ship() -> StackState:
	return _first("nave")


func _first(kind: String) -> StackState:
	for s in stacks:
		if s.kind == kind:
			return s
	return null


func to_dict() -> Dictionary:
	var st: Array = []
	for s in stacks:
		st.append(s.to_dict())
	return {"name": name, "water": water, "hand": hand.duplicate(), "stacks": st,
		"operation_done": operation_done, "kind": kind, "level": level, "aboard": aboard.duplicate(),
		"delivered": delivered.duplicate(), "finished": finished, "losses": losses}


static func from_dict(d: Dictionary) -> PlayerState:
	var p := PlayerState.new()
	p.name = str(d.get("name", ""))
	p.water = int(d.get("water", 0))
	for t in d.get("hand", []):
		p.hand.append(str(t))
	for s: Dictionary in d.get("stacks", []):
		p.stacks.append(StackState.from_dict(s))
	p.kind = str(d.get("kind", "humano"))
	p.level = clampi(int(d.get("level", 1)), 0, 2)
	for t in d.get("aboard", []):
		p.aboard.append(str(t))
	for t in d.get("delivered", []):
		p.delivered.append(str(t))
	p.finished = int(d.get("finished", 0))
	p.losses = int(d.get("losses", 0))
	p.operation_done = bool(d.get("operation_done", false))
	return p
