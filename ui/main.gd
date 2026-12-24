extends Node2D
## Protótipo de voo: mapa, painel da nave, rota em prévia e diário de bordo.
## A cena só mostra e pede; toda regra mora em core/.

const PACK_DIR := "res://content/packs/original"
const COL_WARN := "f6ad55"
const COL_OK := "7df9c4"
const SAVE_PATH := "user://ultraceu_voo_livre.json"

var db: ContentDB
var state: GameState
var rng: SeededRng
var map_view: MapView
var plan: Dictionary = {}
var options: Array[Flight.Leg] = []
var selected: String = ""

var hud: CanvasLayer
var lbl_top: Label
var lbl_hover: Label
var txt_ship: RichTextLabel
var txt_dest: RichTextLabel
var txt_log: RichTextLabel
var opt_thruster: OptionButton
var chk_afterburn: CheckBox
var chk_safety: CheckBox
var btn_income: Button
var btn_fly: Array[Button] = []
var list_ship: ItemList
var list_base: ItemList
var list_hand: ItemList


func _ready() -> void:
	RenderingServer.set_default_clear_color(MapView.COL_BG)
	db = ContentDB.load_pack(PACK_DIR)
	var seed_value: int = randi()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
	state = GameRules.new_game(db, "voo_livre", seed_value)
	rng = SeededRng.new(state.seed_value)
	map_view = MapView.new()
	map_view.db = db
	add_child(map_view)
	map_view.node_clicked.connect(_on_node_clicked)
	map_view.node_hovered.connect(_on_node_hovered)
	_build_hud()
	_log("Ano 1. A nave está na órbita baixa da Terra, sem combustível.")
	_log("Abasteça, escolha um destino destacado no mapa e voe.")
	_refresh()
	_apply_cli()


# ------------------------------------------------------------------ interface
func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	var left: VBoxContainer = _panel(Control.PRESET_LEFT_WIDE, 330.0)
	left.add_child(_label("ULTRACÉU", 24, Color.WHITE))
	left.add_child(_label("protótipo de voo 0.1 · pacote original", 11, Color("718096")))
	lbl_top = _label("", 14, Color.WHITE)
	left.add_child(lbl_top)
	var ops := HBoxContainer.new()
	btn_income = _button("Renda (+1 água)", _on_income)
	ops.add_child(btn_income)
	ops.add_child(_button("Encerrar ano", _on_end_year))
	left.add_child(ops)
	var files := HBoxContainer.new()
	files.add_child(_button("Salvar", _on_save))
	files.add_child(_button("Carregar", _on_load_game))
	left.add_child(files)
	left.add_child(HSeparator.new())

	left.add_child(_label("NAVE", 12, Color("a0aec0")))
	txt_ship = _rich(150.0)
	left.add_child(txt_ship)
	opt_thruster = OptionButton.new()
	opt_thruster.item_selected.connect(func(_i: int) -> void: _refresh())
	left.add_child(opt_thruster)
	chk_afterburn = _check("Pós-combustão (+1 de empuxo)")
	chk_afterburn.toggled.connect(func(_on: bool) -> void: _refresh())
	left.add_child(chk_afterburn)
	var fuel := HBoxContainer.new()
	fuel.add_child(_button("+1 tanque", _on_load))
	fuel.add_child(_button("−1 tanque", _on_unload))
	fuel.add_child(_button("Alijar 1 passo", _on_jettison))
	left.add_child(fuel)
	left.add_child(HSeparator.new())

	left.add_child(_label("MÓDULOS NA NAVE", 12, Color("a0aec0")))
	list_ship = _list()
	left.add_child(list_ship)
	left.add_child(_button("Passar para a base", _on_to_base))
	left.add_child(_label("NA BASE", 12, Color("a0aec0")))
	list_base = _list()
	left.add_child(list_base)
	left.add_child(_button("Passar para a nave", _on_to_ship))
	left.add_child(_label("PATENTES (NA MÃO)", 12, Color("a0aec0")))
	list_hand = _list()
	left.add_child(list_hand)
	left.add_child(_button("Lançar à base (operação)", _on_boost))

	var right: VBoxContainer = _panel(Control.PRESET_RIGHT_WIDE, 340.0)
	right.add_child(_label("DESTINO", 12, Color("a0aec0")))
	txt_dest = _rich(330.0)
	txt_dest.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(txt_dest)
	chk_safety = _check("Margem de segurança (%d de água por perigo)" % int(db.rules.get("safety_cost", 4)))
	right.add_child(chk_safety)
	for k in 2:
		var b: Button = _button("", _fly.bind(k))
		btn_fly.append(b)
		right.add_child(b)
	right.add_child(HSeparator.new())
	right.add_child(_label("DIÁRIO DE BORDO", 12, Color("a0aec0")))
	txt_log = _rich(220.0)
	txt_log.scroll_following = true
	right.add_child(txt_log)

	lbl_hover = _label("", 13, Color.WHITE)
	lbl_hover.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 14)
	lbl_hover.grow_horizontal = Control.GROW_DIRECTION_BOTH
	lbl_hover.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.add_child(lbl_hover)


func _panel(preset: Control.LayoutPreset, width: float) -> VBoxContainer:
	var box := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.065, 0.12, 0.95)
	style.border_color = Color("2d3b55")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(12)
	box.add_theme_stylebox_override("panel", style)
	box.custom_minimum_size = Vector2(width, 0)
	hud.add_child(box)
	box.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 12)
	if preset == Control.PRESET_RIGHT_WIDE:
		box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	box.add_child(v)
	return v


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(action)
	return b


func _check(text: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.add_theme_font_size_override("font_size", 13)
	return c


func _rich(height: float) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.custom_minimum_size = Vector2(0, height)
	r.add_theme_font_size_override("normal_font_size", 13)
	r.add_theme_font_size_override("bold_font_size", 13)
	return r


func _list() -> ItemList:
	var l := ItemList.new()
	l.custom_minimum_size = Vector2(0, 74)
	l.add_theme_font_size_override("font_size", 12)
	return l


# ------------------------------------------------------------------ estado → tela
func _player() -> PlayerState:
	return state.players[state.current]


func _ship() -> StackState:
	return _player().ship()


func _thruster_index() -> int:
	if opt_thruster.item_count == 0 or opt_thruster.selected < 0:
		return -1
	return opt_thruster.get_item_id(opt_thruster.selected)


func _num(x: float) -> String:
	if is_equal_approx(x, roundf(x)):
		return str(int(roundf(x)))
	return ("%.1f" % x).replace(".", ",")


func _signed(x: int) -> String:
	return ("+%d" % x) if x >= 0 else ("−%d" % -x)


func _refresh() -> void:
	var p: PlayerState = _player()
	var ship: StackState = _ship()
	var keep: int = _thruster_index()
	opt_thruster.clear()
	for i in Flight.thruster_indices(db, ship):
		var t: Dictionary = db.tech(ship.modules[i].tech_id)
		opt_thruster.add_item("%s  (%d · %s)" % [t["name"], int(t["thruster"]["thrust"]), _num(float(t["thruster"]["consumption"]))], i)
		if i == keep:
			opt_thruster.select(opt_thruster.item_count - 1)
	var idx: int = _thruster_index()

	plan = {}
	var reach: Dictionary = {}
	if idx >= 0 and not ship.moved:
		plan = Flight.plan(db, ship, idx, chk_afterburn.button_pressed)
		var stops: Dictionary = plan["stops"]
		for id: String in stops:
			var opts: Array[Flight.Leg] = Flight.choose(stops[id])
			if not opts.is_empty():
				reach[id] = opts[0]
	map_view.reach = reach
	map_view.ship_node = "" if ship.modules.is_empty() else ship.node
	map_view.base_node = p.base().node

	lbl_top.text = "Ano %d   ·   Água na base: %d   ·   Operação: %s" % [
		state.year, p.water, "usada" if p.operation_done else "livre"]
	btn_income.disabled = p.operation_done
	txt_ship.text = _ship_text(ship, idx)
	_fill(list_ship, ship.modules)
	_fill(list_base, p.base().modules)
	list_hand.clear()
	for tech_id in p.hand:
		list_hand.add_item("%s  (massa %d)" % [db.tech_name(tech_id), int(db.tech(tech_id).get("mass", 0))])
	_show_destination()


func _fill(list: ItemList, modules: Array[ModuleState]) -> void:
	list.clear()
	for m in modules:
		var t: Dictionary = db.tech(m.tech_id)
		list.add_item("%s  (massa %d · rad %d)" % [t["name"], int(t.get("mass", 0)), int(t.get("rad", 0))])


func _ship_text(ship: StackState, idx: int) -> String:
	if ship.modules.is_empty():
		return "A vaga de nave está vazia.\nPasse módulos da base para montar uma."
	var out: PackedStringArray = []
	out.append("[b]%s[/b]" % db.map.nodes[ship.node]["name"])
	var wet: float = Flight.wet_mass(db, ship)
	out.append("Massa seca %d · úmida %s · %s" % [Flight.dry_mass(db, ship), _num(wet), db.strip.weight_class(wet)["name"]])
	out.append("Combustível: [b]%d passos[/b] (%s tanques)" % [Flight.fuel_steps(db, ship), _num(Flight.fuel_mass(db, ship))])
	if idx < 0:
		out.append("[color=#%s]Sem propulsor: a nave não voa.[/color]" % COL_WARN)
		return "\n".join(out)
	var rep: Dictionary = Flight.thrust_report(db, ship, idx, chk_afterburn.button_pressed)
	if not rep["ok"]:
		out.append("[color=#%s]%s[/color]" % [COL_WARN, (rep["verdict"] as Verdict).text()])
		return "\n".join(out)
	for line: Array in rep["lines"]:
		out.append("  %s: %s" % [line[0], _signed(int(line[1]))])
	out.append("Empuxo líquido [b]%d[/b] · consumo [b]%s[/b] por queima" % [int(rep["net"]), _num(float(rep["consumption"]))])
	if ship.moved:
		out.append("[color=#%s]Já voou neste ano.[/color]" % COL_WARN)
	elif int(rep["net"]) < 1:
		out.append("[color=#%s]Abaixo de 1: só segue por inércia.[/color]" % COL_WARN)
	return "\n".join(out)


func _show_destination() -> void:
	options.clear()
	map_view.selected = selected
	map_view.route.clear()
	for b in btn_fly:
		b.visible = false
	if selected == "":
		txt_dest.text = "Clique num espaço do mapa.\n\nOs espaços com anel verde estão ao alcance neste ano; o número é o combustível gasto, em passos."
		map_view.queue_redraw()
		return
	var n: Dictionary = db.map.nodes[selected]
	var out: PackedStringArray = []
	out.append("[b]%s[/b]" % n["name"])
	out.append(Texts.kind(str(n["kind"])))
	if db.map.is_site(selected):
		var site: Dictionary = n["site"]
		out.append("Gravidade %d · classe %s · água %d" % [int(site["size"]), site["class"], int(site["water"])])
	out.append("Zona solar %s" % _signed(int(n["solar"])))
	var ship: StackState = _ship()
	var idx: int = _thruster_index()
	if selected == ship.node and not ship.modules.is_empty():
		out.append("\nA nave está aqui.")
	elif plan.has("stops") and (plan["stops"] as Dictionary).has(selected):
		options = Flight.choose(plan["stops"][selected])
		var names: Array[String] = ["Rota econômica", "Rota segura"]
		for k in options.size():
			out.append("")
			out.append(_route_text(names[k], options[k]))
			btn_fly[k].text = "Voar: %s (%d passos)" % [names[k].to_lower(), options[k].spent()]
			btn_fly[k].visible = true
		for leg in options[0].path():
			map_view.route.append(leg.node)
	elif idx < 0:
		out.append("\n[color=#%s]Monte uma nave com propulsor para ver as rotas.[/color]" % COL_WARN)
	else:
		var why: Verdict = Flight.diagnose(db, ship, idx, chk_afterburn.button_pressed, selected)
		out.append("\n[color=#%s][b]Fora de alcance neste ano[/b][/color]" % COL_WARN)
		for r in why.reasons:
			out.append("[color=#%s]• %s[/color]" % [COL_WARN, r.text()])
	txt_dest.text = "\n".join(out)
	map_view.queue_redraw()


func _route_text(title: String, leg: Flight.Leg) -> String:
	var rep: Dictionary = plan["thrust"]
	var out: PackedStringArray = []
	out.append("[color=#%s][b]%s[/b][/color]: %d passos, %d de %d queimas do ano" % [
		COL_OK, title, leg.spent(), leg.burns, maxi(int(rep["net"]), 0)])
	for step in leg.path():
		for note: Dictionary in step.notes:
			out.append("  • " + Texts.event(note))
	if leg.rads > 0:
		var weakest: int = 99
		for m in _ship().modules:
			weakest = mini(weakest, int(db.tech(m.tech_id).get("rad", 0)))
		var odds: int = clampi(6 - weakest - maxi(int(rep["net"]), 0), 0, 6)
		out.append("  Radiação: %s" % ("sem risco com este empuxo" if odds == 0 else "%d em 6 de perder módulo" % odds))
	if leg.risks > 0:
		out.append("  Perigo: %d rolagem(ns), 1 em 6 de perder a nave em cada" % leg.risks)
	return "\n".join(out)


func _log(text: String) -> void:
	txt_log.append_text(text + "\n")


func _say(events: Array[Dictionary]) -> void:
	for ev in events:
		_log(Texts.event(ev))


func _refuse(v: Verdict) -> void:
	_log("[color=#%s]%s[/color]" % [COL_WARN, v.text()])


# ------------------------------------------------------------------ ações
func _on_node_clicked(id: String) -> void:
	selected = id
	_show_destination()


func _on_node_hovered(id: String) -> void:
	lbl_hover.text = "" if id == "" else "%s — %s" % [db.map.nodes[id]["name"], Texts.kind(str(db.map.nodes[id]["kind"]))]


func _fly(which: int) -> void:
	if which >= options.size():
		return
	_say(Flight.fly(db, state, _ship(), _thruster_index(), chk_afterburn.button_pressed,
		options[which], rng, chk_safety.button_pressed))
	selected = ""
	_refresh()


func _on_income() -> void:
	var v: Verdict = GameRules.check_income(state)
	if v.ok:
		_say(GameRules.income(db, state))
	else:
		_refuse(v)
	_refresh()


func _on_end_year() -> void:
	_say(GameRules.end_turn(db, state))
	_refresh()


func _on_load() -> void:
	var v: Verdict = GameRules.check_load_fuel(db, state, _ship(), 1)
	if v.ok:
		_say(GameRules.load_fuel(db, state, _ship(), 1))
	else:
		_refuse(v)
	_refresh()


func _on_unload() -> void:
	var v: Verdict = GameRules.check_unload_fuel(db, state, _ship(), 1)
	if v.ok:
		_say(GameRules.unload_fuel(db, state, _ship(), 1))
	else:
		_refuse(v)
	_refresh()


func _on_jettison() -> void:
	var v: Verdict = GameRules.check_jettison(db, _ship(), 1)
	if v.ok:
		_say(GameRules.jettison(db, state, _ship(), 1))
	else:
		_refuse(v)
	_refresh()


func _move_module(list: ItemList, from: StackState, to: StackState) -> void:
	var picked: PackedInt32Array = list.get_selected_items()
	if picked.is_empty():
		_log("[color=#%s]Escolha um módulo na lista.[/color]" % COL_WARN)
		return
	var v: Verdict = GameRules.check_transfer(db, from, to, picked[0])
	if v.ok:
		_say(GameRules.transfer(db, state, from, to, picked[0]))
	else:
		_refuse(v)
	_refresh()


func _on_to_base() -> void:
	_move_module(list_ship, _ship(), _player().base())


func _on_to_ship() -> void:
	_move_module(list_base, _player().base(), _ship())


func _on_boost() -> void:
	var picked: PackedInt32Array = list_hand.get_selected_items()
	if picked.is_empty():
		_log("[color=#%s]Escolha uma patente na lista.[/color]" % COL_WARN)
		return
	var tech_id: String = _player().hand[picked[0]]
	var v: Verdict = GameRules.check_boost(db, state, tech_id)
	if v.ok:
		_say(GameRules.boost(db, state, tech_id))
	else:
		_refuse(v)
	_refresh()


func _on_save() -> void:
	state.rng_state = rng.state
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		_log("[color=#%s]Não consegui gravar a partida.[/color]" % COL_WARN)
		return
	f.store_string(JSON.stringify(state.to_dict()))
	_log("Partida salva (ano %d)." % state.year)


func _on_load_game() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH)) if FileAccess.file_exists(SAVE_PATH) else null
	if not (data is Dictionary):
		_log("[color=#%s]Não há partida salva.[/color]" % COL_WARN)
		return
	state = GameState.from_dict(data)
	rng = SeededRng.new(state.seed_value)
	if state.rng_state != 0:
		rng.state = state.rng_state
	selected = ""
	_log("Partida carregada: ano %d." % state.year)
	_refresh()


# ------------------------------------------------------------------ linha de comando
## Para capturas e demonstrações: godot --path . -- --fuel=3 --select=marte_orbita --shot=/tmp/a.png
func _apply_cli() -> void:
	var shot := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fuel="):
			GameRules.load_fuel(db, state, _ship(), int(arg.trim_prefix("--fuel=")))
		elif arg.begins_with("--select="):
			selected = arg.trim_prefix("--select=")
		elif arg.begins_with("--center="):
			map_view.center_on(arg.trim_prefix("--center="))
		elif arg.begins_with("--zoom="):
			var z: float = float(arg.trim_prefix("--zoom="))
			map_view.camera.zoom = Vector2(z, z)
		elif arg == "--fly":
			_refresh()
			_fly(0)
		elif arg == "--save":
			_on_save()
		elif arg == "--load":
			_on_load_game()
		elif arg.begins_with("--shot="):
			shot = arg.trim_prefix("--shot=")
	_refresh()
	if shot != "":
		for i in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
		get_tree().quit()
