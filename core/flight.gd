class_name Flight extends RefCounted
## Regras de voo: massa, empuxo líquido, busca das rotas possíveis num ano e
## execução do movimento. Funções puras sobre ContentDB + estado, sem cena.
##
## Resumo das regras (ver docs/REGRAS.md):
## - a nave voa uma vez por ano, com um propulsor escolhido para o voo todo;
## - empuxo líquido = base + pós-combustão + classe de peso + energia solar;
##   é o limite de queimas do ano e precisa superar a gravidade para pousar;
## - cada queima gasta "consumo" passos de combustível; pivô num cruzamento
##   de Hohmann custa 2 queimas; sem empuxo, só inércia.

const EPS := 0.0001


## Um ponto de uma rota: onde a nave está e o que já gastou para chegar ali.
class Leg extends RefCounted:
	var node: String = ""
	var edge_in: int = -1
	var burns: int = 0        # queimas pagas (contam no limite do ano)
	var bonus: int = 0        # queimas-bônus ainda guardadas
	var fuel: float = 0.0     # passos gastos; arredonda para cima no fim do voo
	var risks: int = 0        # rolagens de perigo no caminho
	var rads: int = 0         # cinturões de radiação no caminho
	var hops: int = 0
	var max_size: int = 0     # maior gravidade vencida com motor
	var prev: Leg = null
	var notes: Array[Dictionary] = []

	func spent() -> int:
		return int(ceil(fuel - 0.0001))

	func path() -> Array[Leg]:
		var out: Array[Leg] = []
		var cur: Leg = self
		while cur != null:
			out.push_front(cur)
			cur = cur.prev
		return out


# ------------------------------------------------------------------ massa
static func dry_mass(db: ContentDB, stack: StackState) -> int:
	var m: int = stack.cargo_tanks
	for mod in stack.modules:
		m += int(db.tech(mod.tech_id).get("mass", 0))
	return maxi(1, m)


static func wet_mass(db: ContentDB, stack: StackState) -> float:
	return db.strip.mass_at(float(stack.wet_pos))


static func fuel_steps(db: ContentDB, stack: StackState) -> int:
	return stack.wet_pos - db.strip.dry_pos(dry_mass(db, stack))


static func fuel_mass(db: ContentDB, stack: StackState) -> float:
	return maxf(0.0, wet_mass(db, stack) - float(dry_mass(db, stack)))


## Depois de mudar módulos ou carga: recoloca a massa úmida conservando a água a bordo.
static func rebalance(db: ContentDB, stack: StackState, fuel_tanks: float) -> void:
	var dry: int = dry_mass(db, stack)
	stack.wet_pos = maxi(db.strip.dry_pos(dry), db.strip.pos_of_mass(float(dry) + fuel_tanks))


# ------------------------------------------------------------------ empuxo
static func thruster_indices(db: ContentDB, stack: StackState) -> Array[int]:
	var out: Array[int] = []
	for i in stack.modules.size():
		if db.tech(stack.modules[i].tech_id).has("thruster"):
			out.append(i)
	return out


## Conta do empuxo líquido, linha a linha, para o propulsor escolhido.
static func thrust_report(db: ContentDB, stack: StackState, module_index: int, afterburn: bool) -> Dictionary:
	var verdict := Verdict.new()
	var supports: Array[int] = []
	var lines: Array = []
	var rep := {
		"ok": false, "verdict": verdict, "lines": lines, "net": 0, "base": 0,
		"consumption": 0.0, "afterburn_cost": 0, "fuel": fuel_steps(db, stack),
		"supports": supports, "solar": false, "weight_class": {},
	}
	if module_index < 0 or module_index >= stack.modules.size():
		verdict.add("sem_propulsor")
		return rep
	var tech: Dictionary = db.tech(stack.modules[module_index].tech_id)
	if not tech.has("thruster"):
		verdict.add("sem_propulsor")
		return rep
	var thr: Dictionary = tech["thruster"]
	var zone: int = int(db.map.nodes[stack.node]["solar"])
	var solar: bool = bool(thr.get("solar", false))
	var support_mod: int = 0
	for req: String in tech.get("requires", []):
		var best: int = -1
		var best_gain: int = -99
		for i in stack.modules.size():
			var t: Dictionary = db.tech(stack.modules[i].tech_id)
			if str(t.get("provides", "")) != req:
				continue
			var gain: int = int(t.get("thrust_mod", 0))
			if bool(t.get("solar", false)) and not solar:
				gain += zone
			if gain > best_gain:
				best_gain = gain
				best = i
		if best == -1:
			verdict.add("falta_suporte", {"tipo": Texts.support_name(req)})
			continue
		supports.append(best)
		var st: Dictionary = db.tech(stack.modules[best].tech_id)
		support_mod += int(st.get("thrust_mod", 0))
		if bool(st.get("solar", false)):
			solar = true
	if dry_mass(db, stack) > db.strip.max_dry:
		verdict.add("massa_seca_maxima", {"max": db.strip.max_dry, "tem": dry_mass(db, stack)})
	if not verdict.ok:
		return rep

	var base: int = int(thr["thrust"])
	var net: int = base
	var fuel: int = rep["fuel"]
	lines.append(["Empuxo de base", base])
	var ab_cost: int = int(thr.get("afterburn", 0))
	if afterburn and ab_cost > 0 and fuel >= ab_cost:
		net += 1
		fuel -= ab_cost
		rep["afterburn_cost"] = ab_cost
		lines.append(["Pós-combustão (%d passos)" % ab_cost, 1])
	var wc: Dictionary = db.strip.weight_class(db.strip.mass_at(float(stack.wet_pos - int(rep["afterburn_cost"]))))
	net += int(wc["thrust"])
	lines.append(["Classe de peso: %s" % wc["name"], int(wc["thrust"])])
	if solar:
		net += zone
		lines.append(["Energia solar nesta zona", zone])
	if support_mod != 0:
		net += support_mod
		lines.append(["Suportes", support_mod])
	rep["ok"] = true
	rep["net"] = net
	rep["base"] = base
	rep["fuel"] = fuel
	rep["consumption"] = float(thr.get("consumption", 0.0))
	rep["solar"] = solar
	rep["weight_class"] = wc
	return rep


# ------------------------------------------------------------------ busca
## Todas as paradas alcançáveis neste ano. Devolve {"thrust": conta, "stops": {nó: [Leg]}}.
## Com relaxed = true ignora limites (queimas, combustível, gravidade) para explicar recusas.
static func plan(db: ContentDB, stack: StackState, module_index: int, afterburn: bool, relaxed: bool = false) -> Dictionary:
	var rep: Dictionary = thrust_report(db, stack, module_index, afterburn)
	var stops: Dictionary = {}
	var out := {"thrust": rep, "stops": stops}
	if not rep["ok"]:
		return out
	var ctx := {
		"net": int(rep["net"]), "c": float(rep["consumption"]), "fuel": int(rep["fuel"]),
		"relaxed": relaxed, "pivot": int(db.rules.get("pivot_burns", 2)),
	}
	var start := Leg.new()
	start.node = stack.node
	var open: Array[Leg] = [start]
	var seen: Dictionary = {}
	while not open.is_empty():
		var cur: Leg = open.pop_front()
		for ex: Dictionary in db.map.exits.get(cur.node, []):
			var nxt: Leg = _advance(db, ctx, cur, ex)
			if nxt == null:
				continue
			if not _keep(seen, "%s|%d" % [nxt.node, nxt.edge_in], nxt, relaxed):
				continue
			if db.map.can_stop(nxt.node):
				if not stops.has(nxt.node):
					stops[nxt.node] = []
				stops[nxt.node].append(nxt)
			if not db.map.is_site(nxt.node):
				open.append(nxt)   # pousar encerra o movimento
	return out


static func _advance(db: ContentDB, ctx: Dictionary, cur: Leg, ex: Dictionary) -> Leg:
	var edge_i: int = int(ex["edge"])
	if edge_i == cur.edge_in:
		return null   # sem meia-volta no mesmo movimento
	var to: String = str(ex["to"])
	var walk: Leg = cur
	while walk != null:
		if walk.node == to:
			return null   # não repete espaço no mesmo movimento
		walk = walk.prev
	var g: MapGraph = db.map
	var e: Dictionary = g.edges[edge_i]
	var u: Dictionary = g.nodes[cur.node]
	var v: Dictionary = g.nodes[to]
	var relaxed: bool = ctx["relaxed"]
	var net: int = ctx["net"]
	var c: float = ctx["c"]

	var n := Leg.new()
	n.node = to
	n.edge_in = edge_i
	n.burns = cur.burns
	n.bonus = cur.bonus
	n.fuel = cur.fuel
	n.risks = cur.risks
	n.rads = cur.rads
	n.hops = cur.hops + 1
	n.max_size = cur.max_size
	n.prev = cur

	# Decolagem com motor: só no primeiro passo, saindo de um sítio.
	if cur.prev == null and str(u["kind"]) == "sitio":
		var size_u: int = int(u["site"]["size"])
		n.max_size = maxi(n.max_size, size_u)
		if not relaxed and net <= size_u:
			return null
		n.notes.append({"t": "decolagem", "sitio": u["name"]})

	# Queimas que aceitam bônus: pivô e espaço de queima comum.
	var need: int = 0
	if str(u["turn"]) == "pivo" and cur.edge_in != -1 and str(g.edges[cur.edge_in]["line"]) != str(e["line"]):
		need += int(ctx["pivot"])
		n.notes.append({"t": "pivo", "em": u["name"], "queimas": int(ctx["pivot"])})
	var lander: String = str(v["lander"])
	if int(v["burn"]) > 0 and lander == "":
		need += 1
		n.notes.append({"t": "queima", "em": v["name"]})
	if need > 0:
		var from_bonus: int = mini(n.bonus, need)
		n.bonus -= from_bonus
		n.burns += need - from_bonus
		n.fuel += float(need - from_bonus) * c
		if from_bonus > 0:
			n.notes.append({"t": "bonus_usado", "queimas": from_bonus})
	# Queima de pouso: sempre paga; a meia conta como uma queima e gasta metade.
	if lander != "":
		n.burns += 1
		n.fuel += c * (0.5 if lander == "meio" else 1.0)
		n.notes.append({"t": "queima_pouso", "meia": lander == "meio"})
	if not relaxed:
		if n.burns > cur.burns and n.burns > maxi(net, 0):
			return null
		if n.spent() > int(ctx["fuel"]):
			return null

	if str(v["kind"]) == "sitio":
		if bool(e["aerobrake"]):
			n.notes.append({"t": "pouso_aerofreio", "sitio": v["name"]})
		else:
			var size_v: int = int(v["site"]["size"])
			n.max_size = maxi(n.max_size, size_v)
			if not relaxed and net <= size_v:
				return null
			n.notes.append({"t": "pouso", "sitio": v["name"]})
	if str(v["hazard"]) != "":
		n.risks += 1
		n.notes.append({"t": "perigo", "em": v["name"]})
	if bool(v["radiation"]):
		n.rads += 1
		n.notes.append({"t": "radiacao", "em": v["name"]})
	if int(v["flyby"]) > 0:
		n.bonus += int(v["flyby"])
		n.notes.append({"t": "sobrevoo", "em": v["name"], "queimas": int(v["flyby"])})
	return n


## Guarda a rota se nenhuma outra, no mesmo espaço e vinda pelo mesmo trecho, for melhor em tudo.
static func _keep(seen: Dictionary, key: String, n: Leg, relaxed: bool) -> bool:
	if not seen.has(key):
		seen[key] = [n]
		return true
	var list: Array = seen[key]
	for k: Leg in list:
		if k.burns <= n.burns and k.fuel <= n.fuel + EPS and k.bonus >= n.bonus \
				and k.risks <= n.risks and k.rads <= n.rads \
				and (not relaxed or k.max_size <= n.max_size):
			return false
	list.append(n)
	return true


static func _less(a: Array, b: Array) -> bool:
	for i in a.size():
		if a[i] < b[i]:
			return true
		if a[i] > b[i]:
			return false
	return false


## Até duas rotas para um destino: a que gasta menos e, se for outra, a que arrisca menos.
static func choose(options: Array) -> Array[Leg]:
	var eco: Leg = null
	var safe: Leg = null
	for o: Leg in options:
		if eco == null or _less([o.spent(), o.risks + o.rads, o.burns, o.hops], [eco.spent(), eco.risks + eco.rads, eco.burns, eco.hops]):
			eco = o
		if safe == null or _less([o.risks, o.rads, o.spent(), o.hops], [safe.risks, safe.rads, safe.spent(), safe.hops]):
			safe = o
	var out: Array[Leg] = []
	if eco != null:
		out.append(eco)
	if safe != null and safe != eco and (safe.risks < eco.risks or safe.rads < eco.rads):
		out.append(safe)
	return out


## Peças que a radiação do caminho pode destruir: no pior dado (6) menos o empuxo.
static func at_radiation_risk(db: ContentDB, stack: StackState, net: int, leg: Leg) -> Array[String]:
	var out: Array[String] = []
	if leg.rads > 0:
		for m in stack.modules:
			if int(db.tech(m.tech_id).get("rad", 0)) < 6 - maxi(net, 0):
				out.append(db.tech_name(m.tech_id))
	return out


## Por que não dá para chegar ao destino neste ano. Veredito vazio = dá.
static func diagnose(db: ContentDB, stack: StackState, module_index: int, afterburn: bool, dest: String) -> Verdict:
	var verdict := Verdict.new()
	if stack.moved:
		return verdict.add("ja_moveu")
	var strict: Dictionary = plan(db, stack, module_index, afterburn)
	var rep: Dictionary = strict["thrust"]
	if not rep["ok"]:
		return rep["verdict"]
	if (strict["stops"] as Dictionary).has(dest):
		return verdict
	var loose: Dictionary = plan(db, stack, module_index, afterburn, true)
	var loose_stops: Dictionary = loose["stops"]
	if not loose_stops.has(dest):
		return verdict.add("sem_rota")
	var net: int = rep["net"]
	var fuel: int = rep["fuel"]
	var best: Leg = null
	for o: Leg in loose_stops[dest]:
		if best == null or _less([o.burns, o.spent(), o.max_size], [best.burns, best.spent(), best.max_size]):
			best = o
	if best.burns > maxi(net, 0):
		if net < 1:
			verdict.add("so_inercia", {"net": net, "precisa": best.burns})
		else:
			verdict.add("queimas_demais", {"precisa": best.burns, "limite": net})
	if best.spent() > fuel:
		verdict.add("combustivel_insuficiente", {"precisa": best.spent(), "tem": fuel, "falta": best.spent() - fuel})
	if best.max_size > 0 and net <= best.max_size:
		verdict.add("empuxo_abaixo_da_gravidade", {"tamanho": best.max_size, "net": net})
	if verdict.ok:
		verdict.add("rota_indisponivel")
	return verdict


# ------------------------------------------------------------------ execução
## Voa a rota escolhida, rolando os dados no caminho. Devolve os acontecimentos.
static func fly(db: ContentDB, state: GameState, stack: StackState, module_index: int, afterburn: bool,
		target: Leg, rng: SeededRng, use_safety: bool = false) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var player: PlayerState = state.players[stack.owner]
	var rep: Dictionary = thrust_report(db, stack, module_index, afterburn)
	var net: int = rep["net"]
	var needed: Array[ModuleState] = [stack.modules[module_index]]
	for i: int in rep["supports"]:
		needed.append(stack.modules[i])
	var dry_before: int = dry_mass(db, stack)
	var ab: int = rep["afterburn_cost"]
	if ab > 0:
		stack.wet_pos -= ab
		events.append({"t": "pos_combustao", "passos": ab})

	var lost: Array[ModuleState] = []
	var path: Array[Leg] = target.path()
	var reached: Leg = path[0]
	var destroyed: bool = false
	for i in range(1, path.size()):
		var leg: Leg = path[i]
		var v: Dictionary = db.map.nodes[leg.node]
		reached = leg
		for note: Dictionary in leg.notes:
			if str(note["t"]) != "perigo" and str(note["t"]) != "radiacao":
				events.append(note)
		if str(v["hazard"]) != "":
			if str(v["hazard"]) == "aerofreio":
				var burned: Array[String] = []
				for m in stack.modules:
					var flags: Array = db.tech(m.tech_id).get("flags", [])
					if not lost.has(m) and flags.has("queima_no_aerofreio"):
						lost.append(m)
						burned.append(db.tech_name(m.tech_id))
				if not burned.is_empty():
					events.append({"t": "vela_queimada", "perdidos": burned})
			var cost: int = int(db.rules.get("safety_cost", 4))
			if use_safety and player.water >= cost:
				player.water -= cost
				events.append({"t": "seguro", "em": v["name"], "custo": cost})
			else:
				var roll: int = rng.d6()
				var failed: bool = roll <= int(db.rules.get("hazard_fail_on", 1))
				events.append({"t": "perigo", "em": v["name"], "dado": roll, "falhou": failed})
				if failed:
					destroyed = true
					break
		if bool(v["radiation"]):
			var roll_r: int = rng.d6()
			var level: int = maxi(0, roll_r - maxi(net, 0))
			var names: Array[String] = []
			for m in stack.modules:
				if not lost.has(m) and int(db.tech(m.tech_id).get("rad", 0)) < level:
					lost.append(m)
					names.append(db.tech_name(m.tech_id))
			events.append({"t": "radiacao", "em": v["name"], "dado": roll_r, "nivel": level, "perdidos": names})
			var broken: bool = false
			for m in needed:
				if lost.has(m):
					broken = true
			if broken and i < path.size() - 1:
				events.append({"t": "parada_forcada", "em": v["name"]})
				break

	stack.moved = true
	if not destroyed:
		stack.wet_pos -= reached.spent()
		var tanks_left: float = maxf(0.0, db.strip.mass_at(float(stack.wet_pos)) - float(dry_before))
		for m in lost:
			stack.modules.erase(m)
			player.hand.append(m.tech_id)
		stack.node = reached.node
		if stack.modules.is_empty():
			destroyed = true
		else:
			rebalance(db, stack, tanks_left)
			events.append({"t": "chegada", "em": db.map.nodes[reached.node]["name"],
				"gasto": reached.spent() + ab, "resta": fuel_steps(db, stack)})
	if destroyed:
		# Perda total: as patentes voltam para a mão e a vaga de nave fica vazia na base.
		for m in stack.modules:
			player.hand.append(m.tech_id)
		stack.modules.clear()
		stack.cargo_tanks = 0
		stack.node = db.map.home
		rebalance(db, stack, 0.0)
		events.append({"t": "nave_perdida"})
	for ev in events:
		state.history.append(ev)
	state.rng_state = rng.state
	return events
