class_name Hud extends Control
## Interface sobre o mapa. O mesmo desenho serve para celular em pé, deitado e
## computador: missão em cima, comandos embaixo, um único painel que desliza.

const VIEWS := [["corrida", "Terra e Marte"], ["terra", "Terra"], ["marte", "Marte"], ["venus", "Vênus"], ["cinturao", "Cinturão"], ["sistema", "Sistema inteiro"]]

var game: Game
var targets: Dictionary = {}     # chave da dica -> botão
var panel_kind := ""
var log_lines: Array[String] = []

var _portrait := false
var _top: VBoxContainer
var _row: HBoxContainer
var _year: Label
var _water: Label
var _water_chip: PanelContainer
var _water_value := -1
var _mission: PanelContainer
var _mission_title: Label
var _mission_text: RichTextLabel
var _mission_dots: Control
var _mission_button: Button
var _score_button: Button
var _why_open := false
var _dock: PanelContainer
var _dock_box: BoxContainer
var _gauge: Button
var _actions: HBoxContainer
var _panel: PanelContainer
var _panel_title: Label
var _panel_sub: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _toasts: VBoxContainer
var _glow: Panel
var _reveal := ""              # espaço a trazer para a parte visível
var _last_selected := ""
var _hint := ""
var _panel_t := 0.0
var _dock_t := 1.0
var _time := 0.0
var _burn := {"cells": 0, "part": 0.0, "line": ""}


func setup(p_game: Game) -> void:
	game = p_game
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_top()
	_build_dock()
	_build_panel()
	_toasts = Style.col(6)
	add_child(_toasts)
	_glow = Panel.new()
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.add_theme_stylebox_override("panel", Style.box(Color(Style.GOLD, 0.10), 16, Style.GOLD, 0.0, 3))
	_glow.visible = false
	_glow.z_index = 5
	add_child(_glow)


# ------------------------------------------------------------------ montagem
func _chip(icon_id: String, color: Color) -> Array:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Style.box(Style.PANEL, 14, Style.LINE, 9))
	box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	box.custom_minimum_size.y = Style.TOUCH
	var h: HBoxContainer = Style.row(6)
	box.add_child(h)
	h.add_child(Style.pic(icon_id, 20, color))
	var l: Label = Style.label("", 18, Style.INK, 750)
	h.add_child(l)
	return [box, l]


func _build_top() -> void:
	_top = Style.col(8)
	add_child(_top)
	_row = Style.row(8)
	_top.add_child(_row)
	var y: Array = _chip("ano", Style.GOLD)
	_year = y[1]
	_row.add_child(y[0])
	var w: Array = _chip("agua", Style.WATER)
	_water_chip = w[0]
	_water = w[1]
	_row.add_child(_water_chip)
	_row.add_child(Style.spacer())
	for b: Array in [["trofeu", "placar"], ["mapa", "vistas"], ["menu", "menu"]]:
		var btn: Button = Style.button("", b[0], toggle.bind(b[1]))
		btn.add_theme_stylebox_override("normal", Style.box(Style.PANEL, 14, Style.LINE, 10))
		btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_row.add_child(btn)
		if b[1] == "placar":
			_score_button = btn

	_mission = PanelContainer.new()
	_mission.add_theme_stylebox_override("panel", Style.box(Style.PANEL, 14, Color(Style.GOLD, 0.35), 10))
	_mission.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_why_open = not _why_open
			_show_mission())
	var h: HBoxContainer = Style.row(10)
	_mission.add_child(h)
	var v: VBoxContainer = Style.col(3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	_mission_dots = Control.new()
	_mission_dots.custom_minimum_size = Vector2(0, 5)
	_mission_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mission_dots.draw.connect(_draw_dots)
	v.add_child(_mission_dots)
	_mission_title = Style.para("", 17, Style.GOLD, 750)
	v.add_child(_mission_title)
	_mission_text = _rich("")
	v.add_child(_mission_text)
	_mission_button = Style.button("Mostrar", "mira", _on_mission_button, "Ouro")
	_mission_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_mission_button)


func _build_dock() -> void:
	_dock = PanelContainer.new()
	_dock.add_theme_stylebox_override("panel", Style.box(Style.PANEL, 18, Style.LINE, 6))
	add_child(_dock)
	_dock_box = BoxContainer.new()
	_dock_box.add_theme_constant_override("separation", 6)
	_dock.add_child(_dock_box)
	var fuel: HBoxContainer = Style.row(4)
	fuel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dock_box.add_child(fuel)
	fuel.add_child(Style.button("", "menos", game.on_unload))
	_gauge = Style.button("", "", toggle.bind("nave"), "Doca")
	_gauge.custom_minimum_size = Vector2(190, 56)
	_gauge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gauge.draw.connect(_draw_gauge)
	fuel.add_child(_gauge)
	targets["fuel"] = Style.button("", "mais", game.on_load)
	fuel.add_child(targets["fuel"])
	for b: Button in [fuel.get_child(0), fuel.get_child(2)]:
		b.custom_minimum_size = Vector2(54, 56)
	_actions = Style.row(2)
	_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dock_box.add_child(_actions)
	for a: Array in [["hangar", "Hangar", "hangar", game.toggle_hangar], ["extract", "Extrair", "extrair", game.on_extract], ["income", "+1 água", "renda", game.on_income], ["end", "Passar ano", "ano", game.on_end_year]]:
		var b: Button = Style.button(a[1], a[2], a[3], "Doca")
		b.custom_minimum_size = Vector2(84, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_actions.add_child(b)
		targets[a[0]] = b


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.clip_contents = true
	add_child(_panel)
	var v: VBoxContainer = Style.col(8)
	_panel.add_child(v)
	var head: HBoxContainer = Style.row(8)
	v.add_child(head)
	var names: VBoxContainer = Style.col(0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	_panel_title = Style.para("", 20, Style.INK, 750)
	names.add_child(_panel_title)
	_panel_sub = Style.para("", 13, Style.DIM)
	names.add_child(_panel_sub)
	var close: Button = Style.button("", "fechar", close_panel)
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	head.add_child(close)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_scroll)
	_body = Style.col(8)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)


func _rich(text: String, size: int = 14, color: Color = Style.INK) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_color_override("default_color", color)
	r.text = text
	return r


# ------------------------------------------------------------------ disposição
func arrange() -> void:
	_portrait = size.x < size.y
	_dock_box.vertical = _portrait
	var host: Container = _top if _portrait else _row
	if _mission.get_parent() != host:
		if _mission.get_parent() != null:
			_mission.get_parent().remove_child(_mission)
		host.add_child(_mission)
	if not _portrait:
		_row.move_child(_mission, 2)
	_mission.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_top.position = Vector2(10, 10)
	_top.size = Vector2(size.x - 20.0, 0)


func _process(delta: float) -> void:
	_time += delta
	var ease_in: float = 1.0 - exp(-delta * 14.0)
	_panel_t = lerpf(_panel_t, 1.0 if panel_kind != "" else 0.0, ease_in)
	_panel.visible = _panel_t > 0.01
	var hide_dock: bool = panel_kind != "" and (_portrait or size.x < 1000.0)
	_dock_t = lerpf(_dock_t, 0.0 if hide_dock else 1.0, ease_in)

	var room: float = size.x - (390.0 if _score_button.visible else 330.0)
	if panel_kind != "" and not _portrait:
		room = minf(room, size.x - 360.0 - _mission.global_position.x - 10.0)
	_mission.custom_minimum_size.x = 0.0 if _portrait else clampf(room, 240.0, 620.0)
	_top.size = Vector2(size.x - 20.0, 0)
	var under: float = 10.0 + (_top.size.y if _portrait else Style.TOUCH) + 8.0
	var want: float = _body.get_combined_minimum_size().y + _panel_title.get_parent().size.y + 34.0
	if _portrait:
		var h: float = minf(want, size.y * 0.62)
		_panel.size = Vector2(size.x - 16.0, h)
		_panel.position = Vector2(8.0, size.y - (h + 8.0) * _panel_t)
	else:
		var w: float = 350.0
		_panel.size = Vector2(w, minf(want, size.y - under - 10.0))
		_panel.position = Vector2(size.x - (w + 10.0) * _panel_t, under)

	var need: Vector2 = _dock.get_combined_minimum_size()
	_dock.size = Vector2(size.x - 16.0 if _portrait else maxf(need.x, 640.0), need.y)
	_dock.position = Vector2((size.x - _dock.size.x) * 0.5, size.y - (need.y + 8.0) * _dock_t)
	_dock.visible = _dock_t > 0.01

	var tw: float = minf(size.x - 24.0, 460.0)
	_toasts.size = Vector2(tw, 0)
	_toasts.position = Vector2((size.x - tw) * 0.5, 10.0 + _top.size.y + 8.0)

	var left: float = 10.0 + 62.0
	var right: float = size.x - 72.0 - (0.0 if _portrait or panel_kind == "" else 350.0)
	var top_edge: float = _top.size.y + 80.0
	var low: float = (_panel.position.y if _portrait and panel_kind != "" else _dock.position.y) - 62.0
	var free := Rect2(left, top_edge, maxf(1.0, right - left), maxf(1.0, low - top_edge))
	game.map_view.set_free_area(free)
	if _reveal != "" and _panel_t > 0.97:
		game.map_view.reveal(_reveal, free.grow(20.0))
		_reveal = ""
	_place_glow()


## Contorno dourado que pulsa em volta do botão que a missão pede.
func _place_glow() -> void:
	var t: Control = targets.get(_hint)
	_glow.visible = is_instance_valid(t) and t.is_visible_in_tree() and not game.hangar.visible
	if _glow.visible:
		var grow: float = 2.0 + 3.0 * (0.5 + 0.5 * sin(_time * 5.0))
		var r: Rect2 = t.get_global_rect().grow(grow)
		_glow.global_position = r.position
		_glow.size = r.size
		_glow.modulate.a = 0.65 + 0.35 * sin(_time * 5.0)


# ------------------------------------------------------------------ painel deslizante
func toggle(kind: String) -> void:
	if panel_kind == kind:
		close_panel()
	else:
		open(kind)


func open(kind: String) -> void:
	if panel_kind != kind:
		_scroll.scroll_vertical = 0
	panel_kind = kind
	if kind != "destino":
		game.selected = ""
	game.refresh()


func close_panel() -> void:
	panel_kind = ""
	game.selected = ""
	game.refresh()


func _fill_panel() -> void:
	targets.erase("fly0")
	targets.erase("fly1")
	targets.erase("safety")
	targets.erase("lighten")
	if panel_kind == "":
		return
	Style.clear(_body)
	_panel_sub.visible = false
	match panel_kind:
		"destino":
			_fill_destination()
		"nave":
			_fill_ship()
		"vistas":
			_panel_title.text = "Ir para"
			var grid := GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 8)
			grid.add_theme_constant_override("v_separation", 8)
			_body.add_child(grid)
			for v: Array in VIEWS:
				var b: Button = Style.button(v[1], "", func() -> void:
					close_panel()
					game.map_view.go_to(v[0]))
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				grid.add_child(b)
			_body.add_child(Style.para("Um dedo move, dois dedos aproximam e giram. No mouse: arraste, role e use o botão direito.", 13, Style.DIM))
		"menu":
			_panel_title.text = "Menu"
			_menu_item("Diário de bordo", "livro", open.bind("diario"))
			if not game.rede.ativa:
				_menu_item("Recomeçar", "recomecar", game.restart)
			_menu_item("Opções", "menu", func() -> void:
				close_panel()
				game.menu.show_page("opcoes"))
			_menu_item("Sair para o menu", "voltar", game.go_to_menu)
			_body.add_child(Style.para("A partida fica salva neste aparelho.", 13, Style.DIM))
		"placar":
			_fill_score()
		"diario":
			_panel_title.text = "Diário de bordo"
			for i in range(log_lines.size() - 1, maxi(-1, log_lines.size() - 40), -1):
				_body.add_child(Style.para(log_lines[i], 14))


func _menu_item(text: String, icon_id: String, action: Callable) -> void:
	var b: Button = Style.button(text, icon_id, action)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_body.add_child(b)


func _fill_score() -> void:
	_panel_title.text = "Placar"
	_panel_sub.visible = true
	_panel_sub.text = "Ano %d de %d" % [game.state.year, game.state.limit]
	var goals: Array = Race.targets(game.db, game.state)
	for i in Race.ranking(game.state):
		var p: PlayerState = game.state.players[i]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Style.box(Style.RAISED, 14, Color(Menu.CORES[i], 0.9 if i == game.state.current else 0.35), 10, 2))
		_body.add_child(card)
		var v: VBoxContainer = Style.col(4)
		card.add_child(v)
		var h: HBoxContainer = Style.row(8)
		v.add_child(h)
		h.add_child(Style.para(p.name + (" · joga agora" if i == game.state.current and not game.state.over else ""), 17, Menu.CORES[i], 750))
		h.add_child(Style.stat("agua", str(p.water), Style.WATER, 15))
		for t: Dictionary in goals:
			var id: String = t["id"]
			var got: bool = p.delivered.has(id)
			var has: bool = p.aboard.has(id)
			v.add_child(_line("certo" if got else ("foguete" if has else "mira"), "%s: %s" % [(t["name"] as String).capitalize() if (t["name"] as String).length() < 6 else t["name"], "entregue" if got else ("amostra a bordo" if has else "falta")], Style.TEAL if got else (Style.GOLD if has else Style.DIM)))
		var where: String = "sem nave" if p.ship().modules.is_empty() else str(game.db.map.nodes[p.ship().node]["name"])
		v.add_child(Style.para("Nave em: " + where if where != "sem nave" else "Sem nave no momento", 13, Style.DIM))
		if not p.ship().modules.is_empty():
			var node: String = p.ship().node
			v.add_child(Style.button("Ver no mapa", "mira", func() -> void:
				close_panel()
				game.map_view.center_on(node)))


func _fill_destination() -> void:
	var id: String = game.selected
	var n: Dictionary = game.db.map.nodes[id]
	_panel_title.text = str(n["name"])
	_panel_sub.text = Texts.kind(str(n["kind"]))
	_panel_sub.visible = true
	if game.db.map.is_site(id):
		var site: Dictionary = n["site"]
		var h: HBoxContainer = Style.row(16)
		h.add_child(Style.stat("gravidade", "Gravidade %d" % int(site["size"]), Style.WARN, 15))
		h.add_child(Style.stat("agua", "Água %d" % int(site["water"]), Style.WATER, 15))
		_body.add_child(h)
		var gain: int = GameRules.yield_at(game.db, game.ship(), id)
		if not game.ship().modules.is_empty():
			_body.add_child(_line("extrair", "Sua nave tira %d de água por ano daqui" % gain if gain > 0 else "Sua nave não tira água daqui", Style.WATER if gain > 0 else Style.DIM))
	var ship: StackState = game.ship()
	if id == ship.node and not ship.modules.is_empty():
		_note("A nave está aqui.", "certo", Style.TEAL)
		var gain: int = GameRules.yield_at(game.db, ship, id)
		if gain > 0:
			var b: Button = Style.button("Extrair %d de água" % gain, "extrair", game.on_extract, "Forte")
			b.disabled = game.player().operation_done
			_body.add_child(b)
	elif not game.options.is_empty():
		var risky := false
		for k in game.options.size():
			var leg: Flight.Leg = game.options[k]
			risky = risky or leg.risks > 0
			var title: String = "Voar" if game.options.size() == 1 else ["Rota econômica", "Rota segura"][k]
			var b: Button = _route_button(title, leg, game.fly.bind(k))
			targets["fly%d" % k] = b
			_body.add_child(b)
		if risky:
			var cost: int = int(game.db.rules.get("safety_cost", 4))
			var most := 0
			for leg: Flight.Leg in game.options:
				most = maxi(most, leg.risks)
			var can_pay: bool = game.player().water >= cost * most
			var line: String = "%d de água por perigo, sem rolar dado" % cost if can_pay else "Falta água: custa %d, você tem %d" % [cost * most, game.player().water]
			var s: Button = _switch("Margem de segurança\n" + line, "escudo", game.safety, func(on: bool) -> void:
				game.safety = on
				game.refresh())
			s.disabled = not can_pay
			s.modulate.a = 1.0 if can_pay else 0.55
			if can_pay:
				targets["safety"] = s
			_body.add_child(s)
		var notes: Array[String] = []
		for step in game.options[0].path():
			for note: Dictionary in step.notes:
				notes.append(Texts.event(note))
		if not notes.is_empty():
			_body.add_child(Style.label("No caminho", 13, Style.DIM, 650))
			for t in notes:
				_body.add_child(Style.para("•  " + t, 14))
	elif game.engine < 0:
		_note("Monte uma nave com propulsor para ver as rotas.", "aviso", Style.WARN)
		_body.add_child(Style.button("Abrir o hangar", "hangar", game.toggle_hangar, "Forte"))
	else:
		var drop: int = GameRules.steps_to_lighten(game.db, ship, game.engine, game.afterburn, id)
		if drop > 0:
			var now: float = Flight.fuel_mass(game.db, ship)
			var left: float = game.db.strip.mass_at(float(ship.wet_pos - drop)) - float(Flight.dry_mass(game.db, ship))
			_note("Nave pesada demais", "massa", Style.WARN)
			_body.add_child(Style.para("Com %s de água o motor não vence o peso. Ficando com %s, dá para chegar lá ainda neste ano." % [Game.num(snappedf(now, 0.1)), Game.num(snappedf(left, 0.1))], 14))
			var b: Button = Style.button("Soltar %s de água" % Game.num(snappedf(now - left, 0.1)), "agua", game.on_lighten.bind(drop), "Forte")
			targets["lighten"] = b
			_body.add_child(b)
			return
		_note("Fora de alcance neste ano", "aviso", Style.WARN)
		var why: Verdict = Flight.diagnose(game.db, ship, game.engine, game.afterburn, id)
		for r in why.reasons:
			_body.add_child(Style.para(r.text(), 14))


func _line(icon_id: String, text: String, color: Color) -> HBoxContainer:
	var h: HBoxContainer = Style.row(6)
	h.add_child(Style.pic(icon_id, 19, color))
	h.add_child(Style.para(text, 14, color, 600))
	return h


func _note(text: String, icon_id: String, color: Color) -> void:
	var h: HBoxContainer = Style.row(8)
	h.add_child(Style.pic(icon_id, 22, color))
	h.add_child(Style.para(text, 16, color, 650))
	_body.add_child(h)


## Botão de rota: nome e, embaixo, o preço em ícones.
func _route_button(title: String, leg: Flight.Leg, action: Callable) -> Button:
	var b: Button = Style.button("", "", action)
	b.custom_minimum_size = Vector2(0, 70)
	b.add_theme_stylebox_override("normal", Style.box(Color("12352f"), 14, Style.TEAL, 10, 2))
	var h: HBoxContainer = Style.row(10)
	b.add_child(h)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	var v: VBoxContainer = Style.col(3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(Style.label(title, 18, Style.INK, 750))
	var stats: HBoxContainer = Style.row(14)
	v.add_child(stats)
	stats.add_child(Style.stat("queima", "%d queima%s" % [leg.burns, "" if leg.burns == 1 else "s"] if leg.spent() > 0 else "não gasta", Style.WARN, 14))
	if leg.risks > 0:
		stats.add_child(Style.stat("dado", "%d perigo%s" % [leg.risks, "" if leg.risks == 1 else "s"], Style.DANGER, 14))
	else:
		stats.add_child(Style.stat("escudo", "sem perigo", Style.TEAL, 14))
	h.add_child(Style.pic("foguete", 30, Style.TEAL))
	var hurt: Array[String] = Flight.at_radiation_risk(game.db, game.ship(), int(game.plan["thrust"]["net"]), leg)
	if not hurt.is_empty():
		b.custom_minimum_size.y = 94
		var r: HBoxContainer = Style.row(5)
		r.add_child(Style.pic("radiacao", 17, Color("c4a5ff")))
		var l: Label = Style.label("pode perder: " + ", ".join(hurt), 13, Color("d9c6ff"), 600)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		r.add_child(l)
		v.add_child(r)
	return b


## Chave liga/desliga em forma de botão largo.
func _switch(text: String, icon_id: String, on: bool, action: Callable) -> Button:
	var b: Button = Style.button("", "", func() -> void: action.call(not on))
	b.custom_minimum_size = Vector2(0, 58)
	b.add_theme_stylebox_override("normal", Style.box(Color("3a3216") if on else Style.RAISED, 14, Style.GOLD if on else Style.LINE, 10, 2 if on else 1))
	var h: HBoxContainer = Style.row(10)
	b.add_child(h)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	h.add_child(Style.pic(icon_id, 24, Style.GOLD if on else Style.DIM))
	var parts: PackedStringArray = text.split("\n")
	var v: VBoxContainer = Style.col(0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(Style.label(parts[0], 16, Style.INK, 650))
	if parts.size() > 1:
		v.add_child(Style.label(parts[1], 12, Style.DIM))
	h.add_child(Style.pic("certo" if on else "mais", 22, Style.GOLD if on else Style.DIM))
	return b


func _fill_ship() -> void:
	var s: StackState = game.ship()
	_panel_title.text = "Nave"
	_panel_sub.visible = true
	_panel_sub.text = str(game.db.map.nodes[s.node]["name"]) if not s.modules.is_empty() else "Nenhuma nave montada"
	if s.modules.is_empty():
		_body.add_child(Style.button("Abrir o hangar", "hangar", game.toggle_hangar, "Forte"))
		return
	var h: HBoxContainer = Style.row(16)
	h.add_child(Style.stat("massa", "%d seca" % Flight.dry_mass(game.db, s), Style.DIM, 15))
	h.add_child(Style.stat("agua", "%s de água" % Game.num(snappedf(Flight.fuel_mass(game.db, s), 0.1)), Style.WATER, 15))
	_body.add_child(h)
	_body.add_child(Style.para("A água não muda quando você troca peças. Nave mais pesada anda menos com a mesma água: hoje ela rende %d passos." % Flight.fuel_steps(game.db, s), 13, Style.DIM))
	var engines: Array[int] = Flight.thruster_indices(game.db, s)
	if engines.is_empty():
		_note("Falta um propulsor.", "aviso", Style.WARN)
	elif engines.size() > 1:
		_body.add_child(Style.label("Motor em uso", 13, Style.DIM, 650))
	for i in engines:
		var t: Dictionary = game.db.tech(s.modules[i].tech_id)
		var rep: Dictionary = Flight.thrust_report(game.db, s, i, game.afterburn and i == game.engine)
		var line: String = "empuxo %d · gasta %s por queima" % [int(rep["net"]), Game.num(float(rep["consumption"]))] if rep["ok"] else (rep["verdict"] as Verdict).text()
		_body.add_child(_switch("%s\n%s" % [t["name"], line], "empuxo", i == game.engine, func(_on: bool) -> void: game.use_engine(i)))
	if game.can_afterburn():
		_body.add_child(_switch("Pós-combustão\n+1 de empuxo, gasta mais", "queima", game.afterburn, func(on: bool) -> void:
			game.afterburn = on
			game.refresh()))
	if game.engine >= 0:
		var rep: Dictionary = Flight.thrust_report(game.db, s, game.engine, game.afterburn)
		if rep["ok"]:
			_body.add_child(Style.label("De onde vem o empuxo", 13, Style.DIM, 650))
			for line: Array in rep["lines"]:
				var r: HBoxContainer = Style.row(8)
				r.add_child(Style.para(str(line[0]), 14))
				r.add_child(Style.label(("+%d" % int(line[1])) if int(line[1]) >= 0 else "−%d" % -int(line[1]), 15, Style.INK, 700))
				_body.add_child(r)
	_body.add_child(Style.button("Jogar fora 1 passo de água", "agua", game.on_jettison))


# ------------------------------------------------------------------ estado → tela
func refresh() -> void:
	var p: PlayerState = game.player()
	_year.text = "Ano %d" % game.state.year
	_water.text = str(p.water)
	if _water_value >= 0 and _water_value != p.water:
		_bump(_water_chip, Style.WATER if p.water > _water_value else Style.WARN)
	_water_value = p.water
	(targets["income"] as Button).disabled = p.operation_done
	var dig: Button = targets["extract"]
	var gain: int = GameRules.yield_at(game.db, game.ship(), game.ship().node)
	dig.visible = gain > 0
	dig.text = "Extrair +%d" % gain
	dig.disabled = p.operation_done
	_score_button.visible = game.state.players.size() > 1
	var mine: bool = game.can_act()
	_dock.modulate.a = 1.0 if mine else 0.45
	for b: Button in [targets["fuel"], (targets["fuel"] as Button).get_parent().get_child(0), targets["hangar"], targets["end"]]:
		b.disabled = not mine
	if not mine:
		(targets["income"] as Button).disabled = true
		(targets["extract"] as Button).disabled = true
	_measure_burns()
	_gauge.queue_redraw()
	if game.selected != _last_selected:
		_last_selected = game.selected
		_reveal = game.selected
	if game.selected != "" and panel_kind != "destino":
		_scroll.scroll_vertical = 0
		panel_kind = "destino"
	elif game.selected == "" and panel_kind == "destino":
		panel_kind = ""
	_fill_panel()
	_show_mission()


func _bump(c: Control, color: Color) -> void:
	c.pivot_offset = c.size * 0.5
	var tw: Tween = create_tween().set_parallel()
	c.scale = Vector2(1.18, 1.18)
	c.modulate = color.lightened(0.4)
	tw.tween_property(c, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "modulate", Color.WHITE, 0.5)


## Quantas queimas o combustível a bordo paga: é o que o jogador quer saber.
func _measure_burns() -> void:
	var s: StackState = game.ship()
	_burn = {"cells": 0, "part": 0.0, "line": "Monte a nave no Hangar"}
	if s.modules.is_empty():
		return
	if game.engine < 0:
		_burn["line"] = "Sem propulsor"
		return
	var rep: Dictionary = Flight.thrust_report(game.db, s, game.engine, game.afterburn)
	if not rep["ok"]:
		_burn["line"] = (rep["verdict"] as Verdict).text()
		return
	var steps: int = Flight.fuel_steps(game.db, s)
	var c: float = float(rep["consumption"])
	var net: int = maxi(int(rep["net"]), 0)
	if c <= 0.0:
		_burn["cells"] = net
		_burn["line"] = "%d queimas · a vela não gasta" % net
		return
	var paid: int = int(floor(float(steps) / c))
	_burn["cells"] = mini(paid, net)
	_burn["part"] = float(steps) / c - float(paid)
	var n: int = _burn["cells"]
	_burn["line"] = "Tanque vazio" if steps == 0 else "%d queima%s · %s de água" % [n, "" if n == 1 else "s", Game.num(snappedf(Flight.fuel_mass(game.db, s), 0.1))]
	if s.moved:
		_burn["line"] = "Já voou neste ano"
	elif net < 1:
		_burn["line"] = "Pesada demais para o motor"


func _draw_gauge() -> void:
	var w: float = _gauge.size.x
	_gauge.draw_set_transform(Vector2(0, (_gauge.size.y - 56.0) * 0.5))
	var full: int = _burn["cells"]
	var cells: int = clampi(full + 1, 4, 10)
	var gap := 4.0
	var cw: float = (w - 16.0 - gap * float(cells - 1)) / float(cells)
	for i in cells:
		var r := Rect2(8.0 + float(i) * (cw + gap), 9.0, cw, 18.0)
		_gauge.draw_style_box(Style.box(Color(1, 1, 1, 0.09), 6), r)
		if i < full:
			_gauge.draw_style_box(Style.box(Style.WATER, 6), r)
			_gauge.draw_texture_rect(Style.icon("queima"), Rect2(r.get_center() - Vector2(7, 7), Vector2(14, 14)), false, Color("0b2036"))
		elif i == full and float(_burn["part"]) > 0.02:
			_gauge.draw_style_box(Style.box(Color(Style.WATER, 0.45), 6), Rect2(r.position, Vector2(maxf(8.0, cw * float(_burn["part"])), 18.0)))
	_gauge.draw_string(Style.font(650), Vector2(8, 46), str(_burn["line"]), HORIZONTAL_ALIGNMENT_CENTER, w - 16.0, 14, Style.INK)


# ------------------------------------------------------------------ missão
## Corrida: de quem é a vez e o que falta trazer.
func _show_race() -> void:
	var st: GameState = game.state
	var p: PlayerState = game.player()
	_mission.visible = true
	_mission_button.visible = true
	_hint = ""
	game.map_view.hint_node = ""
	_mission_dots.queue_redraw()
	if st.over:
		_mission_title.text = "Fim da corrida"
		_mission_text.text = "Vencedor: %s" % st.players[Race.ranking(st)[0]].name
		_set_mission_button("Resultado", "trofeu")
		return
	if st.current != game.seat():
		var other: PlayerState = st.players[st.current]
		_mission_title.text = "Vez de %s" % other.name
		_mission_text.text = "Calculando a rota…" if other.kind == "robo" else "Esperando a jogada."
		_mission_button.visible = false
		return
	var missing: PackedStringArray = []
	var carried: PackedStringArray = []
	var next := ""
	for t: Dictionary in Race.targets(game.db, st):
		if p.aboard.has(t["id"]):
			carried.append(t["name"])
		elif not p.delivered.has(t["id"]):
			missing.append(t["name"])
			if next == "":
				next = _best_site(t["bodies"])
	_mission_title.text = "%s · ano %d de %d" % [Race.goals(game.db)[st.goal]["name"], st.year, st.limit]
	var text := ""
	if p.ship().modules.is_empty():
		text = "Monte uma nave no [b]Hangar[/b]."
		_hint = "hangar"
	if not carried.is_empty():
		text += "A bordo: [b]%s[/b]. Leve até a órbita da Terra. " % ", ".join(carried)
		next = game.db.map.home
	if not missing.is_empty():
		text += "Falta extrair água em: [b]%s[/b]." % ", ".join(missing)
	_mission_text.text = text.strip_edges()
	game.map_view.hint_node = next
	_mission_button.visible = next != ""
	_set_mission_button("Mostrar", "mira")


## O sítio com mais água entre os mundos que valem.
func _best_site(bodies: Array) -> String:
	var best := ""
	var most := 0
	for id: String in game.db.map.nodes:
		if game.db.map.is_site(id) and bodies.has(game.db.map.nodes[id]["body"]):
			var w: int = int(game.db.map.nodes[id]["site"]["water"])
			if w > most:
				most = w
				best = id
	return best


func _show_mission() -> void:
	if game.state.scenario == "corrida":
		_show_race()
		return
	var m: Dictionary = Mission.data(game.db, game.state.scenario)
	var list: Array = m.get("steps", [])
	_mission.visible = not list.is_empty()
	_hint = ""
	game.map_view.hint_node = ""
	if list.is_empty():
		return
	var at: int = game.state.mission_step
	_mission_button.visible = true
	if Mission.lost(game.state) and at < list.size():
		_mission_title.text = "Nave perdida"
		_mission_text.text = str(m.get("lost", ""))
		_set_mission_button("Recomeçar", "recomecar")
	elif at >= list.size():
		_mission_title.text = "Ida e volta em %s, com %d de água" % [Texts.plural(game.state.year, "ano", "anos"), game.player().water]
		_mission_text.text = str(m.get("win", ""))
		_set_mission_button("Menu", "menu")
	elif game.ship().modules.is_empty():
		_mission_title.text = "Monte a nave"
		_mission_text.text = "Abra o [b]Hangar[/b] e monte pelo menos uma peça com motor."
		_mission_button.visible = false
		_hint = "hangar"
	else:
		var step: Dictionary = list[at]
		_mission_title.text = str(step["title"])
		_mission_text.text = str(step["text"]) + ("\n[color=#93a3bf]%s[/color]" % step["why"] if _why_open else "")
		var node: String = str(step.get("hint_node", ""))
		game.map_view.hint_node = node
		_hint = str(step.get("hint_button", ""))
		if _hint == "fly1" and game.options.size() < 2:
			_hint = "fly0"
		if node != "" and node == game.selected:
			_hint = "fly0" if game.safety or not targets.has("safety") else "safety"
			if targets.has("lighten"):
				_hint = "lighten"
		var lost_node: bool = node == "" and _hint.begins_with("fly") and game.options.is_empty()
		if lost_node:
			node = str((step["done"]["nodes"] as Array)[0])
			game.map_view.hint_node = node
		_mission_button.visible = node != "" and node != game.selected
		_set_mission_button("Mostrar", "mira")
	_mission_dots.queue_redraw()


func _set_mission_button(text: String, icon_id: String) -> void:
	_mission_button.text = text
	_mission_button.icon = Style.icon(icon_id)


func _on_mission_button() -> void:
	if game.state.scenario == "corrida":
		if game.state.over:
			game.menu.show_page("fim")
		else:
			game.map_view.center_on(game.map_view.hint_node, 13.0)
		return
	var at: int = game.state.mission_step
	if at >= Mission.steps(game.db, game.state.scenario).size():
		game.go_to_menu()
	elif Mission.lost(game.state):
		game.restart()
	else:
		game.map_view.center_on(game.map_view.hint_node, 13.0)


func _draw_dots() -> void:
	if game.state.scenario == "corrida":
		var goals: Array = Race.targets(game.db, game.state)
		var gw: float = (_mission_dots.size.x - 4.0 * float(goals.size() - 1)) / float(goals.size())
		for i in goals.size():
			var id: String = goals[i]["id"]
			var gc: Color = Style.TEAL if game.player().delivered.has(id) else (Style.GOLD if game.player().aboard.has(id) else Color(1, 1, 1, 0.14))
			_mission_dots.draw_style_box(Style.box(gc, 2), Rect2(float(i) * (gw + 4.0), 0, gw, 4))
		return
	var n: int = Mission.steps(game.db, game.state.scenario).size()
	var w: float = (_mission_dots.size.x - 4.0 * float(n - 1)) / maxf(1.0, float(n))
	for i in n:
		var c: Color = Style.TEAL if i < game.state.mission_step else (Style.GOLD if i == game.state.mission_step else Color(1, 1, 1, 0.14))
		_mission_dots.draw_style_box(Style.box(c, 2), Rect2(float(i) * (w + 4.0), 0, w, 4))


# ------------------------------------------------------------------ avisos
func toast(text: String, warn: bool = false) -> void:
	log_lines.append(text)
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel", Style.box(Color("3b2414") if warn else Color("14233f"), 12, Style.WARN if warn else Color("36507f"), 9))
	var h: HBoxContainer = Style.row(8)
	box.add_child(h)
	h.add_child(Style.pic("aviso" if warn else "info", 20, Style.WARN if warn else Style.WATER))
	h.add_child(Style.para(text, 14, Style.INK, 600))
	var wait: float = 0.0
	for c in _toasts.get_children():
		wait = maxf(wait, float(c.get_meta("ate", 0.0)) - _time)
	wait = wait + 0.35 if wait > 0.0 else 0.0
	box.set_meta("ate", _time + wait)
	box.modulate.a = 0.0
	box.visible = wait == 0.0
	_toasts.add_child(box)
	var shown: int = 3 if size.y > 500.0 else 2
	var tw: Tween = box.create_tween()
	tw.tween_interval(wait)
	tw.tween_callback(func() -> void:
		box.visible = true
		var alive: Array = _toasts.get_children().filter(func(c: Node) -> bool: return (c as Control).visible)
		if alive.size() > shown:
			(alive[0] as Control).visible = false)
	tw.tween_property(box, "modulate:a", 1.0, 0.18)
	tw.tween_interval(3.2 + 0.02 * text.length())
	tw.tween_property(box, "modulate:a", 0.0, 0.35)
	tw.tween_callback(box.queue_free)


func clear_log() -> void:
	log_lines.clear()
	Style.clear(_toasts)
