extends SceneTree
## Testes de regra sem interface.
## Uso: godot --headless --path . --import && godot --headless --path . -s tests/run_tests.gd

const PACK := "res://content/packs/original"

var _count := 0
var _fails := 0
var _group := ""
var _scenario := "voo_livre"


## Dados com resultados marcados; quando a fila acaba, tira 6.
class ScriptedRng extends SeededRng:
	var queue: Array[int] = []

	func d6() -> int:
		if queue.is_empty():
			return 6
		var v: int = queue.pop_front()
		return v


func _init() -> void:
	var db: ContentDB = ContentDB.load_pack(PACK)
	_test_strip(db)
	_test_content(db)
	_test_thrust(db)
	_test_real_map(db)
	_test_small_map(db)
	_test_dice(db)
	_test_turn(db)
	_test_mission(db)
	_test_ship_model(db)
	print("%d verificações, %d falhas" % [_count, _fails])
	quit(1 if _fails > 0 else 0)


func check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fails += 1
		print("  FALHOU [%s] %s" % [_group, what])


func eq(got: Variant, want: Variant, what: String) -> void:
	check(got == want, "%s: esperado %s, veio %s" % [what, str(want), str(got)])


func ship_with(db: ContentDB, techs: Array, tanks: float, node: String) -> StackState:
	var s := StackState.new()
	s.node = node
	for t: String in techs:
		s.modules.append(ModuleState.new(t))
	Flight.rebalance(db, s, tanks)
	return s


func best(db: ContentDB, s: StackState, dest: String, idx: int = 0, afterburn: bool = false) -> Array[Flight.Leg]:
	var stops: Dictionary = Flight.plan(db, s, idx, afterburn)["stops"]
	if not stops.has(dest):
		var none: Array[Flight.Leg] = []
		return none
	return Flight.choose(stops[dest])


# ------------------------------------------------------------------ régua
func _test_strip(db: ContentDB) -> void:
	_group = "régua"
	var ratio: float = float(db.rules["step_ratio"])
	for m in range(1, db.strip.max_wet):
		var want: int = maxi(1, roundi(log(float(m + 1) / float(m)) / log(ratio)))
		eq(db.strip.steps_per_tank[m - 1], want, "passos do tanque %d→%d pela equação do foguete" % [m, m + 1])
	eq(db.strip.dry_pos(1), 0, "massa 1 fica na posição 0")
	eq(db.strip.dry_pos(2), 11, "massa 2")
	eq(db.strip.dry_pos(4), 22, "massa 4")
	for m in range(1, db.strip.max_wet + 1):
		eq(db.strip.mass_at(float(db.strip.pos_of_mass(float(m)))), float(m), "ida e volta da massa %d" % m)
	eq(db.strip.pos_of_mass(2.5), 14, "massa 2,5 = 3 passos acima da massa 2")
	check(absf(db.strip.mass_at(5.0) - (1.0 + 5.0 / 11.0)) < 0.0001, "posição 5 fica a 5/11 do primeiro tanque")
	eq(db.strip.weight_class(2.0)["id"], "pluma", "massa úmida 2")
	eq(db.strip.weight_class(2.5)["id"], "sonda", "massa úmida 2,5")
	eq(db.strip.weight_class(8.0)["id"], "batedor", "massa úmida 8")
	eq(db.strip.weight_class(8.5)["id"], "cargueiro", "massa úmida 8,5")
	eq(db.strip.weight_class(17.0)["id"], "rebocador", "massa úmida 17")


# ------------------------------------------------------------------ conteúdo
func _nice(c: float) -> float:
	if c >= 3.0:
		return roundf(c)
	if c >= 1.0:
		return roundf(c * 2.0) / 2.0
	return 1.0 / roundf(1.0 / c)


func _test_content(db: ContentDB) -> void:
	_group = "conteúdo"
	for id: String in db.techs:
		var t: Dictionary = db.techs[id]
		if not t.has("spec"):
			continue
		var spec: Dictionary = t["spec"]
		var exhaust: float = float(spec["isp_s"]) * 9.80665 / 1000.0   # km/s
		var force_kn: float = float(spec.get("force_kn", 0.0))
		if spec.has("power_mw"):
			force_kn = 2.0 * float(spec["efficiency"]) * float(spec["power_mw"]) * 1000.0 / (exhaust * 1000.0)
		eq(int(t["thruster"]["thrust"]), roundi(1.0 + log(force_kn / 0.75) / log(2.0)), "empuxo de %s derivado da ficha" % id)
		check(absf(float(t["thruster"]["consumption"]) - _nice(40.0 / exhaust)) < 0.0001, "consumo de %s derivado da ficha" % id)
	var sc: Dictionary = db.pack["scenarios"]["voo_livre"]
	for list_key: String in ["ship", "base", "hand"]:
		for id in sc[list_key]:
			check(db.techs.has(str(id)), "tecnologia %s do cenário existe" % id)
	check(db.map.nodes.has(db.map.home), "o mapa tem a casa")
	for e in db.map.edges:
		check(db.map.nodes.has(e["a"]) and db.map.nodes.has(e["b"]), "aresta %s–%s liga nós existentes" % [e["a"], e["b"]])
	var probe: StackState = ship_with(db, ["capsula_criogenica"], 0.0, db.map.home)
	var loose: Dictionary = Flight.plan(db, probe, 0, false, true)["stops"]
	var sites: Array[String] = db.map.site_ids()
	check(sites.size() >= 20, "pelo menos 20 sítios (tem %d)" % sites.size())
	for id in sites:
		var site: Dictionary = db.map.nodes[id]["site"]
		check(int(site["size"]) >= 1 and str(site["class"]) != "", "sítio %s tem gravidade e classe" % id)
		check(loose.has(id), "sítio %s tem rota desde a casa" % id)
	var table: Array = ContentDB.read_json(PACK + "/map.json")["validation"]
	for row: Dictionary in table:
		var err: float = absf(float(row["queimas_mapa"]) - float(row["queimas_fisicas"]))
		check(err <= 0.75, "%s → %s a menos de 0,75 queima da física (erro %.2f)" % [row["origem"], row["destino"], err])


# ------------------------------------------------------------------ empuxo
func _test_thrust(db: ContentDB) -> void:
	_group = "empuxo"
	var s: StackState = ship_with(db, ["capsula_criogenica"], 0.0, "terra_leo")
	eq(Flight.thrust_report(db, s, 0, false)["net"], 13, "cápsula vazia: 11 + pluma 2")
	s = ship_with(db, ["capsula_criogenica"], 10.0, "terra_leo")
	eq(Flight.fuel_steps(db, s), 39, "10 tanques sobre massa 1")
	eq(Flight.thrust_report(db, s, 0, false)["net"], 10, "cápsula com massa úmida 11: 11 + cargueiro −1")

	s = ship_with(db, ["motor_nuclear_termico"], 3.0, "terra_leo")
	eq(Flight.fuel_steps(db, s), 15, "3 tanques sobre massa 2")
	eq(Flight.thrust_report(db, s, 0, false)["net"], 9, "nuclear térmico, batedor")
	var ab: Dictionary = Flight.thrust_report(db, s, 0, true)
	eq(ab["net"], 10, "pós-combustão soma 1")
	eq(ab["fuel"], 13, "pós-combustão gasta 2 passos antes do voo")

	s = ship_with(db, ["propulsor_hall"], 1.0, "terra_leo")
	check((Flight.thrust_report(db, s, 0, false)["verdict"] as Verdict).has("falta_suporte"), "Hall sem gerador não funciona")
	s = ship_with(db, ["propulsor_hall", "painel_fotovoltaico"], 0.0, "terra_leo")
	eq(Flight.thrust_report(db, s, 0, false)["net"], 5, "Hall com painéis na Terra: 3 + pluma 2 + sol 0")
	s.node = "marte_orbita"
	eq(Flight.thrust_report(db, s, 0, false)["net"], 4, "os painéis rendem 1 a menos em Marte")
	s = ship_with(db, ["propulsor_hall", "painel_fotovoltaico", "gerador_nuclear"], 0.0, "marte_orbita")
	var both: Dictionary = Flight.thrust_report(db, s, 0, false)
	eq(both["net"], 3, "com os dois geradores em Marte usa o nuclear: 3 + batedor 0")
	eq(both["solar"], false, "e não depende do Sol")

	s = ship_with(db, ["capsula_criogenica"], 0.0, "terra_leo")
	s.cargo_tanks = 22
	Flight.rebalance(db, s, 0.0)
	check(bool(Flight.thrust_report(db, s, 0, false)["ok"]), "massa seca 23 ainda voa")
	s.cargo_tanks = 23
	Flight.rebalance(db, s, 0.0)
	check((Flight.thrust_report(db, s, 0, false)["verdict"] as Verdict).has("massa_seca_maxima"), "massa seca 24 não voa")

	s = ship_with(db, ["vela_fotonica"], 0.0, "terra_leo")
	eq(Flight.thrust_report(db, s, 0, false)["net"], 2, "vela na Terra: 0 + pluma 2")
	s.node = "mercurio_orbita"
	eq(Flight.thrust_report(db, s, 0, false)["net"], 5, "vela em Mercúrio: +3 de sol")


# ------------------------------------------------------------------ mapa real
func _test_real_map(db: ContentDB) -> void:
	_group = "mapa"
	var s: StackState = ship_with(db, ["capsula_criogenica"], 3.0, "terra_leo")
	eq(Flight.fuel_steps(db, s), 22, "3 tanques sobre massa 1")
	var mars: Array[Flight.Leg] = best(db, s, "marte_orbita")
	eq(mars.size(), 2, "órbita de Marte: rota econômica e rota segura")
	if mars.size() == 2:
		eq(mars[0].spent(), 9, "econômica: uma queima e aerocaptura")
		eq(mars[0].risks, 1, "econômica: uma rolagem de perigo")
		eq(mars[1].spent(), 18, "segura: partida + captura")
		eq(mars[1].burns, 2, "segura: duas queimas")
		eq(mars[1].risks, 0, "segura: sem perigo")
		eq(mars[1].rads, 1, "as duas cruzam Van Allen")
	var moon: Array[Flight.Leg] = best(db, s, "lua_orbita")
	check(moon.size() >= 1 and moon[0].spent() == 18 and moon[0].burns == 2, "órbita da Lua: 2 queimas, 18 passos")
	check(best(db, s, "lua_shackleton").is_empty(), "com 22 passos não pousa na Lua")
	var why: Verdict = Flight.diagnose(db, s, 0, false, "lua_shackleton")
	check(why.has("combustivel_insuficiente"), "e o motivo é combustível")
	check(not why.has("empuxo_abaixo_da_gravidade"), "não é falta de empuxo")
	s = ship_with(db, ["capsula_criogenica"], 4.0, "terra_leo")
	var shack: Array[Flight.Leg] = best(db, s, "lua_shackleton")
	check(shack.size() >= 1 and shack[0].spent() == 23 and shack[0].burns == 3, "com 4 tanques pousa: 2 queimas e meia = 23 passos")

	s = ship_with(db, ["capsula_criogenica"], 3.0, "terra_leo")
	var valles: Array[Flight.Leg] = best(db, s, "marte_valles")
	eq(valles.size(), 2, "superfície de Marte por aerofrenagem: duas opções")
	if valles.size() == 2:
		eq(valles[0].spent(), 9, "econômica: uma queima, duas aerofrenagens")
		eq(valles[0].risks, 2, "econômica: duas rolagens")
		eq(valles[1].risks, 1, "segura: uma rolagem")
		eq(valles[1].spent(), 18, "segura: duas queimas")

	# Decolar de Marte: empuxo maior que 10 e duas queimas de pouso.
	s = ship_with(db, ["capsula_criogenica"], 0.0, "marte_valles")
	s.wet_pos = 18
	var up: Array[Flight.Leg] = best(db, s, "marte_orbita")
	check(up.size() >= 1 and up[0].spent() == 18 and up[0].burns == 2, "decolagem de Marte: 2 queimas de pouso")
	s = ship_with(db, ["propulsor_hall", "gerador_nuclear"], 3.0, "marte_valles")
	check(Flight.diagnose(db, s, 0, false, "marte_orbita").has("empuxo_abaixo_da_gravidade"), "Hall não decola de Marte")

	# Limite de queimas por ano e voo por inércia.
	s = ship_with(db, ["motor_ionico", "gerador_nuclear"], 5.0, "terra_leo")
	eq(Flight.thrust_report(db, s, 0, false)["net"], 1, "iônico com gerador nuclear, cargueiro: 2 − 1")
	check(not best(db, s, "terra_vizinhanca").is_empty(), "uma queima por ano chega à vizinhança da Terra")
	check(Flight.diagnose(db, s, 0, false, "lua_orbita").has("queimas_demais"), "duas queimas não cabem num ano")
	s = ship_with(db, ["vela_fotonica", "robo_minerador", "refinaria_isru"], 0.0, "terra_leo")
	eq(Flight.thrust_report(db, s, 0, false)["net"], 0, "vela carregada: empuxo 0")
	check(not best(db, s, "terra_van_allen").is_empty(), "por inércia ainda anda onde não há queima")
	check(Flight.diagnose(db, s, 0, false, "terra_vizinhanca").has("so_inercia"), "mas não entra numa queima")


# ------------------------------------------------------------------ mapa de teste
func _small_db(db: ContentDB) -> ContentDB:
	var small := ContentDB.new()
	small.pack = db.pack
	small.rules = db.rules
	small.techs = db.techs
	small.strip = db.strip
	small.map = MapGraph.from_data({
		"meta": {"home": "a"},
		"nodes": [
			{"id": "a", "kind": "orbita"}, {"id": "h", "kind": "hohmann"}, {"id": "b", "kind": "orbita"},
			{"id": "c", "kind": "queima", "burn": 1}, {"id": "f", "kind": "sobrevoo", "flyby": 1},
			{"id": "d", "kind": "queima", "burn": 1}, {"id": "o", "kind": "orbita"},
			{"id": "p", "kind": "pouso", "burn": 1, "lander": "meio"},
			{"id": "s", "kind": "sitio", "site": {"size": 6, "class": "silicato", "water": 0}},
			{"id": "x", "kind": "aerofreio", "hazard": "aerofreio"},
		],
		"edges": [
			{"a": "a", "b": "h", "line": "l1"}, {"a": "h", "b": "b", "line": "l1"}, {"a": "h", "b": "c", "line": "l2"},
			{"a": "b", "b": "f", "line": "l1"}, {"a": "f", "b": "d", "line": "l1"}, {"a": "d", "b": "o", "line": "l1"},
			{"a": "o", "b": "p", "line": "l3"}, {"a": "p", "b": "s", "line": "l3"},
			{"a": "o", "b": "x", "line": "l4", "oneway": true, "aerobrake": true},
			{"a": "x", "b": "s", "line": "l4", "oneway": true, "aerobrake": true},
		],
	})
	return small


func _test_small_map(real: ContentDB) -> void:
	_group = "regras"
	var db: ContentDB = _small_db(real)
	var ntr: Array = ["motor_nuclear_termico"]
	var s: StackState = ship_with(db, ntr, 4.0, "a")
	var b: Array[Flight.Leg] = best(db, s, "b")
	check(b.size() == 1 and b[0].burns == 0 and b[0].spent() == 0, "seguir reto num Hohmann é grátis")
	var c: Array[Flight.Leg] = best(db, s, "c")
	check(c.size() == 1 and c[0].burns == 3 and c[0].spent() == 15, "virar sem parar: pivô de 2 + 1 queima = 15 passos")
	s.node = "h"
	c = best(db, s, "c")
	check(c.size() == 1 and c[0].burns == 1, "quem parou no cruzamento vira sem pivô")
	s.node = "b"
	var d: Array[Flight.Leg] = best(db, s, "d")
	check(d.size() == 1 and d[0].burns == 0 and d[0].spent() == 0, "a queima-bônus do sobrevoo paga a queima seguinte")
	s.node = "o"
	var land: Array[Flight.Leg] = best(db, s, "s")
	eq(land.size(), 2, "pouso: aerofrenagem ou motor")
	if land.size() == 2:
		check(land[0].spent() == 0 and land[0].risks == 1, "aerofrenagem: sem combustível, com rolagem")
		check(land[1].spent() == 3 and land[1].burns == 1 and land[1].risks == 0, "meia queima de pouso: 2,5 passos viram 3")
	var stops: Dictionary = Flight.plan(db, s, 0, false)["stops"]
	check(not stops.has("p"), "não dá para parar numa queima de pouso")
	s.node = "s"
	stops = Flight.plan(db, s, 0, false)["stops"]
	check(stops.has("o"), "decola pela queima de pouso")
	for leg: Flight.Leg in stops.get("x", []):
		eq(leg.prev.node, "o", "a seta de aerofrenagem não vale para subir: só se entra nela pela órbita")
	var weak: StackState = ship_with(db, ["propulsor_hall", "painel_fotovoltaico"], 2.0, "o")
	var weak_land: Array[Flight.Leg] = best(db, weak, "s")
	check(weak_land.size() == 1 and weak_land[0].risks == 1, "empuxo 4 não pousa com motor em gravidade 6; só aerofrenagem")


# ------------------------------------------------------------------ dados
func _fresh(db: ContentDB, tanks: int) -> GameState:
	var state: GameState = GameRules.new_game(db, _scenario, 7)
	if tanks > 0:
		GameRules.load_fuel(db, state, state.players[0].ship(), tanks)
	return state


func _test_dice(db: ContentDB) -> void:
	_group = "dados"
	var state: GameState = _fresh(db, 3)
	var p: PlayerState = state.players[0]
	var ship: StackState = p.ship()
	var rng := ScriptedRng.new()
	rng.queue = [6, 1]   # Van Allen, depois a aerocaptura
	var route: Flight.Leg = best(db, ship, "marte_orbita_alta")[0]
	eq(route.risks, 1, "a rota econômica à órbita alta de Marte usa aerocaptura")
	var events: Array[Dictionary] = Flight.fly(db, state, ship, 0, false, route, rng)
	check(ship.modules.is_empty() and ship.node == db.map.home, "tirou 1 na aerocaptura: a nave se perde")
	check(p.hand.has("capsula_criogenica"), "a patente volta para a mão")
	check(events[events.size() - 1]["t"] == "nave_perdida", "o diário registra a perda")

	state = _fresh(db, 3)
	p = state.players[0]
	ship = p.ship()
	rng = ScriptedRng.new()
	rng.queue = [6, 2]
	Flight.fly(db, state, ship, 0, false, best(db, ship, "marte_orbita_alta")[0], rng)
	eq(ship.node, "marte_orbita_alta", "tirou 2: chega")
	eq(Flight.fuel_steps(db, ship), 13, "22 passos menos 9")
	check(ship.moved, "a nave fica marcada como já tendo voado")

	state = _fresh(db, 3)
	p = state.players[0]
	ship = p.ship()
	rng = ScriptedRng.new()
	rng.queue = [6, 1]
	var water: int = p.water
	Flight.fly(db, state, ship, 0, false, best(db, ship, "marte_orbita_alta")[0], rng, true)
	eq(ship.node, "marte_orbita_alta", "com a margem de segurança não rola o perigo")
	eq(p.water, water - 4, "e paga 4 de água")
	eq(rng.queue.size(), 1, "só o dado de radiação foi usado")

	# Radiação: dado 6 − empuxo 4 = 2; os painéis (resistência 1) se perdem e a nave para.
	state = _fresh(db, 0)
	p = state.players[0]
	ship = p.ship()
	ship.modules.clear()
	ship.modules.append(ModuleState.new("propulsor_hall"))
	ship.modules.append(ModuleState.new("painel_fotovoltaico"))
	Flight.rebalance(db, ship, 1.0)
	eq(Flight.thrust_report(db, ship, 0, false)["net"], 4, "Hall + painéis, sonda: 3 + 1")
	rng = ScriptedRng.new()
	rng.queue = [6]
	Flight.fly(db, state, ship, 0, false, best(db, ship, "terra_vizinhanca")[0], rng)
	eq(ship.node, "terra_van_allen", "sem gerador, para no cinturão")
	eq(ship.modules.size(), 1, "sobra só o propulsor")
	check(p.hand.has("painel_fotovoltaico"), "os painéis voltam para a mão")
	eq(Flight.fuel_steps(db, ship), 11, "o tanque a bordo se conserva sobre a nova massa seca")


# ------------------------------------------------------------------ turno
func _test_turn(db: ContentDB) -> void:
	_group = "turno"
	var state: GameState = _fresh(db, 0)
	var p: PlayerState = state.players[0]
	eq(p.water, 24, "água inicial do cenário")
	check(GameRules.check_income(state).ok, "pode pedir renda")
	GameRules.income(db, state)
	eq(p.water, 25, "renda soma 1")
	check(GameRules.check_income(state).has("operacao_feita"), "uma operação por ano")
	check(GameRules.check_boost(db, state, "motor_ionico").has("operacao_feita"), "lançar também é operação")
	GameRules.end_turn(db, state)
	eq(state.year, 2, "o ano avança")
	check(GameRules.check_boost(db, state, "motor_ionico").ok, "no ano seguinte pode lançar")
	GameRules.boost(db, state, "motor_ionico")
	eq(p.water, 24, "lançar custa a massa em água")
	check(not p.hand.has("motor_ionico") and p.base().modules.size() == 6, "a patente vira hardware na base")

	var ship: StackState = p.ship()
	var base: StackState = p.base()
	check(GameRules.check_transfer(db, base, ship, 0).ok, "pode passar um módulo da base para a nave")
	GameRules.transfer(db, state, base, ship, 0)
	eq(Flight.dry_mass(db, ship), 3, "cápsula + nuclear térmico")
	check(GameRules.check_load_fuel(db, state, ship, 3).ok, "pode abastecer na base")
	GameRules.load_fuel(db, state, ship, 3)
	eq(ship.wet_pos, db.strip.dry_pos(6), "3 tanques sobre massa seca 3")
	eq(p.water, 21, "a água sai da base")
	GameRules.unload_fuel(db, state, ship, 1)
	eq(ship.wet_pos, db.strip.dry_pos(5), "devolve um tanque")
	GameRules.jettison(db, state, ship, 2)
	eq(ship.wet_pos, db.strip.dry_pos(5) - 2, "alija dois passos")
	check(GameRules.check_load_fuel(db, state, ship, 40).has("agua_insuficiente"), "não abastece além da água que tem")
	ship.node = "marte_orbita"
	check(GameRules.check_load_fuel(db, state, ship, 1).has("fora_da_base"), "não abastece longe da base")

	# Trocar peças conserva a água; desmontar a nave devolve a água à reserva.
	var st2: GameState = _fresh(db, 10)
	var p2: PlayerState = st2.players[0]
	var steps_light: int = Flight.fuel_steps(db, p2.ship())
	GameRules.transfer(db, st2, p2.base(), p2.ship(), 0)
	eq(Flight.fuel_mass(db, p2.ship()), 10.0, "montar peça não muda a água a bordo")
	check(Flight.fuel_steps(db, p2.ship()) < steps_light, "mais pesada, a mesma água rende menos passos")
	GameRules.transfer(db, st2, p2.ship(), p2.base(), 1)
	eq(Flight.fuel_steps(db, p2.ship()), steps_light, "tirar a peça devolve os passos")
	var before_water: int = p2.water
	GameRules.transfer(db, st2, p2.ship(), p2.base(), 0)
	eq(p2.water, before_water + 10, "nave desmontada devolve a água")
	check(GameRules.check_load_fuel(db, st2, p2.ship(), 1).has("nave_vazia"), "nave sem peças não abastece")
	check(not Mission.lost(st2), "desmontar não é perder a nave")

	var saved: String = JSON.stringify(state.to_dict())
	var again: String = JSON.stringify(GameState.from_dict(JSON.parse_string(saved)).to_dict())
	eq(again, saved, "salvar e carregar devolve o mesmo estado")


# ------------------------------------------------------------------ missão guiada
func _test_mission(db: ContentDB) -> void:
	_group = "missão"
	_scenario = "corrida_marte"
	var state: GameState = _fresh(db, 0)
	_scenario = "voo_livre"
	var steps: Array = Mission.steps(db, state.scenario)
	eq(steps.size(), 8, "a Corrida a Marte tem 8 passos")
	var ship: StackState = state.players[0].ship()
	Mission.advance(db, state, "")
	eq(state.mission_step, 0, "começa no primeiro passo")
	GameRules.load_fuel(db, state, ship, 4)
	Mission.advance(db, state, "")
	eq(state.mission_step, 1, "abastecer 4 tanques cumpre o passo 1")
	Mission.advance(db, state, "marte_orbita")
	eq(state.mission_step, 2, "selecionar a órbita de Marte cumpre o passo 2")
	var rng := ScriptedRng.new()
	rng.queue = [6]
	var routes: Array[Flight.Leg] = best(db, ship, "marte_orbita")
	eq(routes.size(), 2, "o passo 3 oferece rota econômica e rota segura")
	Flight.fly(db, state, ship, 0, false, routes[1], rng)
	Mission.advance(db, state, "")
	eq(state.mission_step, 3, "chegar à órbita de Marte cumpre o passo 3")
	GameRules.end_turn(db, state)
	Mission.advance(db, state, "")
	eq(state.mission_step, 4, "encerrar o ano cumpre o passo 4")
	var down: Array[Flight.Leg] = best(db, ship, "marte_boreal")
	check(down.size() >= 1 and down[0].spent() == 0 and down[0].risks == 1, "a descida é por aerofrenagem, sem combustível")
	Flight.fly(db, state, ship, 0, false, down[0], rng, true)
	Mission.advance(db, state, "")
	eq(state.mission_step, 5, "pousar em Marte cumpre o passo 5")
	eq(GameRules.yield_at(db, ship, ship.node), 4, "cápsula no polo: 1 + 4 de água - índice 1")
	check(GameRules.check_extract(db, state, ship).ok, "pode extrair no ano do pouso")
	GameRules.extract(db, state, ship)
	check(GameRules.check_extract(db, state, ship).has("operacao_feita"), "extrair é a operação do ano")
	Mission.advance(db, state, "")
	eq(state.mission_step, 6, "uma extração no polo já paga a volta")
	GameRules.end_turn(db, state)
	Mission.advance(db, state, "")
	eq(state.mission_step, 7, "no ano seguinte a nave está pronta")
	# Extrair demais deixa a nave pesada para decolar; soltar água resolve.
	var tanks: int = ship.wet_pos
	ship.wet_pos = db.strip.pos_of_mass(28.0)
	check(best(db, ship, db.map.home).is_empty(), "com 27 de água a cápsula não decola de Marte")
	var drop: int = GameRules.steps_to_lighten(db, ship, 0, false, db.map.home)
	check(drop > 0, "o jogo acha quanto soltar")
	GameRules.jettison(db, state, ship, drop)
	check(not best(db, ship, db.map.home).is_empty(), "depois de soltar, a volta fica possível")
	ship.wet_pos = tanks
	var home: Array[Flight.Leg] = best(db, ship, db.map.home)
	check(not home.is_empty(), "há rota direta da superfície de Marte para a Terra")
	Flight.fly(db, state, ship, 0, false, home[0], rng, true)
	Mission.advance(db, state, "")
	eq(state.mission_step, 8, "voltar à órbita da Terra encerra a missão")
	eq(state.year, 3, "ida e volta em 3 anos")
	eq(state.players[0].water, 12, "24 de água, menos 4 tanques e duas margens de segurança")
	check(not Mission.lost(state), "a nave está inteira")


## Toda tecnologia do pacote tem peça 3D e imagem, e a nave cresce com elas.
func _test_ship_model(db: ContentDB) -> void:
	for id: String in db.techs:
		check(ResourceLoader.exists("res://assets/nave/kit/%s.glb" % id), "peça 3D de %s" % id)
		check(ResourceLoader.exists("res://assets/cartas/%s.png" % id), "imagem de %s" % id)
	var model := ShipModel.new()
	model.build(db, ["capsula_criogenica"], 0)
	var alone: float = model.span
	# Nenhuma peça pode ficar atrás do bocal da cápsula.
	model.build(db, ["capsula_criogenica"], 6)
	var stern: float = 99.0
	var behind: float = 99.0
	for piece: Node3D in model.get_child(model.get_child_count() - 1).get_children():
		if piece.scene_file_path.contains("capsula"):
			stern = piece.position.x - 2.0
		elif piece.scene_file_path.contains("tanque"):
			behind = minf(behind, piece.position.x - 0.95)
	check(behind > stern + 0.7, "os tanques deixam o bocal livre")
	model.build(db, ["capsula_criogenica", "robo_minerador", "propulsor_hall"], 3)
	check(model.span > alone + 3.0, "a nave cresce com carga, tanques e motor")
	eq(ShipModel.tanks_for(0.0), 0, "sem água, sem tanque")
	eq(ShipModel.tanks_for(40.0), ShipModel.MAX_TANKS, "o número de tanques desenhados tem teto")
	model.free()
