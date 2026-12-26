class_name Game extends Node2D
## Controlador: guarda a partida, faz os pedidos às regras em core/ e avisa a
## interface (Hud, Hangar) e o mapa (MapView) quando algo muda.

const PACK_DIR := "res://content/packs/original"
const SAVE_PATH := "user://ultraceu.json"

var db: ContentDB
var state: GameState
var rng: SeededRng
var map_view: MapView
var hud: Hud
var hangar: Hangar
var plan: Dictionary = {}
var options: Array[Flight.Leg] = []
var selected: String = ""
var engine: int = -1             # módulo propulsor em uso
var afterburn := false
var scene: FlightScene
var show_flight := true          # cenas de voo ligadas
var busy := false                # uma cena está passando
var _engine_part: ModuleState    # a peça do motor em uso
var safety := false

var _layer: CanvasLayer
var _dpr := 0.0


func _ready() -> void:
	RenderingServer.set_default_clear_color(MapView.COL_BG)
	db = ContentDB.load_pack(PACK_DIR)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--dpr="):
			_dpr = float(arg.trim_prefix("--dpr="))
	_fit_screen()
	map_view = MapView.new()
	map_view.db = db
	add_child(map_view)
	map_view.node_clicked.connect(_on_node_clicked)
	_layer = CanvasLayer.new()
	add_child(_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Style.theme()
	_layer.add_child(root)
	hud = Hud.new()
	root.add_child(hud)
	hud.setup(self)
	hangar = Hangar.new()
	root.add_child(hangar)
	hangar.setup(self)
	scene = FlightScene.new()
	root.add_child(scene)
	get_window().size_changed.connect(_on_resized)
	_on_resized()
	map_view.go_to("corrida", false)

	var seed_value: int = randi()
	var scenario := "corrida_marte"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--scenario="):
			scenario = arg.trim_prefix("--scenario=")
	new_game(scenario, seed_value)
	_apply_cli()


# ------------------------------------------------------------------ tamanho da tela
## A interface é medida em pontos, como nos aplicativos: um botão de 48 pontos
## tem o mesmo tamanho físico em qualquer celular. Telas grandes ampliam tudo.
func _fit_screen() -> bool:
	var win: Window = get_window()
	var dpr: float = _dpr
	if dpr <= 0.0 and OS.has_feature("web"):
		dpr = float(JavaScriptBridge.eval("window.devicePixelRatio || 1", true))
	if dpr <= 0.0:
		dpr = 1.0
	var css: Vector2 = Vector2(win.size) / dpr
	var small: float = minf(css.x, css.y)
	var k: float = maxf(1.0, 360.0 / maxf(1.0, small)) if small < 620.0 else minf(1.0, 900.0 / small)
	var logical := Vector2i((css * k).round())
	if logical.x < 1 or logical.y < 1 or win.content_scale_size == logical:
		return false
	win.content_scale_size = logical
	return true


func _on_resized() -> void:
	_fit_screen()
	var area: Vector2 = get_viewport_rect().size
	var dense: float = float(get_window().size.x) / maxf(1.0, area.x)
	map_view.compact = minf(area.x, area.y) < 620.0
	map_view.set_density(dense)
	hud.arrange.call_deferred()
	hangar.arrange.call_deferred()


# ------------------------------------------------------------------ estado
static func num(x: float) -> String:
	if is_equal_approx(x, roundf(x)):
		return str(int(roundf(x)))
	return ("%.1f" % x).replace(".", ",")


func player() -> PlayerState:
	return state.players[state.current]


func ship() -> StackState:
	return player().ship()


func can_afterburn() -> bool:
	return engine >= 0 and int(db.tech(ship().modules[engine].tech_id)["thruster"].get("afterburn", 0)) > 0


func use_engine(module: int) -> void:
	engine = module
	_engine_part = ship().modules[module]
	hangar.explain_burns(-1, -1, 0.0, true)   # o aviso antigo valia para o outro motor
	refresh()


func new_game(scenario: String, seed_value: int) -> void:
	state = GameRules.new_game(db, scenario, seed_value)
	rng = SeededRng.new(seed_value)
	selected = ""
	safety = false
	hud.panel_kind = ""
	hud.clear_log()
	refresh()


func restart() -> void:
	new_game(state.scenario, randi())
	map_view.go_to("corrida")


func refresh() -> void:
	var s: StackState = ship()
	var engines: Array[int] = Flight.thruster_indices(db, s)
	if not engines.has(engine) or s.modules[engine] != _engine_part:
		engine = -1 if engines.is_empty() else engines[0]
		for i in engines:
			if s.modules[i] == _engine_part:
				engine = i
	_engine_part = null if engine < 0 else s.modules[engine]
	afterburn = afterburn and can_afterburn()
	plan = {}
	var reach: Dictionary = {}
	if engine >= 0 and not s.moved:
		plan = Flight.plan(db, s, engine, afterburn)
		var stops: Dictionary = plan["stops"]
		for id: String in stops:
			var opts: Array[Flight.Leg] = Flight.choose(stops[id])
			if not opts.is_empty():
				reach[id] = opts[0]
	options.clear()
	map_view.route.clear()
	if selected != "" and not (selected == s.node and not s.modules.is_empty()) and plan.has("stops") and (plan["stops"] as Dictionary).has(selected):
		options = Flight.choose(plan["stops"][selected])
		for step in options[0].path():
			map_view.route.append(step.node)
	map_view.reach = reach
	map_view.selected = selected
	map_view.ship_node = "" if s.modules.is_empty() else s.node
	map_view.base_node = player().base().node
	map_view.set_ship(s)
	Mission.advance(db, state, selected)
	hud.refresh()
	if hangar.visible:
		hangar.refresh()
	map_view.refresh()


# ------------------------------------------------------------------ ações
func _say(events: Array[Dictionary]) -> void:
	for ev in events:
		hud.toast(Texts.event(ev))


func _do(v: Verdict, action: Callable, quiet: bool = false) -> void:
	if v.ok:
		var events: Array[Dictionary] = action.call()
		if not quiet:
			_say(events)
	else:
		hud.toast(v.text(), true)
	refresh()


func toggle_hangar() -> void:
	hangar.visible = not hangar.visible
	map_view.paused = hangar.visible
	hud.visible = true
	if hangar.visible:
		hud.panel_kind = ""
		selected = ""
		hangar.modulate.a = 0.0
		create_tween().tween_property(hangar, "modulate:a", 1.0, 0.18)
	refresh()


func _on_node_clicked(id: String) -> void:
	if hangar.visible or busy:
		return
	selected = id
	if id == "":
		hud.panel_kind = ""
	refresh()


## O voo é resolvido na hora pelas regras; depois a tela conta o que aconteceu.
func fly(which: int) -> void:
	if which >= options.size() or busy:
		return
	var path: Array = options[which].path()
	safety = safety and player().water >= int(db.rules.get("safety_cost", 4)) * options[which].risks
	var ids: PackedStringArray = []
	for m in ship().modules:
		ids.append(m.tech_id)
	var before := {"ids": ids, "tanks": ShipModel.tanks_for(Flight.fuel_mass(db, ship())), "engine": ship().modules[engine].tech_id}
	var events: Array[Dictionary] = Flight.fly(db, state, ship(), engine, afterburn, options[which], rng, safety)
	selected = ""
	if show_flight:
		busy = true
		map_view.cinema = true
		hud.visible = false
		await _show_flight(path, events, before)
		busy = false
		map_view.cinema = false
		hud.visible = true
	_say(events)
	refresh()


## Último espaço que a nave alcançou: o destino, ou onde o voo terminou antes.
func _last_node(path: Array, events: Array[Dictionary]) -> String:
	var name_ := ""
	for ev in events:
		if str(ev["t"]) == "chegada" or str(ev["t"]) == "perigo" and bool(ev["falhou"]):
			name_ = str(ev["em"])
	for leg: Flight.Leg in path:
		if str(db.map.nodes[leg.node]["name"]) == name_ and leg.edge_in >= 0:
			return leg.node
	return (path[path.size() - 1] as Flight.Leg).node


func _show_flight(path: Array, events: Array[Dictionary], before: Dictionary) -> void:
	var kinds: Array = events.map(func(e: Dictionary) -> String: return str(e["t"]))
	var last: String = _last_node(path, events)
	var from: Dictionary = db.map.nodes[(path[0] as Flight.Leg).node]
	var to: Dictionary = db.map.nodes[last]
	var lost: bool = kinds.has("nave_perdida")
	scene.skip_all = false
	map_view.selected = ""
	map_view.route.clear()
	map_view.reach = {}
	if kinds.has("decolagem"):
		await _scene("decolagem", before, from, "Decolagem: %s" % from["name"])
	elif kinds.has("queima") and str(from["body"]) != "":
		await _scene("partida", before, from, "Partida: %s" % from["name"])
	if not scene.skip_all:
		map_view.sail(path, last, before["engine"])
		await map_view.arrived
	for leg: Flight.Leg in path:
		var n: Dictionary = db.map.nodes[leg.node]
		if str(n["hazard"]) == "aerofreio" and leg.edge_in >= 0:
			await _scene("aerofreio", before, n, "Aerofrenagem: %s" % map_view.body_name(str(n["body"]) if str(n["body"]) != "" else str(to["body"])))
			break
		if leg.node == last:
			break
	if lost:
		await _scene("perda", before, to, "Nave perdida")
	elif kinds.has("pouso") or kinds.has("pouso_aerofreio"):
		await _scene("pouso", before, to, "Pouso: %s" % to["name"], kinds.has("pouso"))


func _scene(kind: String, before: Dictionary, node: Dictionary, caption: String, powered: bool = true) -> void:
	map_view.paused = true
	await scene.play(kind, db, before["ids"], before["tanks"], before["engine"], {"body": node["body"], "node": node["id"]}, caption, powered)
	map_view.paused = false


func on_income() -> void:
	_do(GameRules.check_income(state), func() -> Array[Dictionary]: return GameRules.income(db, state))


func on_extract() -> void:
	_do(GameRules.check_extract(db, state, ship()), func() -> Array[Dictionary]: return GameRules.extract(db, state, ship()))
	if engine >= 0 and db.map.is_site(ship().node):
		var size: int = int(db.map.nodes[ship().node]["site"]["size"])
		if int(Flight.thrust_report(db, ship(), engine, afterburn)["net"]) <= size:
			hud.toast("Já está pesada demais para decolar daqui. Antes de partir, toque no destino e solte água.", true)


func on_end_year() -> void:
	_say(GameRules.end_turn(db, state))
	refresh()


# Abastecer não gera aviso: o medidor e a reserva de água já mostram.
func on_load() -> void:
	_do(GameRules.check_load_fuel(db, state, ship(), 1), func() -> Array[Dictionary]: return GameRules.load_fuel(db, state, ship(), 1), true)


func on_unload() -> void:
	_do(GameRules.check_unload_fuel(db, state, ship(), 1), func() -> Array[Dictionary]: return GameRules.unload_fuel(db, state, ship(), 1), true)


func on_lighten(steps: int) -> void:
	_do(GameRules.check_jettison(db, ship(), steps), func() -> Array[Dictionary]: return GameRules.jettison(db, state, ship(), steps), true)


func on_jettison() -> void:
	_do(GameRules.check_jettison(db, ship(), 1), func() -> Array[Dictionary]: return GameRules.jettison(db, state, ship(), 1))


## Trocar peças conserva a água, mas muda quantas queimas ela paga: o hangar diz isso.
func on_transfer(from: StackState, to: StackState, index: int) -> void:
	var before: int = burns_paid(engine)
	var motor: String = engine_name()
	_do(GameRules.check_transfer(db, from, to, index), func() -> Array[Dictionary]: return GameRules.transfer(db, state, from, to, index), true)
	hangar.explain_burns(before, burns_paid(engine), Flight.fuel_mass(db, ship()), motor == engine_name())


func engine_name() -> String:
	return "" if engine < 0 else db.tech_name(ship().modules[engine].tech_id)


## Queimas que a água a bordo paga com um motor; -1 se ele não funciona ou não gasta.
func burns_paid(module: int) -> int:
	if module < 0:
		return -1
	var rep: Dictionary = Flight.thrust_report(db, ship(), module, false)
	if not rep["ok"] or float(rep["consumption"]) <= 0.0:
		return -1
	return mini(int(floor(float(Flight.fuel_steps(db, ship())) / float(rep["consumption"]))), maxi(0, int(rep["net"])))


func on_boost(tech_id: String) -> void:
	_do(GameRules.check_boost(db, state, tech_id), func() -> Array[Dictionary]: return GameRules.boost(db, state, tech_id))
	if hangar.visible and state.players[state.current].hand.find(tech_id) < 0:
		hangar.tab = "base"
		hangar.refresh()


func on_mode() -> void:
	new_game("voo_livre" if state.scenario == "corrida_marte" else "corrida_marte", randi())


func on_save() -> void:
	state.rng_state = rng.state
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		hud.toast("Não consegui gravar a partida.", true)
		return
	f.store_string(JSON.stringify(state.to_dict()))
	hud.toast("Partida salva (ano %d)." % state.year)


func on_load_game() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH)) if FileAccess.file_exists(SAVE_PATH) else null
	if not (data is Dictionary):
		hud.toast("Não há partida salva.", true)
		return
	state = GameState.from_dict(data)
	if state.scenario == "":
		state.scenario = "voo_livre"
	rng = SeededRng.new(state.seed_value)
	if state.rng_state != 0:
		rng.state = state.rng_state
	selected = ""
	safety = false
	hud.panel_kind = ""
	hud.toast("Partida carregada: ano %d." % state.year)
	refresh()


# ------------------------------------------------------------------ linha de comando
## Para capturas: godot --path . -- --fuel=4 --select=marte_orbita --shot=/tmp/a.png
func _apply_cli() -> void:
	var shot := ""
	show_flight = not Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--shot="))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fuel="):
			GameRules.load_fuel(db, state, ship(), int(arg.trim_prefix("--fuel=")))
			refresh()
		elif arg.begins_with("--mount="):   # monta a nave para capturas de tela
			for id in arg.trim_prefix("--mount=").split(","):
				ship().modules.append(ModuleState.new(id))
			ship().wet_pos = db.strip.dry_pos(Flight.dry_mass(db, ship()))
			refresh()
		elif arg.begins_with("--select="):
			selected = arg.trim_prefix("--select=")
			refresh()
		elif arg.begins_with("--fly="):
			fly(int(arg.trim_prefix("--fly=")))
		elif arg == "--safety":
			safety = true
			refresh()
		elif arg == "--extract":
			on_extract()
		elif arg == "--end":
			on_end_year()
		elif arg.begins_with("--view="):
			map_view.go_to(arg.trim_prefix("--view="), false)
		elif arg == "--hangar":
			toggle_hangar()
		elif arg.begins_with("--cena="):   # --cena=tipo,espaço,segundos[,paraquedas]
			var c: PackedStringArray = arg.trim_prefix("--cena=").split(",")
			var ids: PackedStringArray = []
			for m in ship().modules:
				ids.append(m.tech_id)
			var n: Dictionary = db.map.nodes[c[1]]
			hud.visible = false
			map_view.paused = true
			scene.play(c[0], db, ids, ShipModel.tanks_for(Flight.fuel_mass(db, ship())), ship().modules[engine].tech_id, {"body": n["body"], "node": c[1]}, "%s: %s" % [c[0].capitalize(), n["name"]], c.size() < 4)
			get_tree().create_timer(float(c[2])).timeout.connect(func() -> void:
				scene.frozen = true
				scene._animate(float(c[2]))
				scene.modulate.a = 1.0)
		elif arg.begins_with("--voo="):   # --voo=segundos: congela a viagem no mapa
			var stop: float = float(arg.trim_prefix("--voo="))
			hud.visible = false
			map_view.sail(options[0].path(), selected, ship().modules[engine].tech_id)
			get_tree().create_timer(stop).timeout.connect(func() -> void: map_view.set_process(false))
		elif arg.begins_with("--panel="):
			hud.open(arg.trim_prefix("--panel="))
		elif arg.begins_with("--shot="):
			shot = arg.trim_prefix("--shot=")
	if shot != "":
		await get_tree().create_timer(4.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
		get_tree().quit()
