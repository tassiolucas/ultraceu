class_name Turn extends RefCounted
## Executa, nas regras, o lance que um robô escolheu. Separado em pedaços para a
## tela poder mostrar o voo entre um e outro.


## Prepara a nave (peças, água, extração, alívio). Devolve os acontecimentos.
static func prepare(db: ContentDB, state: GameState, who: int, move: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var p: PlayerState = state.players[who]
	var ship: StackState = p.ship()
	var a: String = str(move.get("a", ""))
	if a == "lanca":
		if GameRules.check_boost(db, state, str(move["tech"])).ok:
			out.append_array(GameRules.boost(db, state, str(move["tech"])))
		return out
	if move.has("mods") and ship.node == p.base().node:
		var want: Array = (move["mods"] as Array).duplicate()
		for i in range(ship.modules.size() - 1, -1, -1):
			if want.has(ship.modules[i].tech_id):
				want.erase(ship.modules[i].tech_id)
			elif ship.modules.size() > 1:
				GameRules.transfer(db, state, ship, p.base(), i)
		for id: String in want:
			for i in p.base().modules.size():
				if p.base().modules[i].tech_id == id:
					if GameRules.check_transfer(db, p.base(), ship, i).ok:
						GameRules.transfer(db, state, p.base(), ship, i)
					break
		var aboard: int = int(floor(Flight.fuel_mass(db, ship) + 0.0001))
		var diff: int = int(move["tanks"]) - aboard
		if diff > 0 and GameRules.check_load_fuel(db, state, ship, diff).ok:
			GameRules.load_fuel(db, state, ship, diff)
		elif diff < 0 and GameRules.check_unload_fuel(db, state, ship, -diff).ok:
			GameRules.unload_fuel(db, state, ship, -diff)
	if (a == "extrai" or bool(move.get("extrai", false))) and GameRules.check_extract(db, state, ship).ok:
		out.append_array(GameRules.extract(db, state, ship))
	if a == "voa" and int(move["wet"]) < ship.wet_pos and GameRules.check_jettison(db, ship, ship.wet_pos - int(move["wet"])).ok:
		out.append_array(GameRules.jettison(db, state, ship, ship.wet_pos - int(move["wet"])))
	return out


## A rota do lance, recalculada na situação real. null se não der mais.
static func route(db: ContentDB, state: GameState, who: int, move: Dictionary) -> Flight.Leg:
	if str(move.get("a", "")) != "voa":
		return null
	var ship: StackState = state.players[who].ship()
	var e: int = engine_index(ship, str(move["motor"]))
	if e < 0 or ship.moved:
		return null
	var stops: Dictionary = Flight.plan(db, ship, e, false)["stops"]
	if not stops.has(move["dest"]):
		return null
	var opts: Array[Flight.Leg] = Flight.choose(stops[move["dest"]])
	for leg in opts:
		if leg.risks == int(move["risks"]):
			return leg
	return opts[0]


static func engine_index(ship: StackState, tech_id: String) -> int:
	for i in ship.modules.size():
		if ship.modules[i].tech_id == tech_id:
			return i
	return -1


## Turno completo de um robô, sem tela. Para testes e simulações.
static func play_bot(db: ContentDB, state: GameState, rng: SeededRng) -> void:
	var who: int = state.current
	var bot := Bot.new(db, state, who)
	while bot.step():
		pass
	Race.after(db, state, who, prepare(db, state, who, bot.move))
	var leg: Flight.Leg = route(db, state, who, bot.move)
	if leg != null:
		var ship: StackState = state.players[who].ship()
		Race.after(db, state, who, Flight.fly(db, state, ship, engine_index(ship, str(bot.move["motor"])), false, leg, rng, bool(bot.move["margem"])))
	match Bot.closing_operation(db, state, who):
		"extrai":
			Race.after(db, state, who, GameRules.extract(db, state, state.players[who].ship()))
		"renda":
			GameRules.income(db, state)
	GameRules.end_turn(db, state)
