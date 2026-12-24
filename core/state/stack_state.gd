class_name StackState extends RefCounted
## Pilha de hardware num espaço do mapa: a base em órbita, a nave ou um posto.

var owner: int = 0
var kind: String = "nave"        # "base", "nave" ou "posto"
var node: String = ""
var modules: Array[ModuleState] = []
var cargo_tanks: int = 0         # água levada como carga (conta na massa seca)
var wet_pos: int = 0             # posição da massa úmida na régua de combustível
var moved: bool = false          # já voou neste ano


func to_dict() -> Dictionary:
	var mods: Array = []
	for m in modules:
		mods.append(m.to_dict())
	return {"owner": owner, "kind": kind, "node": node, "modules": mods,
		"cargo_tanks": cargo_tanks, "wet_pos": wet_pos, "moved": moved}


static func from_dict(d: Dictionary) -> StackState:
	var s := StackState.new()
	s.owner = int(d.get("owner", 0))
	s.kind = str(d["kind"])
	s.node = str(d["node"])
	for m: Dictionary in d.get("modules", []):
		s.modules.append(ModuleState.from_dict(m))
	s.cargo_tanks = int(d.get("cargo_tanks", 0))
	s.wet_pos = int(d.get("wet_pos", 0))
	s.moved = bool(d.get("moved", false))
	return s
