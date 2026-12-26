extends SceneTree
## Joga ao acaso pelas mesmas funções da interface e confere o que nunca pode acontecer.
## Uso: godot --headless --path . -s tests/auditoria.gd
## Só há perda de água por arredondamento quando ela já é fracionária (regra da régua).
var bad := {}
func note(k: String, info: String) -> void:
	if not bad.has(k): bad[k] = [0, info]
	bad[k][0] += 1
func techs(st: GameState) -> Array:
	var a: Array = []
	for p in st.players:
		a.append_array(p.hand)
		for s in p.stacks:
			for m in s.modules: a.append(m.tech_id)
	a.sort(); return a
func water(db, st) -> float:
	var t := 0.0
	for p in st.players:
		t += p.water
		for s in p.stacks:
			if s.kind != "base": t += Flight.fuel_mass(db, s)
	return t
func _init() -> void:
	var db := ContentDB.load_pack("res://content/packs/original")
	var r := RandomNumberGenerator.new(); r.seed = 7
	var acts := 0; var flights := 0; var lostships := 0; var digs := 0
	for game in 400:
		var st := GameRules.new_game(db, ["voo_livre", "corrida_marte"][game % 2], game)
		var rng := SeededRng.new(game)
		var all := techs(st)
		for k in 60:
			var p := st.players[0]; var ship := p.ship(); var base := p.base()
			var w0 := water(db, st); var a := r.randi_range(0, 9); var desc := ""; var expect := w0; var tol := 0.0001; var step_loss := 0.0 if is_equal_approx(w0, roundf(w0)) else 1.0
			match a:
				0:
					if GameRules.check_income(st).ok: GameRules.income(db, st); expect += 1; desc = "renda"
				1:
					if not p.hand.is_empty():
						var id: String = p.hand[r.randi() % p.hand.size()]
						if GameRules.check_boost(db, st, id).ok: GameRules.boost(db, st, id); expect -= float(db.tech(id)["mass"]); desc = "lanca"
				2, 3:
					var from := base if a == 2 else ship; var to := ship if a == 2 else base
					if not from.modules.is_empty():
						var i := r.randi() % from.modules.size()
						if GameRules.check_transfer(db, from, to, i).ok:
							desc = "%s %s (nave %d mod, agua %.3f)" % ["monta" if a == 2 else "tira", from.modules[i].tech_id, ship.modules.size(), Flight.fuel_mass(db, ship)]
							GameRules.transfer(db, st, from, to, i)
				4:
					if GameRules.check_load_fuel(db, st, ship, 1).ok:
						if ship.modules.is_empty(): note("abastece nave vazia", "")
						desc = "abastece"; GameRules.load_fuel(db, st, ship, 1)
				5:
					if GameRules.check_unload_fuel(db, st, ship, 1).ok: desc = "devolve (agua %.3f)" % Flight.fuel_mass(db, ship); GameRules.unload_fuel(db, st, ship, 1)
				6:
					GameRules.end_turn(db, st); desc = "ano"
				9:
					var g := GameRules.yield_at(db, ship, ship.node)
					if GameRules.check_extract(db, st, ship).ok:
						desc = "extrai"; digs += 1; expect += mini(g, int(floor(32.0 - Flight.wet_mass(db, ship) + 0.0001)))
						GameRules.extract(db, st, ship)
				7, 8:
					var en := Flight.thruster_indices(db, ship)
					if en.is_empty() or ship.moved: continue
					var e: int = en[r.randi() % en.size()]; var ab := r.randf() < .3
					var pl := Flight.plan(db, ship, e, ab)
					var keys: Array = pl["stops"].keys()
					if keys.is_empty(): continue
					var leg: Flight.Leg = Flight.choose(pl["stops"][keys[r.randi() % keys.size()]])[0]
					var safe := r.randf() < .5 and p.water >= 4 * leg.risks
					var wat := p.water
					var ev := Flight.fly(db, st, ship, e, ab, leg, rng, safe); flights += 1
					if ship.modules.is_empty(): lostships += 1
					if safe:
						for x in ev:
							if x["t"] == "perigo": note("margem ligada mas rolou o dado", "agua %d, riscos %d" % [wat, leg.risks])
					expect = -1.0
			acts += 1
			if expect >= 0.0 and desc != "":
				var w1 := water(db, st)
				if w1 < expect - (tol if step_loss == 0.0 else step_loss): note("agua some: " + desc.split(" ")[0], "%s: %.3f -> %.3f" % [desc, expect, w1])
				if w1 > expect + tol: note("agua surge: " + desc.split(" ")[0], "%s: %.3f -> %.3f" % [desc, expect, w1])
			if techs(st) != all: note("pecas nao batem", desc)
			if p.water < 0: note("agua negativa", desc)
			if Flight.fuel_steps(db, ship) < 0: note("combustivel negativo", desc)
			if Flight.wet_mass(db, ship) > 32.001: note("passa de 32", desc)
			if ship.modules.is_empty() and Flight.fuel_mass(db, ship) > 0.0: note("nave vazia com agua", "%s %.2f" % [desc, Flight.fuel_mass(db, ship)])
			if ship.modules.is_empty() and ship.node != base.node: note("nave vazia longe", desc)
			if Mission.lost(st) and not st.history.any(func(h): return h["t"] == "nave_perdida"): note("missao diz nave perdida sem perda", desc)
			var copy := GameState.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
			if JSON.stringify(copy.to_dict()) != JSON.stringify(st.to_dict()): note("salvar/carregar difere", desc)
	print("Auditoria: ações=", acts, " voos=", flights, " extrações=", digs, " naves perdidas=", lostships)
	for k: String in bad:
		print("FALHA ", k, " x", bad[k][0], " | ex.: ", bad[k][1])
	print("Auditoria sem falhas." if bad.is_empty() else "%d tipos de falha." % bad.size())
	quit(0 if bad.is_empty() else 1)
