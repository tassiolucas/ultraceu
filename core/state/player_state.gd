class_name PlayerState extends RefCounted
## Um jogador: água na base (moeda e propelente), patentes na mão e pilhas no mapa.

var name: String = ""
var water: int = 0
var hand: Array[String] = []       # ids de tecnologia: ideias, abertas a todos
var stacks: Array[StackState] = []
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
		"operation_done": operation_done}


static func from_dict(d: Dictionary) -> PlayerState:
	var p := PlayerState.new()
	p.name = str(d.get("name", ""))
	p.water = int(d.get("water", 0))
	for t in d.get("hand", []):
		p.hand.append(str(t))
	for s: Dictionary in d.get("stacks", []):
		p.stacks.append(StackState.from_dict(s))
	p.operation_done = bool(d.get("operation_done", false))
	return p
