class_name Race extends RefCounted
## Corrida entre jogadores: extrair água em cada mundo pedido e trazer a amostra
## até a órbita da Terra. Todos jogam o mesmo número de anos; a partida acaba no
## fim do ano em que alguém completa a lista.


static func goals(db: ContentDB) -> Dictionary:
	return db.pack.get("goals", {})


## Mundos que a corrida pede: [{"id", "name", "bodies"}].
static func targets(db: ContentDB, state: GameState) -> Array:
	return (goals(db).get(state.goal, {}) as Dictionary).get("targets", [])


## cfg: {"goal", "water", "limit", "players": [{"name", "kind", "level"}]}
static func new_match(db: ContentDB, cfg: Dictionary, seed_value: int) -> GameState:
	var state := GameState.new()
	state.seed_value = seed_value
	state.scenario = "corrida"
	state.goal = str(cfg["goal"])
	state.limit = int(cfg.get("limit", 15))
	var sc: Dictionary = db.pack["scenarios"]["corrida"]
	for spec: Dictionary in cfg["players"]:
		var p: PlayerState = GameRules.new_player(db, sc, state.players.size())
		p.name = str(spec["name"])
		p.kind = str(spec.get("kind", "humano"))
		p.level = int(spec.get("level", 1))
		p.water = int(cfg.get("water", sc.get("water", 24)))
		state.players.append(p)
	return state


static func target_of(db: ContentDB, state: GameState, node: String) -> String:
	if not db.map.is_site(node):
		return ""
	for t: Dictionary in targets(db, state):
		if (t["bodies"] as Array).has(str(db.map.nodes[node]["body"])):
			return str(t["id"])
	return ""


static func target_name(db: ContentDB, state: GameState, id: String) -> String:
	for t: Dictionary in targets(db, state):
		if str(t["id"]) == id:
			return str(t["name"])
	return id


## Confere amostras, entregas e perdas depois de uma ação do jogador `who`.
static func after(db: ContentDB, state: GameState, who: int, events: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state.scenario != "corrida":
		return out
	var p: PlayerState = state.players[who]
	var ship: StackState = p.ship()
	for ev in events:
		if str(ev["t"]) == "extrai":
			var id: String = target_of(db, state, ship.node)
			if id != "" and not p.aboard.has(id) and not p.delivered.has(id):
				p.aboard.append(id)
				out.append({"t": "amostra", "quem": p.name, "mundo": target_name(db, state, id)})
		elif str(ev["t"]) == "nave_perdida":
			p.losses += 1
			p.aboard.clear()
	if ship.modules.is_empty():
		p.aboard.clear()
	elif ship.node == db.map.home and not p.aboard.is_empty():
		for id in p.aboard:
			p.delivered.append(id)
			out.append({"t": "entrega", "quem": p.name, "mundo": target_name(db, state, id)})
		p.aboard.clear()
		if p.finished == 0 and p.delivered.size() >= targets(db, state).size():
			p.finished = state.year
			out.append({"t": "completou", "quem": p.name, "ano": state.year})
	for ev in out:
		state.history.append(ev)
	return out


## Classificação: quem completou primeiro; depois amostras; por fim, água.
static func ranking(state: GameState) -> Array[int]:
	var order: Array[int] = []
	for i in state.players.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return _score(state, a) > _score(state, b) if _score(state, a) != _score(state, b) else a < b)
	return order


static func _score(state: GameState, i: int) -> int:
	var p: PlayerState = state.players[i]
	var early: int = 1000 - p.finished if p.finished > 0 else 0
	return early * 1000000 + p.delivered.size() * 100000 + p.aboard.size() * 10000 + p.water


## Empate só existe se tudo for igual.
static func winners(state: GameState) -> Array[int]:
	var order: Array[int] = ranking(state)
	return order.filter(func(i: int) -> bool: return _score(state, i) == _score(state, order[0]))
