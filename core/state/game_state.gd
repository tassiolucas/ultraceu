class_name GameState extends RefCounted
## Estado completo de uma partida. Um turno vale um ano.

var year: int = 1
var current: int = 0
var players: Array[PlayerState] = []
var seed_value: int = 0
var rng_state: int = 0
var scenario: String = ""
var mission_step: int = 0
var goal: String = ""                 # corrida: id do objetivo
var limit: int = 0                    # corrida: último ano
var over: bool = false
var history: Array[Dictionary] = []   # acontecimentos, na ordem


func to_dict() -> Dictionary:
	var ps: Array = []
	for p in players:
		ps.append(p.to_dict())
	return {"format": 1, "year": year, "current": current, "players": ps,
		"scenario": scenario, "goal": goal, "limit": limit, "over": over, "mission_step": mission_step, "seed": seed_value, "rng_state": str(rng_state), "history": history.duplicate(true)}


static func from_dict(d: Dictionary) -> GameState:
	var s := GameState.new()
	s.year = int(d.get("year", 1))
	s.current = int(d.get("current", 0))
	for p: Dictionary in d.get("players", []):
		s.players.append(PlayerState.from_dict(p))
	s.scenario = str(d.get("scenario", ""))
	s.goal = str(d.get("goal", ""))
	s.limit = int(d.get("limit", 0))
	s.over = bool(d.get("over", false))
	s.mission_step = int(d.get("mission_step", 0))
	s.seed_value = int(d.get("seed", 0))
	s.rng_state = str(d.get("rng_state", "0")).to_int()   # 64 bits não cabem num número JSON
	for h: Dictionary in d.get("history", []):
		s.history.append(_whole(h))
	return s


## O JSON devolve todo número como float; os inteiros do diário voltam a ser inteiros.
static func _whole(value: Variant) -> Variant:
	if value is float and value == floorf(value):
		return int(value)
	if value is Dictionary:
		var out := {}
		for k: Variant in value:
			out[k] = _whole(value[k])
		return out
	if value is Array:
		var list: Array = []
		for item: Variant in value:
			list.append(_whole(item))
		return list
	return value
