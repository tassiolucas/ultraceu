class_name Bot extends RefCounted
## Jogador automático. Usa as mesmas regras e as mesmas informações de uma pessoa:
## simula os próximos anos com várias naves e escolhe o plano mais rápido.
## Níveis: 0 fácil, 1 normal, 2 difícil.
##
## Uso: chamar step() até devolver false e então ler `move`. Cada step() é curto,
## para a tela não travar enquanto o robô pensa.

const LOADS := [
	["capsula_criogenica"],
	["capsula_criogenica", "motor_nuclear_termico"],
	["capsula_criogenica", "robo_minerador"],
	["capsula_criogenica", "motor_nuclear_termico", "robo_minerador"],
	["capsula_criogenica", "propulsor_hall", "painel_fotovoltaico"],
	["capsula_criogenica", "propulsor_hall", "gerador_nuclear"],
]
const DEPTH := 8

## Uma situação imaginada: nave, lugar, água e o que já conseguiu.
class Node_:
	var mods: Array[String] = []
	var node := ""
	var wet := 0            # posição na régua
	var water := 0
	var aboard: Array[String] = []
	var years := 0
	var pen := 0.0          # risco, em anos
	var fresh_op := true    # ainda pode fazer a operação deste ano
	var first := {}         # primeiro lance que levou até aqui

	func copy() -> Node_:
		var n := Node_.new()
		n.mods = mods
		n.node = node
		n.wet = wet
		n.water = water
		n.aboard = aboard.duplicate()
		n.years = years
		n.pen = pen
		n.fresh_op = fresh_op
		n.first = first
		return n

var move := {}              # lance escolhido
var db: ContentDB
var state: GameState
var who := 0
var level := 1

var _open: Array[Node_] = []
var _next: Array[Node_] = []
var _seen: Dictionary = {}
var _best: Node_
var _best_score := INF
var _need: Array[String] = []
var _dice := RandomNumberGenerator.new()


func _init(p_db: ContentDB, p_state: GameState, p_who: int) -> void:
	db = p_db
	state = p_state
	who = p_who
	level = state.players[who].level
	_dice.seed = hash([state.seed_value, state.year, who, level])
	for t: Dictionary in Race.targets(db, state):
		if not state.players[who].delivered.has(str(t["id"])):
			_need.append(str(t["id"]))
	_start()


# ------------------------------------------------------------------ início
func _start() -> void:
	var p: PlayerState = state.players[who]
	var ship: StackState = p.ship()
	if ship.moved or _need.is_empty():
		move = {"a": "espera"}
		return
	# Os mais fracos às vezes deixam o ano passar.
	if _dice.randf() < [0.3, 0.1, 0.0][level]:
		move = {"a": "espera"}
		return
	if ship.node != db.map.home:
		var n := Node_.new()
		for m in ship.modules:
			n.mods.append(m.tech_id)
		n.node = ship.node
		n.wet = ship.wet_pos
		n.water = p.water
		n.aboard = p.aboard.duplicate()
		n.fresh_op = not p.operation_done
		_open.append(n)
		return
	# Em casa: experimenta montar cada nave possível com várias cargas de água.
	var have: Array[String] = []
	for m in p.base().modules + ship.modules:
		have.append(m.tech_id)
	if not have.has("capsula_criogenica"):
		move = {"a": "lanca", "tech": "capsula_criogenica"} if p.hand.has("capsula_criogenica") else {"a": "espera"}
		return
	var pool: int = p.water + int(floor(Flight.fuel_mass(db, ship) + 0.0001))
	var tanks: Array = [[4, 6, 8], [3, 4, 6, 8, 12], [2, 3, 4, 5, 6, 8, 11, 14, 18, 22]][level]
	for load_: Array in LOADS.slice(0, [1, 2, LOADS.size()][level]):
		if not load_.all(func(id: String) -> bool: return have.has(id)):
			continue
		for t: int in tanks:
			if t > pool:
				continue
			var n := Node_.new()
			var dry := 0
			for id: String in load_:
				n.mods.append(id)
				dry += int(db.tech(id)["mass"])
			n.node = db.map.home
			if dry + t > db.strip.max_wet:
				continue
			n.wet = db.strip.pos_of_mass(float(dry + t))
			n.water = pool - t
			n.fresh_op = not p.operation_done
			n.first = {"mods": load_, "tanks": t}
			_open.append(n)
	if _open.is_empty():
		move = {"a": "espera"}


## Examina uma situação. Devolve true enquanto houver o que pensar.
func step() -> bool:
	if not move.is_empty():
		return false
	if _open.is_empty():
		if _next.is_empty() or _next[0].years >= DEPTH or float(_next[0].years) + 1.0 >= _best_score:
			move = {"a": "espera"} if _best == null else _best.first
			return false
		_open = _next
		_next = []
		_open.sort_custom(func(a: Node_, b: Node_) -> bool: return _promise(a) < _promise(b))
		_open.resize(mini(_open.size(), [6, 10, 22][level]))
		_seen.clear()
		return true
	_expand(_open.pop_front())
	return true


func _promise(n: Node_) -> float:
	return n.pen - 2.5 * n.aboard.size() - 0.03 * float(n.wet) + 0.3 * n.mods.size()


# ------------------------------------------------------------------ simulação
func _stack(n: Node_) -> StackState:
	var s := StackState.new()
	s.owner = who
	s.kind = "nave"
	s.node = n.node
	for id in n.mods:
		s.modules.append(ModuleState.new(id))
	s.wet_pos = n.wet
	return s


func _dig(n: Node_, s: StackState) -> bool:
	var gain: int = GameRules.yield_at(db, s, n.node)
	if gain < 1 or not n.fresh_op:
		return false
	var mass: float = db.strip.mass_at(float(n.wet))
	n.wet = db.strip.pos_of_mass(minf(float(db.strip.max_wet), mass + float(gain)))
	n.fresh_op = false
	var id: String = Race.target_of(db, state, n.node)
	if id != "" and _need.has(id) and not n.aboard.has(id):
		n.aboard.append(id)
	return true


func _expand(n: Node_) -> void:
	var s: StackState = _stack(n)
	var starts: Array = [[n, false]]
	var dug: Node_ = n.copy()
	if n.node != db.map.home and _dig(dug, s):
		starts.append([dug, true])
		var stay: Node_ = dug.copy()   # extrair e ficar mais um ano
		if stay.first.is_empty() or not stay.first.has("a"):
			stay.first = _merge(n.first, {"a": "extrai"})
		_push(stay)
	var dry: int = Flight.dry_mass(db, s)
	for pair: Array in starts:
		var from: Node_ = pair[0]
		var wets: Array[int] = [from.wet]
		for top: float in [16.0, 8.0, 7.0, 4.0]:   # mais leve, o motor empurra mais
			var pos: int = db.strip.pos_of_mass(top)
			if level > 0 and from.node != db.map.home and pos < from.wet and top > float(dry):
				wets.append(pos)
		for wet in wets:
			s.wet_pos = wet
			for e: int in Flight.thruster_indices(db, s):
				_fly_from(from, s, e, wet, pair[1])


func _merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var out: Dictionary = a.duplicate()
	out.merge(b, true)
	return out


func _fly_from(from: Node_, s: StackState, e: int, wet: int, dug: bool) -> void:
	var plan: Dictionary = Flight.plan(db, s, e, false)
	var net: int = int(plan["thrust"]["net"])
	var cost: int = int(db.rules.get("safety_cost", 4))
	var stops: Dictionary = plan["stops"]
	for dest: String in stops:
		var site: bool = db.map.is_site(dest)
		var kind: String = str(db.map.nodes[dest]["kind"])
		if site:
			if GameRules.yield_at(db, s, dest) < 1:
				continue
			# O fácil não pousa direto: para antes numa órbita, como quem aprende.
			if level == 0 and from.node == db.map.home:
				continue
		elif dest != db.map.home and not kind in ["orbita", "lagrange"]:
			continue
		for leg: Flight.Leg in Flight.choose(stops[dest]):
			var n: Node_ = from.copy()
			n.node = dest
			n.wet = wet - leg.spent()
			n.years = from.years + 1
			var pay: bool = level > 0 and leg.risks > 0 and n.water >= cost * leg.risks
			if pay:
				n.water -= cost * leg.risks
			else:
				n.pen += [0.1, 1.0, 1.2][level] * leg.risks
			if leg.rads > 0 and not Flight.at_radiation_risk(db, s, net, leg).is_empty():
				n.pen += 0.5 * leg.rads
			if not from.first.has("a"):
				n.first = _merge(from.first, {"a": "voa", "extrai": dug, "wet": wet, "motor": s.modules[e].tech_id,
					"dest": dest, "risks": leg.risks, "spent": leg.spent(), "margem": pay})
			if dest == db.map.home:
				if not n.aboard.is_empty():
					_finish(n)
				continue
			if site and _dig(n, _stack(n)):
				pass
			_push(n, true)


## Guarda a situação para o ano seguinte, se não houver outra igual e melhor.
func _push(n: Node_, counted: bool = false) -> void:
	if not counted:
		n.years += 1
	n.fresh_op = true
	if float(n.years) + n.pen >= _best_score:
		return
	var key: String = "%s|%s|%s" % [",".join(n.mods), n.node, ",".join(n.aboard)]
	var list: Array = _seen.get_or_add(key, [])
	for k: Node_ in list:
		if k.wet >= n.wet and k.pen <= n.pen and k.water >= n.water:
			return
	if list.size() >= 4:
		return
	list.append(n)
	_next.append(n)


func _finish(n: Node_) -> void:
	# Trazer mais de uma amostra na mesma viagem vale por outra viagem.
	var score: float = float(n.years) + n.pen - 2.0 * (n.aboard.size() - 1) - 0.004 * n.water
	if score < _best_score:
		_best_score = score
		_best = n


# ------------------------------------------------------------------ o que fazer depois de voar
## Operação do ano para fechar o turno: extrair, se servir; senão, renda.
static func closing_operation(p_db: ContentDB, p_state: GameState, p_who: int) -> String:
	var p: PlayerState = p_state.players[p_who]
	if p.operation_done:
		return ""
	var ship: StackState = p.ship()
	if ship.modules.is_empty() or not GameRules.check_extract(p_db, p_state, ship).ok:
		return "renda"
	var id: String = Race.target_of(p_db, p_state, ship.node)
	var wanted: bool = id != "" and not p.aboard.has(id) and not p.delivered.has(id)
	# Com a amostra a bordo, só enche o tanque até onde ainda consegue decolar.
	if wanted or Flight.fuel_mass(p_db, ship) < 6.0:
		return "extrai"
	return "renda"
