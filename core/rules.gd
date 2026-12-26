class_name GameRules extends RefCounted
## Ações de turno fora do voo: operações (uma por ano) e ações livres.
## Cada ação tem um check_* que devolve Verdict e um método que aplica e narra.


static func new_game(db: ContentDB, scenario_id: String, seed_value: int) -> GameState:
	var sc: Dictionary = db.pack["scenarios"][scenario_id]
	var state := GameState.new()
	state.seed_value = seed_value
	state.scenario = scenario_id
	state.players.append(new_player(db, sc, 0))
	return state


## Um jogador com a base, a nave e as patentes iniciais do cenário.
static func new_player(db: ContentDB, sc: Dictionary, index: int) -> PlayerState:
	var p := PlayerState.new()
	p.name = str(sc.get("player", "Jogador"))
	p.water = int(sc.get("water", 0))
	for t in sc.get("hand", []):
		p.hand.append(str(t))
	var base := StackState.new()
	base.kind = "base"
	base.owner = index
	base.node = db.map.home
	for t in sc.get("base", []):
		base.modules.append(ModuleState.new(str(t)))
	Flight.rebalance(db, base, 0.0)
	var ship := StackState.new()
	ship.kind = "nave"
	ship.owner = index
	ship.node = db.map.home
	for t in sc.get("ship", []):
		ship.modules.append(ModuleState.new(str(t)))
	Flight.rebalance(db, ship, float(sc.get("ship_tanks", 0)))
	p.stacks.append(base)
	p.stacks.append(ship)
	return p


static func _log(state: GameState, ev: Dictionary) -> Array[Dictionary]:
	state.history.append(ev)
	var out: Array[Dictionary] = [ev]
	return out


# ------------------------------------------------------------ operações
static func check_income(state: GameState) -> Verdict:
	var v := Verdict.new()
	if state.players[state.current].operation_done:
		v.add("operacao_feita")
	return v


## Renda: recebe água da Terra na base.
static func income(db: ContentDB, state: GameState) -> Array[Dictionary]:
	var p: PlayerState = state.players[state.current]
	var gain: int = int(db.rules.get("income", 1))
	p.water += gain
	p.operation_done = true
	return _log(state, {"t": "renda", "agua": gain})


static func check_boost(db: ContentDB, state: GameState, tech_id: String) -> Verdict:
	var v := Verdict.new()
	var p: PlayerState = state.players[state.current]
	if p.operation_done:
		v.add("operacao_feita")
	if not p.hand.has(tech_id):
		return v.add("nao_esta_na_mao")
	var cost: int = int(db.tech(tech_id).get("mass", 0))
	if p.water < cost:
		v.add("agua_insuficiente", {"custo": cost, "tem": p.water})
	return v


## Lançamento: uma patente da mão vira hardware na base; custa a massa em água.
static func boost(db: ContentDB, state: GameState, tech_id: String) -> Array[Dictionary]:
	var p: PlayerState = state.players[state.current]
	var cost: int = int(db.tech(tech_id).get("mass", 0))
	p.hand.erase(tech_id)
	p.water -= cost
	p.base().modules.append(ModuleState.new(tech_id))
	p.operation_done = true
	return _log(state, {"t": "lancamento", "nome": db.tech_name(tech_id), "custo": cost})


## Tanques por ano que a nave tira do sítio onde está: 1 + água do sítio − índice de
## extração da melhor peça a bordo (índice menor é melhor). Zero se não há como.
static func yield_at(db: ContentDB, stack: StackState, node: String) -> int:
	if not db.map.is_site(node):
		return 0
	var best := 99
	for m in stack.modules:
		best = mini(best, int(db.tech(m.tech_id).get("isru", 99)))
	return 0 if best == 99 else maxi(0, 1 + int(db.map.nodes[node]["site"].get("water", 0)) - best)


static func check_extract(db: ContentDB, state: GameState, stack: StackState) -> Verdict:
	var v := Verdict.new()
	if state.players[stack.owner].operation_done:
		v.add("operacao_feita")
	if not db.map.is_site(stack.node):
		return v.add("fora_de_sitio")
	if yield_at(db, stack, stack.node) < 1:
		return v.add("sem_extracao")
	if Flight.wet_mass(db, stack) + 1.0 > float(db.strip.max_wet) + 0.0001:
		v.add("massa_umida_maxima", {"max": db.strip.max_wet})
	return v


## Extração: a água do próprio sítio vira combustível. É a operação do ano.
static func extract(db: ContentDB, state: GameState, stack: StackState) -> Array[Dictionary]:
	var room: int = int(floor(float(db.strip.max_wet) - Flight.wet_mass(db, stack) + 0.0001))
	var tanks: int = mini(yield_at(db, stack, stack.node), room)
	stack.wet_pos = db.strip.pos_of_mass(Flight.wet_mass(db, stack) + float(tanks))
	state.players[stack.owner].operation_done = true
	return _log(state, {"t": "extrai", "em": db.map.nodes[stack.node]["name"], "tanques": tanks, "passos": Flight.fuel_steps(db, stack)})


# ------------------------------------------------------------ ações livres
static func check_transfer(db: ContentDB, from: StackState, to: StackState, index: int) -> Verdict:
	var v := Verdict.new()
	if from.node != to.node:
		return v.add("fora_da_base")
	if index < 0 or index >= from.modules.size():
		return v.add("modulo_invalido")
	if to.kind != "base":
		var mass: int = int(db.tech(from.modules[index].tech_id).get("mass", 0))
		var dry_after: int = maxi(1, Flight.dry_mass(db, to) + mass if not to.modules.is_empty() or to.cargo_tanks > 0 else mass)
		if float(dry_after) + Flight.fuel_mass(db, to) > float(db.strip.max_wet) + 0.0001:
			v.add("massa_umida_maxima", {"max": db.strip.max_wet})
	return v


## Passa um módulo entre duas pilhas no mesmo espaço. A água a bordo se conserva.
static func transfer(db: ContentDB, state: GameState, from: StackState, to: StackState, index: int) -> Array[Dictionary]:
	var fuel_from: float = Flight.fuel_mass(db, from)
	var fuel_to: float = Flight.fuel_mass(db, to)
	var m: ModuleState = from.modules[index]
	from.modules.remove_at(index)
	to.modules.append(m)
	Flight.rebalance(db, from, 0.0 if from.kind == "base" else fuel_from)
	Flight.rebalance(db, to, 0.0 if to.kind == "base" else fuel_to)
	var out: Array[Dictionary] = _log(state, {"t": "transfere", "nome": db.tech_name(m.tech_id), "destino": "a base" if to.kind == "base" else "a nave"})
	# Sem nenhuma peça não há nave: a água que estava nela volta para a reserva.
	if from.kind != "base" and from.modules.is_empty() and fuel_from > 0.0 and _at_base(state, from):
		var back: int = int(floor(fuel_from + 0.0001))
		state.players[from.owner].water += back
		Flight.rebalance(db, from, 0.0)
		out.append_array(_log(state, {"t": "devolve", "tanques": back}))
	return out


static func _at_base(state: GameState, stack: StackState) -> bool:
	var base: StackState = state.players[stack.owner].base()
	return base != null and base.node == stack.node


static func check_load_fuel(db: ContentDB, state: GameState, stack: StackState, tanks: int) -> Verdict:
	var v := Verdict.new()
	var p: PlayerState = state.players[stack.owner]
	if stack.modules.is_empty():
		return v.add("nave_vazia")
	if not _at_base(state, stack):
		return v.add("fora_da_base")
	if p.water < tanks:
		v.add("agua_insuficiente", {"custo": tanks, "tem": p.water})
	if Flight.wet_mass(db, stack) + float(tanks) > float(db.strip.max_wet) + 0.0001:
		v.add("massa_umida_maxima", {"max": db.strip.max_wet})
	return v


## Abastece: cada tanque de água da base vira uma unidade de massa de combustível.
static func load_fuel(db: ContentDB, state: GameState, stack: StackState, tanks: int) -> Array[Dictionary]:
	state.players[stack.owner].water -= tanks
	stack.wet_pos = db.strip.pos_of_mass(Flight.wet_mass(db, stack) + float(tanks))
	return _log(state, {"t": "abastece", "tanques": tanks, "passos": Flight.fuel_steps(db, stack)})


static func check_unload_fuel(db: ContentDB, state: GameState, stack: StackState, tanks: int) -> Verdict:
	var v := Verdict.new()
	if not _at_base(state, stack):
		return v.add("fora_da_base")
	if Flight.fuel_mass(db, stack) + 0.0001 < float(tanks):
		v.add("sem_combustivel")
	return v


static func unload_fuel(db: ContentDB, state: GameState, stack: StackState, tanks: int) -> Array[Dictionary]:
	var dry: int = Flight.dry_mass(db, stack)
	stack.wet_pos = maxi(db.strip.dry_pos(dry), db.strip.pos_of_mass(Flight.wet_mass(db, stack) - float(tanks)))
	state.players[stack.owner].water += tanks
	return _log(state, {"t": "devolve", "tanques": tanks})


static func check_jettison(db: ContentDB, stack: StackState, steps: int) -> Verdict:
	var v := Verdict.new()
	if steps < 1 or Flight.fuel_steps(db, stack) < steps:
		v.add("sem_combustivel")
	return v


## Menor número de passos a jogar fora para o destino entrar no alcance; 0 se não
## resolve. Nave cheia demais não vence a gravidade, mesmo com água de sobra.
static func steps_to_lighten(db: ContentDB, stack: StackState, module: int, afterburn: bool, dest: String) -> int:
	if stack.moved or module < 0:
		return 0
	var full: int = stack.wet_pos
	var out := 0
	for n in range(1, Flight.fuel_steps(db, stack) + 1):
		stack.wet_pos = full - n
		if (Flight.plan(db, stack, module, afterburn)["stops"] as Dictionary).has(dest):
			out = n
			break
	stack.wet_pos = full
	return out


## Alija combustível para ficar numa classe de peso mais leve.
static func jettison(_db: ContentDB, state: GameState, stack: StackState, steps: int) -> Array[Dictionary]:
	stack.wet_pos -= steps
	return _log(state, {"t": "alija", "passos": steps})


# ------------------------------------------------------------ passagem do ano
## Passa a vez. Quando todos já jogaram, o ano vira.
static func end_turn(_db: ContentDB, state: GameState) -> Array[Dictionary]:
	if state.current < state.players.size() - 1:
		state.current += 1
		return _log(state, {"t": "vez", "quem": state.players[state.current].name})
	state.current = 0
	if state.scenario == "corrida" and (state.year >= state.limit or state.players.any(func(p: PlayerState) -> bool: return p.finished > 0)):
		state.over = true
		return _log(state, {"t": "fim"})
	for p in state.players:
		p.operation_done = false
		for s in p.stacks:
			s.moved = false
	state.year += 1
	return _log(state, {"t": "ano", "ano": state.year})
