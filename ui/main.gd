extends Node2D
## Cena principal: mapa, missão guiada, painel da nave, destino e hangar.
## A cena só mostra e pede; toda regra mora em core/.

const PACK_DIR := "res://content/packs/original"
const SAVE_PATH := "user://ultraceu.json"
const COL_WARN := "f6ad55"
const DIM := Color("8a99b3")
const TYPE_COLORS := {
	"tripulacao": Color("63b3ed"), "propulsor": Color("f6ad55"),
	"gerador": Color("68d391"), "carga": Color("a0aec0"),
}
const TYPE_NAMES := {"tripulacao": "TRIPULAÇÃO", "propulsor": "PROPULSOR", "gerador": "GERADOR", "carga": "CARGA"}

var db: ContentDB
var state: GameState
var rng: SeededRng
var map_view: MapView
var plan: Dictionary = {}
var options: Array[Flight.Leg] = []
var selected: String = ""
var show_math: bool = false

var hud: CanvasLayer
var lbl_status: Label
var lbl_hover: Label
var mission_card: PanelContainer
var lbl_mission: Label
var lbl_step_title: Label
var txt_step: RichTextLabel
var lbl_ship: Label
var fuel_bar: ProgressBar
var txt_ship: RichTextLabel
var opt_thruster: OptionButton
var chk_afterburn: CheckBox
var dest_card: PanelContainer
var txt_dest: RichTextLabel
var chk_safety: CheckBox
var txt_log: RichTextLabel
var hangar: PanelContainer
var hangar_ship: ShipModel
var hangar_cam: Camera3D
var hangar_view: SubViewport
var lbl_hangar: RichTextLabel
var hangar_cols: Array[VBoxContainer] = []
var btns: Dictionary = {}


func _ready() -> void:
	RenderingServer.set_default_clear_color(MapView.COL_BG)
	db = ContentDB.load_pack(PACK_DIR)
	map_view = MapView.new()
	map_view.db = db
	add_child(map_view)
	map_view.node_clicked.connect(_on_node_clicked)
	map_view.node_hovered.connect(_on_node_hovered)
	_build_hud()
	var seed_value: int = randi()
	var scenario := "corrida_marte"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--scenario="):
			scenario = arg.trim_prefix("--scenario=")
	_new_game(scenario, seed_value)
	_apply_cli()


func _new_game(scenario: String, seed_value: int) -> void:
	state = GameRules.new_game(db, scenario, seed_value)
	rng = SeededRng.new(seed_value)
	selected = ""
	txt_log.clear()
	_log("Ano 1. Nave na órbita baixa da Terra.")
	(btns["mode"] as Button).text = "Ir para o voo livre" if scenario == "corrida_marte" else "Ir para a Corrida a Marte"
	_refresh()


# ------------------------------------------------------------------ montagem da interface
func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)

	var top: PanelContainer = _card()
	hud.add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 10)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	top.add_child(bar)
	bar.add_child(_label("ULTRACÉU", 20, Color.WHITE))
	lbl_status = _label("", 16, Color("faf089"))
	bar.add_child(lbl_status)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(gap)
	_bar_button(bar, "hangar", "Hangar", _toggle_hangar)
	_bar_button(bar, "income", "Renda +1 água", _on_income)
	_bar_button(bar, "end", "Encerrar ano", _on_end_year)
	_bar_button(bar, "save", "Salvar", _on_save)
	_bar_button(bar, "load", "Carregar", _on_load_game)
	_bar_button(bar, "restart", "Recomeçar", func() -> void: _new_game(state.scenario, randi()))
	_bar_button(bar, "mode", "", _on_mode)

	var left := _column(Control.PRESET_LEFT_WIDE, 10.0, 370.0)
	mission_card = _card()
	left.add_child(mission_card)
	var mv := _vbox(mission_card)
	lbl_mission = _label("", 12, DIM)
	mv.add_child(lbl_mission)
	lbl_step_title = _label("", 22, Color.WHITE)
	mv.add_child(lbl_step_title)
	txt_step = _rich(15)
	mv.add_child(txt_step)

	var ship_card: PanelContainer = _card()
	left.add_child(ship_card)
	var sv := _vbox(ship_card)
	lbl_ship = _label("", 12, DIM)
	sv.add_child(lbl_ship)
	fuel_bar = ProgressBar.new()
	fuel_bar.show_percentage = false
	fuel_bar.max_value = 45
	fuel_bar.custom_minimum_size = Vector2(0, 14)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("63b3ed")
	fill.set_corner_radius_all(4)
	fuel_bar.add_theme_stylebox_override("fill", fill)
	sv.add_child(fuel_bar)
	txt_ship = _rich(14)
	sv.add_child(txt_ship)
	var fuel := HBoxContainer.new()
	sv.add_child(fuel)
	btns["fuel"] = _button("+1 tanque", _on_load)
	fuel.add_child(btns["fuel"])
	fuel.add_child(_button("−1 tanque", _on_unload))
	fuel.add_child(_button("Alijar 1", _on_jettison))
	opt_thruster = OptionButton.new()
	opt_thruster.add_theme_font_size_override("font_size", 13)
	opt_thruster.item_selected.connect(func(_i: int) -> void: _refresh())
	sv.add_child(opt_thruster)
	chk_afterburn = _check("Pós-combustão: +1 de empuxo")
	chk_afterburn.toggled.connect(func(_on: bool) -> void: _refresh())
	sv.add_child(chk_afterburn)
	var math := _button("Ver a conta do empuxo", _toggle_math)
	math.flat = true
	sv.add_child(math)

	var right := _column(Control.PRESET_RIGHT_WIDE, -370.0, -10.0)
	dest_card = _card()
	right.add_child(dest_card)
	var dv := _vbox(dest_card)
	txt_dest = _rich(14)
	dv.add_child(txt_dest)
	chk_safety = _check("Margem de segurança (%d de água por perigo)" % int(db.rules.get("safety_cost", 4)))
	dv.add_child(chk_safety)
	for k in 2:
		var fly_button: Button = _button("", _fly.bind(k))
		fly_button.custom_minimum_size = Vector2(0, 54)
		btns["fly%d" % k] = fly_button
		dv.add_child(fly_button)

	var log_card: PanelContainer = _card()
	log_card.custom_minimum_size = Vector2(360, 150)
	hud.add_child(log_card)
	log_card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 10)
	log_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	log_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var lv := _vbox(log_card)
	lv.add_child(_label("DIÁRIO DE BORDO", 12, DIM))
	txt_log = RichTextLabel.new()
	txt_log.bbcode_enabled = true
	txt_log.scroll_following = true
	txt_log.custom_minimum_size = Vector2(0, 110)
	txt_log.add_theme_font_size_override("normal_font_size", 12)
	lv.add_child(txt_log)

	var views := HBoxContainer.new()
	views.add_theme_constant_override("separation", 6)
	hud.add_child(views)
	for v: Array in [["sistema", "Sistema"], ["corrida", "Terra e Marte"], ["terra", "Terra"], ["marte", "Marte"], ["venus", "Vênus"], ["cinturao", "Cinturão"]]:
		views.add_child(_button(str(v[1]), map_view.go_to.bind(str(v[0]))))
	views.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 12)
	views.grow_horizontal = Control.GROW_DIRECTION_BOTH

	lbl_hover = _label("", 14, Color.WHITE)
	lbl_hover.add_theme_constant_override("outline_size", 6)
	lbl_hover.add_theme_color_override("font_outline_color", MapView.COL_BG)
	hud.add_child(lbl_hover)
	lbl_hover.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 54)
	lbl_hover.grow_horizontal = Control.GROW_DIRECTION_BOTH
	lbl_hover.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_build_hangar()


func _build_hangar() -> void:
	hangar = _card()
	hangar.visible = false
	(hangar.get_theme_stylebox("panel") as StyleBoxFlat).bg_color.a = 1.0
	hangar.custom_minimum_size = Vector2(1240, 800)
	hud.add_child(hangar)
	hangar.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	var v := _vbox(hangar)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := _label("HANGAR · monte a nave com as peças da base; lance patentes para ter mais peças", 15, Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := _button("Fechar", _toggle_hangar)
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	head.add_child(close)
	_build_preview(v)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	v.add_child(cols)
	for col_name: String in ["NA NAVE", "NA BASE, em órbita da Terra", "PATENTES, ainda no papel"]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(col)
		col.add_child(_label(col_name, 12, DIM))
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		col.add_child(scroll)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 8)
		scroll.add_child(list)
		hangar_cols.append(list)


## Vitrine do hangar: a nave montada, girando, ao lado do resumo dela.
func _build_preview(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	var box := SubViewportContainer.new()
	box.stretch = true
	box.custom_minimum_size = Vector2(0, 270)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(box)
	hangar_view = ShipModel.studio(false)
	box.add_child(hangar_view)
	hangar_cam = hangar_view.get_node("Camera")
	hangar_ship = ShipModel.new()
	hangar_ship.rotation = Vector3(0.0, -0.75, 0.0)
	hangar_view.add_child(hangar_ship)
	lbl_hangar = _rich(14)
	lbl_hangar.custom_minimum_size = Vector2(330, 0)
	lbl_hangar.size_flags_horizontal = Control.SIZE_SHRINK_END
	lbl_hangar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl_hangar)


func _process(delta: float) -> void:
	if hangar.visible:
		hangar_ship.rotate_y(delta * 0.35)


func _show_preview(ship: StackState) -> void:
	hangar_ship.show_ship(db, ship)
	hangar_ship.visible = not ship.modules.is_empty()
	hangar_ship.frame(hangar_cam, 3.0)
	if ship.modules.is_empty():
		lbl_hangar.text = "[b]Nave vazia[/b]\nEscolha um propulsor da coluna do meio e aperte [b]Pôr na nave[/b]."
		return
	var out: PackedStringArray = ["[font_size=18][b]Sua nave[/b][/font_size]"]
	out.append("Massa seca [b]%d[/b] · com água [b]%s[/b]" % [Flight.dry_mass(db, ship), _num(snappedf(Flight.wet_mass(db, ship), 0.1))])
	var engines: Array[int] = []
	engines.assign(Flight.thruster_indices(db, ship))
	if engines.is_empty():
		out.append("[color=#%s]Falta um propulsor.[/color]" % COL_WARN)
	for i in engines:
		var tech_name: String = str(db.tech(ship.modules[i].tech_id)["name"])
		var rep: Dictionary = Flight.thrust_report(db, ship, i, false)
		if not rep["ok"]:
			out.append("[color=#%s]%s: %s[/color]" % [COL_WARN, tech_name, (rep["verdict"] as Verdict).text()])
		elif int(rep["net"]) < 1:
			out.append("[color=#%s]%s: empuxo %d, fraco demais para esta massa.[/color]" % [COL_WARN, tech_name, int(rep["net"])])
		else:
			out.append("[color=#68d391]%s: pronto, empuxo %d.[/color]" % [tech_name, int(rep["net"])])
	lbl_hangar.text = "\n".join(out)


func _card() -> PanelContainer:
	var box := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.065, 0.12, 0.94)
	style.border_color = Color("2d3b55")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(12)
	box.add_theme_stylebox_override("panel", style)
	return box


func _column(preset: Control.LayoutPreset, left: float, right: float) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 10)
	hud.add_child(col)
	col.set_anchors_preset(preset)
	col.offset_left = left
	col.offset_right = right
	col.offset_top = 70
	col.offset_bottom = -180
	return col


func _vbox(parent: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	parent.add_child(v)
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
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(action)
	return b


func _bar_button(bar: HBoxContainer, key: String, text: String, action: Callable) -> void:
	var b := _button(text, action)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	btns[key] = b
	bar.add_child(b)


func _check(text: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.add_theme_font_size_override("font_size", 13)
	return c


func _rich(size: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.custom_minimum_size = Vector2(330, 0)
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	return r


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


func _toggle_math() -> void:
	show_math = not show_math
	_refresh()


func _refresh() -> void:
	var p: PlayerState = _player()
	var ship: StackState = _ship()
	var keep: int = _thruster_index()
	opt_thruster.clear()
	for i in Flight.thruster_indices(db, ship):
		var t: Dictionary = db.tech(ship.modules[i].tech_id)
		opt_thruster.add_item("Motor: %s" % t["name"], i)
		if i == keep:
			opt_thruster.select(opt_thruster.item_count - 1)
	var idx: int = _thruster_index()
	opt_thruster.visible = opt_thruster.item_count > 1
	chk_afterburn.visible = idx >= 0 and int(db.tech(ship.modules[idx].tech_id)["thruster"].get("afterburn", 0)) > 0
	if not chk_afterburn.visible:
		chk_afterburn.set_pressed_no_signal(false)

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
	map_view.set_ship(ship)
	map_view.refresh()

	lbl_status.text = "Ano %d      Água %d" % [state.year, p.water]
	(btns["income"] as Button).disabled = p.operation_done
	_show_ship(ship, idx)
	_show_destination()
	_show_mission()
	if hangar.visible:
		_fill_hangar()


func _show_ship(ship: StackState, idx: int) -> void:
	if ship.modules.is_empty():
		lbl_ship.text = "NAVE"
		fuel_bar.value = 0
		txt_ship.text = "Não há nave montada. Abra o [b]Hangar[/b] e passe um propulsor da base para a nave."
		return
	lbl_ship.text = "NAVE · %s" % str(db.map.nodes[ship.node]["name"]).to_upper()
	var steps: int = Flight.fuel_steps(db, ship)
	fuel_bar.value = steps
	if idx < 0:
		txt_ship.text = "[color=#%s]Sem propulsor: a nave não voa. Abra o Hangar.[/color]" % COL_WARN
		return
	var rep: Dictionary = Flight.thrust_report(db, ship, idx, chk_afterburn.button_pressed)
	if not rep["ok"]:
		txt_ship.text = "[color=#%s]%s[/color]" % [COL_WARN, (rep["verdict"] as Verdict).text()]
		return
	var c: float = float(rep["consumption"])
	var net: int = int(rep["net"])
	var burns: String = "quantas o empuxo deixar" if c <= 0.0 else str(mini(maxi(net, 0), int(floor(float(steps) / c))))
	var out: PackedStringArray = []
	out.append("Combustível: [b]%d passos[/b], o bastante para [b]%s queima(s)[/b]" % [steps, burns])
	out.append("Empuxo [b]%d[/b] · cada queima gasta [b]%s[/b] passo(s)" % [net, _num(c)])
	if show_math:
		out.append("[color=#8a99b3]Massa seca %d, úmida %s." % [Flight.dry_mass(db, ship), _num(Flight.wet_mass(db, ship))])
		for line: Array in rep["lines"]:
			out.append("%s: %s" % [line[0], _signed(int(line[1]))])
		out.append("O empuxo limita as queimas do ano e precisa superar a gravidade do sítio para pousar com motor.[/color]")
	if ship.moved:
		out.append("[color=#%s]Já voou neste ano. Aperte Encerrar ano.[/color]" % COL_WARN)
	elif net < 1:
		out.append("[color=#%s]Empuxo abaixo de 1: só segue por inércia.[/color]" % COL_WARN)
	txt_ship.text = "\n".join(out)


func _show_mission() -> void:
	Mission.advance(db, state, selected)
	var m: Dictionary = Mission.data(db, state.scenario)
	var list: Array = m.get("steps", [])
	mission_card.visible = not list.is_empty()
	map_view.hint_node = ""
	for key: String in btns:
		(btns[key] as Button).remove_theme_color_override("font_color")
	if list.is_empty():
		map_view.refresh()
		return
	if Mission.lost(state) and state.mission_step < list.size():
		lbl_mission.text = "MISSÃO · %s" % str(m["title"]).to_upper()
		lbl_step_title.text = "Nave perdida"
		txt_step.text = str(m.get("lost", ""))
		_hint_button("restart")
	elif state.mission_step >= list.size():
		lbl_mission.text = "MISSÃO CUMPRIDA EM %d ANO(S)" % state.year
		lbl_step_title.text = "Marte!"
		txt_step.text = str(m.get("win", ""))
	else:
		var step: Dictionary = list[state.mission_step]
		lbl_mission.text = "MISSÃO · %s · PASSO %d DE %d" % [str(m["title"]).to_upper(), state.mission_step + 1, list.size()]
		lbl_step_title.text = str(step["title"])
		txt_step.text = "%s\n\n[color=#8a99b3]%s[/color]" % [step["text"], step.get("why", "")]
		map_view.hint_node = str(step.get("hint_node", ""))
		var key: String = str(step.get("hint_button", ""))
		if key == "fly1" and options.size() < 2:
			key = "fly0"
		_hint_button(key)
	map_view.refresh()


func _hint_button(key: String) -> void:
	if btns.has(key):
		(btns[key] as Button).add_theme_color_override("font_color", Color("faf089"))


func _show_destination() -> void:
	options.clear()
	map_view.selected = selected
	map_view.route.clear()
	for k in 2:
		(btns["fly%d" % k] as Button).visible = false
	dest_card.visible = selected != ""
	chk_safety.visible = false
	if selected == "":
		map_view.refresh()
		return
	var n: Dictionary = db.map.nodes[selected]
	var out: PackedStringArray = []
	out.append("[font_size=19][b]%s[/b][/font_size]" % n["name"])
	out.append("[color=#8a99b3]%s[/color]" % Texts.kind(str(n["kind"])))
	if db.map.is_site(selected):
		var site: Dictionary = n["site"]
		out.append("Gravidade [b]%d[/b] · %s · água %d" % [int(site["size"]), site["class"], int(site["water"])])
	var ship: StackState = _ship()
	var idx: int = _thruster_index()
	if selected == ship.node and not ship.modules.is_empty():
		out.append("\nA nave está aqui.")
	elif plan.has("stops") and (plan["stops"] as Dictionary).has(selected):
		options = Flight.choose(plan["stops"][selected])
		var names: Array[String] = ["Rota econômica", "Rota segura"]
		if options.size() == 1:
			names[0] = "Voar"
		for k in options.size():
			var leg: Flight.Leg = options[k]
			var risk: String = "sem dado de perigo" if leg.risks == 0 else "%d dado(s) de perigo" % leg.risks
			var b: Button = btns["fly%d" % k]
			b.text = "%s\n%d passos · %d queima(s) · %s" % [names[k], leg.spent(), leg.burns, risk]
			b.visible = true
			chk_safety.visible = chk_safety.visible or leg.risks > 0
		out.append("")
		for step in options[0].path():
			map_view.route.append(step.node)
			for note: Dictionary in step.notes:
				out.append("[color=#8a99b3]• %s[/color]" % Texts.event(note))
	elif idx < 0:
		out.append("\n[color=#%s]Monte uma nave com propulsor para ver as rotas.[/color]" % COL_WARN)
	else:
		var why: Verdict = Flight.diagnose(db, ship, idx, chk_afterburn.button_pressed, selected)
		out.append("\n[color=#%s][b]Fora de alcance neste ano[/b][/color]" % COL_WARN)
		for r in why.reasons:
			out.append("[color=#%s]%s[/color]" % [COL_WARN, r.text()])
	txt_dest.text = "\n".join(out)
	map_view.refresh()


# ------------------------------------------------------------------ hangar
func _toggle_hangar() -> void:
	hangar.visible = not hangar.visible
	map_view.paused = hangar.visible
	if hangar.visible:
		_fill_hangar()


func _fill_hangar() -> void:
	for col in hangar_cols:
		for child in col.get_children():
			child.queue_free()
	var p: PlayerState = _player()
	var ship: StackState = _ship()
	var base: StackState = p.base()
	var together: bool = ship.node == base.node
	_show_preview(ship)
	for i in ship.modules.size():
		hangar_cols[0].add_child(_tech_card(ship.modules[i].tech_id, "Tirar da nave" if together else "", _on_transfer.bind(ship, base, i)))
	for i in base.modules.size():
		hangar_cols[1].add_child(_tech_card(base.modules[i].tech_id, "Pôr na nave" if together else "", _on_transfer.bind(base, ship, i)))
	for tech_id in p.hand:
		var cost: int = int(db.tech(tech_id).get("mass", 0))
		var action: String = "Operação do ano já usada" if p.operation_done else "Lançar à base · %d de água" % cost
		hangar_cols[2].add_child(_tech_card(tech_id, action, _on_boost.bind(tech_id)))
	if not together:
		hangar_cols[0].add_child(_label("A nave está longe da base: não dá para trocar peças.", 12, Color("f6ad55")))


## Cartão de uma tecnologia: tipo, nome, números e o botão da ação possível.
func _tech_card(tech_id: String, action: String, on_press: Callable) -> PanelContainer:
	var t: Dictionary = db.tech(tech_id)
	var kind: String = str(t.get("type", "carga"))
	var color: Color = TYPE_COLORS.get(kind, Color.GRAY)
	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.11, 0.19)
	style.border_color = color
	style.border_width_left = 5
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	style.content_margin_left = 14
	card.add_theme_stylebox_override("panel", style)
	var v := _vbox(card)
	var art_path := "res://assets/cartas/%s.png" % tech_id
	if ResourceLoader.exists(art_path):
		var art := TextureRect.new()
		art.texture = load(art_path)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.custom_minimum_size = Vector2(0, 110)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(art)
	v.add_child(_label(str(TYPE_NAMES.get(kind, kind)), 11, color))
	v.add_child(_label(str(t["name"]), 16, Color.WHITE))
	var stats: PackedStringArray = []
	if t.has("thruster"):
		var thr: Dictionary = t["thruster"]
		stats.append("Empuxo %d" % int(thr["thrust"]))
		stats.append("Consumo %s" % _num(float(thr["consumption"])))
	stats.append("Massa %d" % int(t.get("mass", 0)))
	stats.append("Radiação %d" % int(t.get("rad", 0)))
	v.add_child(_label("  ·  ".join(stats), 13, Color("faf089")))
	var needs: PackedStringArray = []
	for req: String in t.get("requires", []):
		needs.append("Precisa de %s na nave." % Texts.support_name(req))
	if t.has("provides"):
		needs.append("Serve de %s." % t["provides"])
	if not needs.is_empty():
		v.add_child(_label(" ".join(needs), 12, Color("68d391")))
	var text := _label(str(t.get("text", "")), 12, DIM)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(300, 0)
	v.add_child(text)
	if action != "":
		var b := _button(action, on_press)
		b.disabled = action.begins_with("Operação")
		v.add_child(b)
	return card


# ------------------------------------------------------------------ ações
func _log(text: String) -> void:
	txt_log.append_text(text + "\n")


func _say(events: Array[Dictionary]) -> void:
	for ev in events:
		_log(Texts.event(ev))


func _do(v: Verdict, action: Callable) -> void:
	if v.ok:
		var events: Array[Dictionary] = action.call()
		_say(events)
	else:
		_log("[color=#%s]%s[/color]" % [COL_WARN, v.text()])
	_refresh()


func _on_node_clicked(id: String) -> void:
	if hangar.visible:
		return
	selected = id
	_refresh()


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
	_do(GameRules.check_income(state), func() -> Array[Dictionary]: return GameRules.income(db, state))


func _on_end_year() -> void:
	_say(GameRules.end_turn(db, state))
	_refresh()


func _on_load() -> void:
	_do(GameRules.check_load_fuel(db, state, _ship(), 1), func() -> Array[Dictionary]: return GameRules.load_fuel(db, state, _ship(), 1))


func _on_unload() -> void:
	_do(GameRules.check_unload_fuel(db, state, _ship(), 1), func() -> Array[Dictionary]: return GameRules.unload_fuel(db, state, _ship(), 1))


func _on_jettison() -> void:
	_do(GameRules.check_jettison(db, _ship(), 1), func() -> Array[Dictionary]: return GameRules.jettison(db, state, _ship(), 1))


func _on_transfer(from: StackState, to: StackState, index: int) -> void:
	_do(GameRules.check_transfer(db, from, to, index), func() -> Array[Dictionary]: return GameRules.transfer(db, state, from, to, index))


func _on_boost(tech_id: String) -> void:
	_do(GameRules.check_boost(db, state, tech_id), func() -> Array[Dictionary]: return GameRules.boost(db, state, tech_id))


func _on_mode() -> void:
	_new_game("voo_livre" if state.scenario == "corrida_marte" else "corrida_marte", randi())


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
	if state.scenario == "":
		state.scenario = "voo_livre"
	rng = SeededRng.new(state.seed_value)
	if state.rng_state != 0:
		rng.state = state.rng_state
	selected = ""
	_log("Partida carregada: ano %d." % state.year)
	_refresh()


# ------------------------------------------------------------------ linha de comando
## Para capturas: godot --path . -- --fuel=4 --select=marte_orbita --shot=/tmp/a.png
func _apply_cli() -> void:
	var shot := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fuel="):
			GameRules.load_fuel(db, state, _ship(), int(arg.trim_prefix("--fuel=")))
			_refresh()
		elif arg.begins_with("--mount="):   # monta a nave para capturas de tela
			for id in arg.trim_prefix("--mount=").split(","):
				_ship().modules.append(ModuleState.new(id))
			_ship().wet_pos = db.strip.dry_pos(Flight.dry_mass(db, _ship()))
			_refresh()
		elif arg.begins_with("--select="):
			selected = arg.trim_prefix("--select=")
			_refresh()
		elif arg.begins_with("--fly="):
			_fly(int(arg.trim_prefix("--fly=")))
		elif arg == "--safety":
			chk_safety.button_pressed = true
		elif arg == "--end":
			_on_end_year()
		elif arg.begins_with("--view="):
			map_view.go_to(arg.trim_prefix("--view="), false)
		elif arg == "--hangar":
			_toggle_hangar()
		elif arg.begins_with("--shot="):
			shot = arg.trim_prefix("--shot=")
	if shot != "":
		await get_tree().create_timer(4.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
		get_tree().quit()
