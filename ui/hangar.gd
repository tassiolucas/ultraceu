class_name Hangar extends Control
## Hangar em tela cheia: a nave em 3D, que gira no dedo; as peças a bordo logo
## abaixo dela; e as peças disponíveis em cartões que viram ao toque.

var game: Game
var tab := "base"

var _split: BoxContainer
var _frame: Control
var _picture: TextureRect
var _view: SubViewport
var _cam: Camera3D
var _ship: ShipModel
var _status: HFlowContainer
var _mounted: HBoxContainer
var _news: Label
var _motors: VBoxContainer
var _motor_list: ScrollContainer
var _tabs: HBoxContainer
var _scroll: ScrollContainer
var _grid: GridContainer
var _right: VBoxContainer
var _spin := 0.35
var _held := false
var _flipped: Dictionary = {}
var _count := -1


func setup(p_game: Game) -> void:
	game = p_game
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("0a1020")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 10)
	add_child(pad)
	_split = BoxContainer.new()
	_split.add_theme_constant_override("separation", 12)
	pad.add_child(_split)

	var left: VBoxContainer = Style.col(6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.add_child(left)
	var head: HBoxContainer = Style.row(10)
	left.add_child(head)
	head.add_child(Style.button("Mapa", "fechar", game.toggle_hangar))
	head.add_child(Style.label("Hangar", 20, Style.INK, 750))
	_frame = Control.new()
	_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_frame.custom_minimum_size = Vector2(200, 110)
	_frame.gui_input.connect(_on_drag)
	left.add_child(_frame)
	_view = ShipModel.studio(true)
	add_child(_view)
	_cam = _view.get_node("Camera")
	_ship = ShipModel.new()
	_ship.rotation = Vector3(0.0, -0.75, 0.0)
	_view.add_child(_ship)
	_picture = TextureRect.new()
	_picture.texture = _view.get_texture()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.add_child(_picture)
	_status = HFlowContainer.new()
	_status.alignment = FlowContainer.ALIGNMENT_CENTER
	_status.add_theme_constant_override("h_separation", 14)
	left.add_child(_status)
	_motors = Style.col(5)
	_motors.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_motor_list = ScrollContainer.new()
	_motor_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(_motor_list)
	_motor_list.add_child(_motors)
	_news = Style.para("", 14, Style.WATER, 600)
	_news.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(_news)
	var strip := ScrollContainer.new()
	strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	strip.custom_minimum_size.y = 76
	left.add_child(strip)
	_mounted = Style.row(8)
	_mounted.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mounted.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.add_child(_mounted)

	_right = Style.col(8)
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.add_child(_right)
	_tabs = Style.row(8)
	_right.add_child(_tabs)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_scroll.add_child(_grid)
	_frame.resized.connect(_fit_view)


func arrange() -> void:
	var portrait: bool = size.x < size.y
	_split.vertical = portrait
	_right.size_flags_stretch_ratio = 1.25 if portrait else 1.15
	var w: float = size.x - 20.0 if portrait else (size.x - 32.0) * 0.535
	_fit_motors()
	_grid.columns = maxi(1, int(w / 172.0))
	_fit_view()


func _fit_view() -> void:
	var sharp: float = minf(2.0, get_viewport().get_screen_transform().get_scale().x)
	_view.size = Vector2i((_frame.size * sharp).max(Vector2(16, 16)))
	_ship.frame(_cam, maxf(0.5, _frame.size.x / maxf(1.0, _frame.size.y)))


func _process(delta: float) -> void:
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
	if visible and not _held:
		_spin = lerpf(_spin, 0.35 * signf(_spin), 1.0 - exp(-delta * 2.0))
		_ship.rotate_y(delta * _spin)


func _on_drag(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		_held = (e as InputEventMouseButton).pressed
	elif e is InputEventMouseMotion and _held:
		var x: float = (e as InputEventMouseMotion).relative.x
		_ship.rotate_y(x * 0.012)
		if absf(x) > 1.0:
			_spin = clampf(x * 0.5, -5.0, 5.0)


# ------------------------------------------------------------------ estado → tela
func refresh() -> void:
	var p: PlayerState = game.player()
	var ship: StackState = game.ship()
	var base: StackState = p.base()
	var near: bool = ship.node == base.node
	_ship.show_ship(game.db, ship)
	_ship.visible = not ship.modules.is_empty()
	_fit_view()
	if _count >= 0 and _count != ship.modules.size():
		_ship.scale = Vector3.ONE * 0.86
		create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(_ship, "scale", Vector3.ONE, 0.4)
	_count = ship.modules.size()
	_show_status(ship)

	Style.clear(_mounted)
	for i in ship.modules.size():
		_mounted.add_child(_thumb(ship.modules[i].tech_id, near, game.on_transfer.bind(ship, base, i)))
	if ship.modules.is_empty():
		_mounted.add_child(Style.label("Toque em Montar para começar", 15, Style.DIM))

	Style.clear(_tabs)
	for t: Array in [["base", "Na base", base.modules.size()], ["hand", "Patentes", p.hand.size()]]:
		var b: Button = Style.button("%s · %d" % [t[1], t[2]], "", _set_tab.bind(t[0]), "Forte" if tab == t[0] else "")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tabs.add_child(b)

	Style.clear(_grid)
	if tab == "base":
		for i in base.modules.size():
			_grid.add_child(_card(base.modules[i].tech_id, "Montar" if near else "Nave longe", "mais", near, "Forte", game.on_transfer.bind(base, ship, i)))
	else:
		for id in p.hand:
			var cost: int = int(game.db.tech(id).get("mass", 0))
			var ok: bool = not p.operation_done and p.water >= cost
			_grid.add_child(_card(id, "Lançar · %d" % cost if not p.operation_done else "Só ano que vem", "agua", ok, "Ouro", game.on_boost.bind(id)))


func explain_burns(before: int, after: int, water: float, same_engine: bool) -> void:
	_news.text = ""
	if water <= 0.0 or before < 0 or after < 0 or before == after:
		return
	var why: String = "O motor em uso mudou" if not same_engine else ("Nave mais pesada" if after < before else "Nave mais leve")
	_news.text = "%s: os mesmos %s de água agora pagam %s (antes, %d)." % [
		why, Game.num(snappedf(water, 0.1)), Texts.plural(after, "queima", "queimas"), before]


func _set_tab(id: String) -> void:
	tab = id
	_scroll.scroll_vertical = 0
	refresh()


func _show_status(ship: StackState) -> void:
	Style.clear(_status)
	Style.clear(_motors)
	if ship.modules.is_empty():
		return
	_status.add_child(Style.stat("massa", Game.num(snappedf(Flight.wet_mass(game.db, ship), 0.1)), Style.DIM))
	_status.add_child(Style.stat("agua", "%s de água" % Game.num(snappedf(Flight.fuel_mass(game.db, ship), 0.1)), Style.WATER))
	var engines: Array[int] = Flight.thruster_indices(game.db, ship)
	if engines.is_empty():
		_status.add_child(_flag("Falta um propulsor", "aviso", Style.WARN))
	for i in engines:
		_motors.add_child(_motor(ship, i))
	_fit_motors()


## Em tela baixa, a lista de motores rola para as peças a bordo continuarem à vista.
func _fit_motors() -> void:
	var low: bool = size.y < 500.0
	var full: float = 49.0 * float(_motors.get_child_count())
	_motor_list.custom_minimum_size.y = minf(full, 72.0) if low else full
	_frame.custom_minimum_size.y = 80.0 if low else 110.0


## Um motor a bordo e o que ele rende com esta nave. Tocar passa a usá-lo.
func _motor(ship: StackState, i: int) -> Button:
	var on: bool = i == game.engine
	var rep: Dictionary = Flight.thrust_report(game.db, ship, i, false)
	var b: Button = Style.button("", "", game.use_engine.bind(i))
	b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_stylebox_override("normal", Style.box(Color("12352f") if on else Style.RAISED, 12, Style.TEAL if on else Style.LINE, 8, 2 if on else 1))
	var h: HBoxContainer = Style.row(10)
	b.add_child(h)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	h.add_child(Style.pic("certo" if on else "trocar", 18, Style.TEAL if on else Style.DIM))
	var l: Label = Style.label(str(game.db.tech(ship.modules[i].tech_id)["name"]), 14, Style.INK, 650)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(l)
	if not rep["ok"]:
		h.add_child(_flag("falta gerador" if (rep["verdict"] as Verdict).has("falta_suporte") else "não funciona", "raio", Style.WARN))
	elif int(rep["net"]) < 1:
		h.add_child(_flag("nave pesada demais", "aviso", Style.WARN))
	else:
		h.add_child(Style.stat("empuxo", str(int(rep["net"])), Style.WARN, 14))
		var burns: int = game.burns_paid(i)
		h.add_child(Style.stat("queima", "não gasta" if burns < 0 else Texts.plural(burns, "queima", "queimas"), Style.WATER, 14))
	return b


func _flag(text: String, icon_id: String, color: Color) -> Control:
	var h: HBoxContainer = Style.row(5)
	h.add_child(Style.pic(icon_id, 17, color))
	h.add_child(Style.label(text, 14, color, 600))
	return h


func _art(id: String, height: float) -> TextureRect:
	var a := TextureRect.new()
	var path := "res://assets/cartas/%s.png" % id
	if ResourceLoader.exists(path):
		a.texture = load(path)
	a.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	a.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	a.custom_minimum_size = Vector2(0, height)
	a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return a


## Peça a bordo: miniatura; tocar devolve a peça à base.
func _thumb(id: String, near: bool, action: Callable) -> Button:
	var color: Color = Style.TYPE_COLORS.get(str(game.db.tech(id).get("type", "carga")), Style.DIM)
	var b: Button = Style.button("", "", action)
	b.custom_minimum_size = Vector2(84, 72)
	b.disabled = not near
	for st in ["normal", "disabled"]:
		b.add_theme_stylebox_override(st, Style.box(Style.RAISED, 12, color, 6, 2))
	var a: TextureRect = _art(id, 0)
	b.add_child(a)
	a.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
	if near:
		var x: TextureRect = Style.pic("fechar", 16, Style.INK)
		b.add_child(x)
		x.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 5)
	return b


## Cartão de tecnologia. A frente tem a figura e os números; o verso explica.
func _card(id: String, action_text: String, action_icon: String, enabled: bool, kind: String, action: Callable) -> PanelContainer:
	var t: Dictionary = game.db.tech(id)
	var type: String = str(t.get("type", "carga"))
	var color: Color = Style.TYPE_COLORS.get(type, Style.DIM)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(150, 250)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var look: StyleBoxFlat = Style.box(Style.RAISED, 14, Color(color, 0.55), 10)
	look.border_width_top = 4
	card.add_theme_stylebox_override("panel", look)
	var v: VBoxContainer = Style.col(5)
	card.add_child(v)
	var front: VBoxContainer = Style.col(5)
	var back: VBoxContainer = Style.col(5)
	for side: VBoxContainer in [front, back]:
		side.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(side)
	front.add_child(_art(id, 84))
	var tag: HBoxContainer = Style.row(4)
	tag.add_child(Style.label(str(Style.TYPE_NAMES.get(type, type)), 12, color, 700))
	tag.add_child(Style.spacer())
	tag.add_child(Style.pic("info", 17, Style.DIM))
	front.add_child(tag)
	front.add_child(Style.para(str(t["name"]), 16, Style.INK, 700))
	var stats := HFlowContainer.new()
	stats.add_theme_constant_override("h_separation", 7)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	front.add_child(stats)
	if t.has("thruster"):
		stats.add_child(Style.stat("empuxo", str(int(t["thruster"]["thrust"])), Style.WARN, 14))
		stats.add_child(Style.stat("queima", Game.num(float(t["thruster"]["consumption"])), Style.WATER, 14))
	stats.add_child(Style.stat("massa", str(int(t.get("mass", 0))), Style.DIM, 14))
	stats.add_child(Style.stat("radiacao", str(int(t.get("rad", 0))), Color("c4a5ff"), 14))
	if t.has("isru"):
		front.add_child(_flag("extrai água +%d" % (1 - int(t["isru"])), "extrair", Style.WATER))
	for req: String in t.get("requires", []):
		front.add_child(_flag("precisa de %s" % Texts.support_name(req), "raio", Style.WARN))

	back.add_child(Style.para(str(t["name"]), 15, color, 700))
	back.add_child(Style.para(str(t.get("text", "")), 13, Style.INK))
	var legend: PackedStringArray = []
	if t.has("thruster"):
		legend.append("Empuxo: quantas queimas por ano. Gasto: passos de água por queima.")
	if t.has("isru"):
		legend.append("Tira por ano a água do sítio +%d." % (1 - int(t["isru"])))
	legend.append("Resiste a radiação até %d." % int(t.get("rad", 0)))
	back.add_child(Style.para(" ".join(legend), 12, Style.DIM))
	front.visible = not _flipped.has(id)
	back.visible = _flipped.has(id)

	var b: Button = Style.button(action_text, action_icon, action, kind)
	b.disabled = not enabled
	v.add_child(b)
	card.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			if (e as InputEventMouseButton).pressed:
				card.set_meta("scroll", _scroll.scroll_vertical)
			elif int(card.get_meta("scroll", -99)) == _scroll.scroll_vertical:
				_flip(card, id, front, back))
	return card


func _flip(card: Control, id: String, front: Control, back: Control) -> void:
	if _flipped.has(id):
		_flipped.erase(id)
	else:
		_flipped[id] = true
	card.pivot_offset = card.size * 0.5
	var tw: Tween = card.create_tween()
	tw.tween_property(card, "scale:x", 0.02, 0.11)
	tw.tween_callback(func() -> void:
		front.visible = not _flipped.has(id)
		back.visible = _flipped.has(id))
	tw.tween_property(card, "scale:x", 1.0, 0.13)
