class_name Menu extends Control
## Menu de abertura sobre o Sistema Solar girando. Uma página por vez.

const CORES := [Color("ffe08a"), Color("5ec8ff"), Color("ff8fb0"), Color("a5e86b")]
const NIVEIS := ["Fácil", "Normal", "Difícil"]
const NOMES_ROBO := ["Vega", "Orion", "Lyra"]
const AGUA := [["Pouca", 16], ["Padrão", 24], ["Muita", 32]]
const ANOS := [10, 15, 25]

var game: Game
var page := ""
var goal := "volta"
var rivals: Array = [1]                 # níveis dos robôs no jogo sozinho
var seats: Array = []                   # mesmo aparelho e sala: {"name", "kind", "level", "id"}
var water := 24
var limit := 15
var typed := ""                         # código sendo digitado
var notice := ""
var status := ""                        # situação da conexão
var pass_action := Callable()

var _shade: ColorRect
var _scroll: ScrollContainer
var _box: VBoxContainer
var _wide := 520.0
var _ask := ""                          # partida esperando confirmação para apagar


func setup(p_game: Game) -> void:
	game = p_game
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade = ColorRect.new()
	_shade.color = Color(0.02, 0.035, 0.07, 0.55)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_shade)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.add_child(center)
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_PASS
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 14)
	center.add_child(pad)
	_box = Style.col(12)
	pad.add_child(_box)


func arrange() -> void:
	_wide = minf(size.x - 28.0, 620.0)
	_box.custom_minimum_size.x = _wide
	if visible:
		show_page(page)


func show_page(id: String) -> void:
	var changed: bool = id != page or not visible
	page = id
	visible = true
	Style.clear(_box)
	_shade.color.a = 0.35 if id == "inicio" else (0.72 if id != "passar" else 0.94)
	match id:
		"inicio": _page_home()
		"sozinho": _page_solo()
		"amigos": _page_friends()
		"aparelho": _page_local()
		"sala": _page_room()
		"entrar": _page_join()
		"salvas": _page_saves()
		"opcoes": _page_options()
		"passar": _page_pass()
		"fim": _page_results()
	if changed:
		_scroll.scroll_vertical = 0
		_box.modulate.a = 0.0
		_box.create_tween().tween_property(_box, "modulate:a", 1.0, 0.2)


# ------------------------------------------------------------------ peças
func _head(text: String, back: String) -> void:
	var h: HBoxContainer = Style.row(12)
	h.add_child(Style.button("", "voltar", func() -> void:
		notice = ""
		if page in ["sala", "entrar"]:
			game.leave_room()
		if game.hud.visible:   # opções abertas no meio da partida
			visible = false
		else:
			show_page(back)))
	h.add_child(Style.para(text, 26, Style.INK, 800))
	_box.add_child(h)


func _title(text: String) -> void:
	_box.add_child(Style.label(text, 14, Style.DIM, 700))


## Botão grande com ícone, título e uma linha curta de explicação.
func _big(text: String, sub: String, icon_id: String, action: Callable, color: Color = Style.TEAL) -> Button:
	var b: Button = Style.button("", "", action)
	b.custom_minimum_size = Vector2(0, 72)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_stylebox_override("normal", Style.box(Color(0.06, 0.09, 0.16, 0.92), 16, Color(color, 0.65), 12, 2))
	var h: HBoxContainer = Style.row(14)
	b.add_child(h)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
	h.add_child(Style.pic(icon_id, 30, color))
	var v: VBoxContainer = Style.col(0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(Style.label(text, 20, Style.INK, 750))
	if sub != "":
		var l: Label = Style.label(sub, 13, Style.DIM)
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.add_child(l)
	return b


## Fileira de escolhas em que só uma fica acesa.
func _choices(items: Array, current: int, action: Callable) -> void:
	var g := GridContainer.new()
	g.columns = items.size() if _wide > 420.0 or items.size() <= 3 else 2
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	_box.add_child(g)
	for i in items.size():
		var b: Button = Style.button(str(items[i]), "", action.bind(i), "Forte" if i == current else "")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(b)


func _say_notice() -> void:
	if notice != "":
		var h: HBoxContainer = Style.row(8)
		h.add_child(Style.pic("aviso", 20, Style.WARN))
		h.add_child(Style.para(notice, 15, Style.WARN, 600))
		_box.add_child(h)


# ------------------------------------------------------------------ início
func _page_home() -> void:
	var title: Label = Style.label("ULTRACÉU", 58 if _wide > 420.0 else 46, Color.WHITE, 850)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	title.add_theme_constant_override("shadow_offset_y", 3)
	_box.add_child(title)
	var sub: Label = Style.para("Monte a nave, calcule o combustível e corra pelo Sistema Solar.", 16, Color("cfd9ea"), 550)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(sub)
	_say_notice()
	var saves: Array[Dictionary] = Partidas.lista()
	var open: Array = saves.filter(func(s: Dictionary) -> bool: return not s["fim"])
	if not open.is_empty():
		var s: Dictionary = open[0]
		_box.add_child(_big("Continuar", "%s · ano %d" % [s["titulo"], s["ano"]], "ano", game.load_game.bind(s["id"]), Style.GOLD))
	_box.add_child(_big("Jogar sozinho", "Corrida contra robôs", "foguete", show_page.bind("sozinho")))
	_box.add_child(_big("Jogar com amigos", "No mesmo aparelho ou com código de sala", "tripulacao", show_page.bind("amigos"), Style.WATER))
	_box.add_child(_big("Aprender a jogar", "Missão guiada: Marte, ida e volta", "livro", game.start_guided.bind("corrida_marte"), Color("c4a5ff")))
	var h: HBoxContainer = Style.row(8)
	_box.add_child(h)
	for a: Array in [["Voo livre", "mapa", game.start_guided.bind("voo_livre")], ["Partidas", "salvar", show_page.bind("salvas")], ["Opções", "menu", show_page.bind("opcoes")]]:
		var b: Button = Style.button(a[0], a[1] if _wide > 420.0 else "", a[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)


# ------------------------------------------------------------------ preparar corrida
func _goal_cards() -> void:
	_title("DESTINO")
	var g := GridContainer.new()
	g.columns = 3 if _wide > 420.0 else 2
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	_box.add_child(g)
	var all: Dictionary = Race.goals(game.db)
	for id: String in all:
		var spec: Dictionary = all[id]
		var on: bool = id == goal
		var b: Button = Style.button("", "", func() -> void:
			goal = id
			game.room_changed()
			show_page(page))
		b.custom_minimum_size = Vector2(0, 118)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_contents = true
		b.add_theme_stylebox_override("normal", Style.box(Color("12352f") if on else Color(0.06, 0.09, 0.16, 0.92), 16, Style.TEAL if on else Style.LINE, 8, 3 if on else 1))
		var v: VBoxContainer = Style.col(4)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		b.add_child(v)
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
		var art: HBoxContainer = Style.row(3)
		art.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(art)
		for t: Dictionary in spec["targets"]:
			art.add_child(_world(str((t["bodies"] as Array)[0]), 58.0 if (spec["targets"] as Array).size() == 1 else (36.0 if (spec["targets"] as Array).size() < 4 else 26.0)))
		var l: Label = Style.label(str(spec["name"]), 16, Style.INK, 700)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		g.add_child(b)
	_box.add_child(Style.para(str(all[goal]["text"]), 14, Style.DIM))


## Globo desenhado a partir da textura do mundo.
func _world(body: String, px: float) -> TextureRect:
	var r := TextureRect.new()
	var path := "res://assets/mundos/%s.jpg" % body
	r.texture = load(path if ResourceLoader.exists(path) else "res://assets/mundos/fobos.jpg")
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.custom_minimum_size = Vector2(px, px)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://ui/globo.gdshader")
	r.material = m
	return r


func _rules_block() -> void:
	_title("ÁGUA INICIAL")
	_choices(AGUA.map(func(a: Array) -> String: return "%s · %d" % a), AGUA.map(func(a: Array) -> int: return a[1]).find(water), func(i: int) -> void:
		water = AGUA[i][1]
		game.room_changed()
		show_page(page))
	_title("DURAÇÃO MÁXIMA")
	_choices(ANOS.map(func(a: int) -> String: return "%d anos" % a), ANOS.find(limit), func(i: int) -> void:
		limit = ANOS[i]
		game.room_changed()
		show_page(page))


func config(players: Array) -> Dictionary:
	return {"goal": goal, "water": water, "limit": limit, "players": players}


func _page_solo() -> void:
	_head("Jogar sozinho", "inicio")
	_goal_cards()
	_title("RIVAIS")
	for i in rivals.size():
		_box.add_child(_seat_row(NOMES_ROBO[i], i + 1, NIVEIS[rivals[i]], func() -> void:
			rivals[i] = (int(rivals[i]) + 1) % 3
			show_page(page), func() -> void:
			rivals.remove_at(i)
			show_page(page)))
	if rivals.size() < 3:
		_box.add_child(Style.button("Pôr mais um robô", "mais", func() -> void:
			rivals.append(1)
			show_page(page)))
	_rules_block()
	_box.add_child(Style.button("Começar", "foguete", func() -> void:
		var list: Array = [{"name": Partidas.opcoes["nome"], "kind": "humano"}]
		for i in rivals.size():
			list.append({"name": NOMES_ROBO[i], "kind": "robo", "level": rivals[i]})
		game.start_match(config(list)), "Forte"))


## Linha de um lugar na mesa: cor, nome, tipo (toque troca) e remover.
func _seat_row(name_: String, index: int, kind: String, change: Callable, remove: Callable, rename: Callable = Callable()) -> PanelContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_theme_stylebox_override("panel", Style.box(Color(0.06, 0.09, 0.16, 0.92), 14, Color(CORES[index], 0.6), 8))
	var h: HBoxContainer = Style.row(10)
	card.add_child(h)
	h.add_child(Style.pic("foguete", 24, CORES[index]))
	if rename.is_valid():
		var b: Button = Style.button(name_, "", rename, "Doca")
		b.add_theme_font_size_override("font_size", 17)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)
	else:
		h.add_child(Style.para(name_, 17, Style.INK, 650))
	if change.is_valid():
		var c: Button = Style.button(kind, "trocar", change)
		c.custom_minimum_size.x = 132
		h.add_child(c)
	elif kind != "":
		h.add_child(Style.label(kind, 14, Style.DIM, 600))
	if remove.is_valid():
		h.add_child(Style.button("", "fechar", remove))
	return card


# ------------------------------------------------------------------ amigos
func _page_friends() -> void:
	_head("Jogar com amigos", "inicio")
	_say_notice()
	_box.add_child(_big("Neste aparelho", "Um joga e passa para o próximo. Funciona sem internet.", "trocar", func() -> void:
		seats = [{"name": game._room_name(str(Partidas.opcoes["nome"]), 1), "kind": "humano", "level": 1}, {"name": "Jogador 2", "kind": "humano", "level": 1}]
		show_page("aparelho")))
	_box.add_child(_big("Criar sala", "Você recebe um código para os amigos digitarem.", "mais", game.open_room, Style.WATER))
	_box.add_child(_big("Entrar com código", "Cada um joga no seu aparelho.", "mira", func() -> void:
		typed = ""
		show_page("entrar"), Style.WATER))
	if not game.rede.disponivel():
		_box.add_child(Style.para("As salas com código funcionam na versão do navegador.", 14, Style.DIM))
	_name_row()


func _name_row() -> void:
	_title("SEU NOME")
	_box.add_child(_seat_row(str(Partidas.opcoes["nome"]), 0, "", Callable(), Callable(), _rename.bind(str(Partidas.opcoes["nome"]), func(n: String) -> void:
		Partidas.opcoes["nome"] = n
		Partidas.gravar_opcoes())))


static func clean_name(text: String) -> String:
	var out := ""
	for c in text.strip_edges():
		if not c in ["[", "]", "\n", "\t", "\r"] and out.length() < 14:
			out += c
	return out


## Pede um nome. No navegador usa a caixa do próprio sistema, que abre o teclado.
func _rename(old: String, done: Callable) -> void:
	if OS.has_feature("web"):
		var typed_: String = clean_name(str(JavaScriptBridge.get_interface("UltraRede").perguntar("Nome do jogador", old)))
		if typed_ != "":
			done.call(typed_)
		show_page(page)
		return
	var edit := LineEdit.new()
	edit.text = old
	edit.max_length = 14
	edit.custom_minimum_size.y = Style.TOUCH
	_box.add_child(edit)
	edit.grab_focus()
	edit.text_submitted.connect(func(t: String) -> void:
		if clean_name(t) != "":
			done.call(clean_name(t))
		show_page(page))


func _seat_kind(s: Dictionary) -> String:
	return "Pessoa" if s["kind"] == "humano" else "Robô " + (NIVEIS[s["level"]] as String).to_lower()


func _page_local() -> void:
	_head("Neste aparelho", "amigos")
	_title("JOGADORES")
	for i in seats.size():
		var s: Dictionary = seats[i]
		_box.add_child(_seat_row(str(s["name"]), i, _seat_kind(s), func() -> void:
			if s["kind"] == "humano":
				s["kind"] = "robo"
				s["level"] = 0
			elif int(s["level"]) < 2:
				s["level"] = int(s["level"]) + 1
			else:
				s["kind"] = "humano"
			show_page(page), (func() -> void:
			seats.remove_at(i)
			show_page(page)) if seats.size() > 2 else Callable(), _rename.bind(str(s["name"]), func(n: String) -> void: s["name"] = n)))
	if seats.size() < 4:
		_box.add_child(Style.button("Pôr mais um", "mais", func() -> void:
			seats.append({"name": "Jogador %d" % (seats.size() + 1), "kind": "humano", "level": 1})
			show_page(page)))
	_goal_cards()
	_rules_block()
	_box.add_child(Style.button("Começar", "foguete", func() -> void: game.start_match(config(seats)), "Forte"))


# ------------------------------------------------------------------ sala
func _page_room() -> void:
	_head("Sala", "amigos")
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Style.box(Color(0.06, 0.09, 0.16, 0.95), 18, Style.WATER, 14, 2))
	_box.add_child(card)
	var v: VBoxContainer = Style.col(8)
	card.add_child(v)
	var code: Label = Style.label(" ".join(game.rede.codigo.split("")) if status == "aberta" or not game.rede.mesa else "· · · · ·", 46, Style.GOLD, 850)
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(code)
	var tip: Label = Style.para({"abrindo": "Abrindo a sala…", "aberta": "Diga o código aos amigos ou mande o link.", "ligando": "Ligando à sala…", "dentro": "Você está na sala. Quem criou começa a partida."}.get(status, ""), 15, Style.DIM)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tip)
	if game.rede.mesa and status == "aberta":
		var b: Button = Style.button("Copiar o link da sala", "salvar", Callable())
		b.pressed.connect(func() -> void:
			b.text = "Link copiado" if game.rede.copiar(game.rede.link()) else game.rede.link())
		v.add_child(b)
	if game.rede.mesa:   # também no alto, para não precisar rolar até o fim
		var top: Button = Style.button("Começar", "foguete", game.start_room, "Forte")
		top.disabled = seats.size() < 2 or status != "aberta"
		_box.get_child(0).add_child(top)
	_say_notice()
	_title("JOGADORES")
	for i in seats.size():
		var s: Dictionary = seats[i]
		var tag: String = _seat_kind(s) if s["kind"] == "robo" else ("você" if i == game.my_seat else ("criou a sala" if i == 0 else ("fora da sala" if bool(s.get("away", false)) else "na sala")))
		var mine: bool = game.rede.mesa
		_box.add_child(_seat_row(str(s["name"]), i, tag, (func() -> void:
			s["level"] = (int(s["level"]) + 1) % 3
			game.room_changed()
			show_page(page)) if mine and s["kind"] == "robo" else Callable(), game.remove_seat.bind(i) if mine and i > 0 and not game.resuming else Callable()))
	if not game.rede.mesa:
		_box.add_child(Style.para("Destino: %s. Água inicial: %d. Até %d anos." % [Race.goals(game.db)[goal]["name"], water, limit], 15, Style.INK))
		return
	if game.resuming:
		_box.add_child(Style.para("Partida salva: peça a cada um para entrar com o mesmo nome. Quem faltar será jogado por um robô.", 15, Style.DIM))
	else:
		if seats.size() < 4:
			_box.add_child(Style.button("Pôr um robô", "mais", func() -> void:
				seats.append({"name": NOMES_ROBO[seats.filter(func(s: Dictionary) -> bool: return s["kind"] == "robo").size() % 3], "kind": "robo", "level": 1})
				game.room_changed()
				show_page(page)))
		_goal_cards()
		_rules_block()
	var go: Button = Style.button("Começar", "foguete", game.start_room, "Forte")
	go.disabled = seats.size() < 2 or status != "aberta"
	_box.add_child(go)


## Teclado próprio: só letras que valem num código, grandes para o dedo.
func _page_join() -> void:
	_head("Entrar com código", "amigos")
	var shown: Label = Style.label(" ".join((typed + "·····").left(5).split("")), 50, Style.GOLD, 850)
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(shown)
	_say_notice()
	var g := GridContainer.new()
	g.columns = 8 if _wide > 420.0 else 6
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	_box.add_child(g)
	for c in Rede.LETRAS:
		var b: Button = Style.button(c, "", _type.bind(c))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 20)
		g.add_child(b)
	var del: Button = Style.button("", "voltar", func() -> void:
		typed = typed.left(-1)
		show_page(page))
	del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_child(del)
	var go: Button = Style.button("Entrar na sala", "certo", func() -> void: game.join_room(typed), "Forte")
	go.disabled = typed.length() < 5
	_box.add_child(go)
	_name_row()


func _type(c: String) -> void:
	notice = ""
	if typed.length() < 5:
		typed += c
	show_page(page)


func _unhandled_key_input(e: InputEvent) -> void:
	if visible and page == "entrar" and e is InputEventKey and (e as InputEventKey).pressed:
		var c: String = char((e as InputEventKey).unicode).to_upper()
		if (e as InputEventKey).keycode == KEY_BACKSPACE:
			typed = typed.left(-1)
			show_page(page)
		elif c != "" and Rede.LETRAS.contains(c):
			_type(c)


# ------------------------------------------------------------------ partidas salvas
func _page_saves() -> void:
	_head("Partidas salvas", "inicio")
	var saves: Array[Dictionary] = Partidas.lista()
	_box.add_child(Style.para("O jogo salva sozinho neste aparelho, a cada jogada." if not saves.is_empty() else "Nenhuma partida ainda. O jogo salva sozinho neste aparelho, a cada jogada.", 15, Style.DIM))
	for s in saves:
		var h: HBoxContainer = Style.row(8)
		_box.add_child(h)
		var when: Dictionary = Time.get_datetime_dict_from_unix_time(int(s["quando"]) + int(Time.get_time_zone_from_system()["bias"]) * 60)
		h.add_child(_big(str(s["titulo"]), "%s · %02d/%02d %02d:%02d · %s" % ["Terminada" if s["fim"] else "Ano %d" % s["ano"], when["day"], when["month"], when["hour"], when["minute"], ", ".join(PackedStringArray(s["nomes"]))], "ano" if not s["fim"] else "certo", game.load_game.bind(s["id"])))
		var id: String = s["id"]
		h.add_child(Style.button("Apagar?" if _ask == id else "", "" if _ask == id else "fechar", func() -> void:
			if _ask == id:
				Partidas.apagar(id)
				_ask = ""
			else:
				_ask = id
			show_page(page), "Ouro" if _ask == id else ""))


# ------------------------------------------------------------------ opções
func _option(title_: String, key: String, items: Array) -> void:
	_title(title_)
	_choices(items, int(Partidas.opcoes[key]), func(i: int) -> void:
		Partidas.opcoes[key] = i
		Partidas.gravar_opcoes()
		game.apply_options()
		show_page(page))


func _page_options() -> void:
	_head("Opções", "inicio")
	_name_row()
	_option("CENAS DE VOO", "cenas", ["De todos", "Só minhas", "Nenhuma"])
	_option("ROBÔS", "ritmo", ["Com calma", "Normal", "Rápidos"])
	_option("TAMANHO DA INTERFACE", "texto", ["Menor", "Padrão", "Maior"])
	_option("QUALIDADE DA IMAGEM", "qualidade", ["Automática", "Alta", "Leve"])
	_title("MARGEM DE SEGURANÇA")
	_choices(["Começa desligada", "Começa ligada"], 1 if Partidas.opcoes["margem"] else 0, func(i: int) -> void:
		Partidas.opcoes["margem"] = i == 1
		Partidas.gravar_opcoes()
		show_page(page))
	_box.add_child(Style.para("Versão %s" % ProjectSettings.get_setting("application/config/version", ""), 13, Style.DIM))


# ------------------------------------------------------------------ durante a partida
func ask_pass(who: int, action: Callable) -> void:
	pass_action = action
	seats = [{"i": who}]
	show_page("passar")


func _page_pass() -> void:
	var who: int = int(seats[0]["i"])
	_box.add_child(Style.pic("foguete", 90, CORES[who]))
	var l: Label = Style.para("Vez de %s" % game.state.players[who].name, 34, CORES[who], 800)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(l)
	var t: Label = Style.para("Passe o aparelho. Ano %d." % game.state.year, 17, Style.DIM)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(t)
	_box.add_child(Style.button("Estou pronto", "certo", func() -> void:
		visible = false
		pass_action.call(), "Forte"))


func _page_results() -> void:
	var st: GameState = game.state
	var won: Array[int] = Race.winners(st)
	var names: Array = won.map(func(i: int) -> String: return st.players[i].name)
	var t: Label = Style.para("%s venceu!" % names[0] if won.size() == 1 else "Empate: %s" % " e ".join(PackedStringArray(names)), 36, CORES[won[0]], 850)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(t)
	var sub: Label = Style.para("%s · %d anos" % [Race.goals(game.db)[st.goal]["name"], st.year], 16, Style.DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(sub)
	var pos := 1
	for i in Race.ranking(st):
		var p: PlayerState = st.players[i]
		var info: String = "completou no ano %d" % p.finished if p.finished > 0 else Texts.plural(p.delivered.size(), "amostra entregue", "amostras entregues")
		_box.add_child(_big("%dº  %s" % [pos, p.name], "%s · %d de água%s" % [info, p.water, " · perdeu %s" % Texts.plural(p.losses, "nave", "naves") if p.losses > 0 else ""], "certo" if won.has(i) else "foguete", Callable(), CORES[i]))
		pos += 1
	if not game.rede.ativa:
		_box.add_child(Style.button("Jogar de novo", "recomecar", game.rematch, "Forte"))
	elif game.rede.mesa:
		_box.add_child(Style.button("Outra partida com a sala", "recomecar", game.back_to_room, "Forte"))
	_box.add_child(Style.button("Ver o mapa", "mapa", func() -> void: visible = false))
	_box.add_child(Style.button("Menu inicial", "menu", game.go_to_menu))
