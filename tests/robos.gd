extends SceneTree
## Partidas completas entre robôs: ninguém trava, ninguém trapaceia, e quem tem
## nível maior termina antes, na média.
## Uso: godot --headless --path . -s tests/robos.gd


func _init() -> void:
	var db := ContentDB.load_pack("res://content/packs/original")
	var bad := 0
	for goal: String in Race.goals(db):
		var years := [0.0, 0.0, 0.0]
		var wins := [0, 0, 0]
		var done := [0, 0, 0]
		var slow := 0.0
		var games := 12
		for g in games:
			var order: Array = [[0, 1, 2], [1, 2, 0], [2, 0, 1]][g % 3]
			var st: GameState = Race.new_match(db, {"goal": goal, "water": 24, "limit": 25, "players": order.map(func(l: int) -> Dictionary: return {"name": "R%d" % l, "kind": "robo", "level": l})}, g + 1)
			var rng := SeededRng.new(g + 1)
			var turns := 0
			while not st.over and turns < 100:
				var t0: int = Time.get_ticks_usec()
				Turn.play_bot(db, st, rng)
				slow = maxf(slow, (Time.get_ticks_usec() - t0) / 1000.0)
				turns += 1
				for p in st.players:
					if p.water < 0 or Flight.wet_mass(db, p.ship()) > 32.001:
						print("FALHA: água ou massa inválida")
						bad += 1
				var copy := GameState.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
				if JSON.stringify(copy.to_dict()) != JSON.stringify(st.to_dict()):
					print("FALHA: salvar e carregar difere")
					bad += 1
			if not st.over:
				print("FALHA: partida sem fim")
				bad += 1
			for i in Race.winners(st):
				wins[st.players[i].level] += 1
			for p in st.players:
				done[p.level] += 1 if p.finished > 0 else 0
				years[p.level] += p.finished if p.finished > 0 else st.year + 3
		print("%-10s vitórias fácil/normal/difícil %s | completaram %s | anos %.1f %.1f %.1f | turno mais lento %.0f ms" % [goal, wins, done, years[0] / games, years[1] / games, years[2] / games, slow])
		if years[2] > years[0]:
			print("FALHA: o difícil foi pior que o fácil em ", goal)
			bad += 1
	print("Robôs sem falhas." if bad == 0 else "%d falhas." % bad)
	quit(0 if bad == 0 else 1)
