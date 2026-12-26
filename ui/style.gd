class_name Style extends RefCounted
## Aparência da interface: cores, fontes, ícones e peças prontas.
## Tudo é pensado para o dedo: alvo mínimo de 44 pontos.

const TOUCH := 48.0
const INK := Color("eaf1fb")
const DIM := Color("93a3bf")
const PANEL := Color(0.043, 0.067, 0.125, 0.96)
const RAISED := Color("16213a")
const LINE := Color("2b3a59")
const TEAL := Color("5ee0c0")
const GOLD := Color("ffe08a")
const WARN := Color("f8b26a")
const WATER := Color("6cc4ff")
const DANGER := Color("ff8d8d")
const TYPE_COLORS := {
	"tripulacao": Color("6cc4ff"), "propulsor": Color("f8b26a"),
	"gerador": Color("7be08f"), "carga": Color("b3bfd2"),
}
const TYPE_NAMES := {"tripulacao": "Tripulação", "propulsor": "Propulsor", "gerador": "Gerador", "carga": "Carga"}

const ICONS := {
	"agua": "<path d='M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z'/>",
	"queima": "<path d='M12 2c1 4 6 7 6 12a6 6 0 0 1-12 0c0-2 1-4 2.500-5 0 2 1 3 2 3 1-3 0-6 1.500-10z'/>",
	"dado": "<rect x='4' y='4' width='16' height='16' rx='3'/><circle cx='9' cy='9' r='1.200'/><circle cx='15' cy='15' r='1.200'/><circle cx='15' cy='9' r='1.200'/><circle cx='9' cy='15' r='1.200'/>",
	"radiacao": "<circle cx='12' cy='12' r='2'/><path d='M9.500 7.700L7 3.400a10 10 0 0 0-5 8.600h5a5 5 0 0 1 2.500-4.300zM14.500 7.700L17 3.400a10 10 0 0 1 5 8.600h-5a5 5 0 0 0-2.500-4.300zM9.500 16.300L7 20.600a10 10 0 0 0 10 0l-2.500-4.300a5 5 0 0 1-5 0z'/>",
	"hangar": "<path d='M15 6a4.500 4.500 0 0 0-6 5.500L3 17.500 6.500 21l6-6A4.500 4.500 0 0 0 18 9l-3 3-3-3z'/>",
	"renda": "<path d='M9 4c3 4 5 6.500 5 9a5 5 0 0 1-10 0c0-2.500 2-5 5-9zM19 5v6M16 8h6'/>",
	"ano": "<path d='M5 5l9 7-9 7zM18 5v14'/>",
	"menu": "<path d='M4 7h16M4 12h16M4 17h16'/>",
	"extrair": "<path d='M12 13v8M8 21h8M9 13h6l-3-4zM5 5c2-2 12-2 14 0M12 3v6'/>",
	"fechar": "<path d='M6 6l12 12M18 6L6 18'/>",
	"mapa": "<path d='M12 21s-7-6-7-11a7 7 0 0 1 14 0c0 5-7 11-7 11z'/><circle cx='12' cy='10' r='2.500'/>",
	"massa": "<circle cx='12' cy='6' r='2.500'/><path d='M7 9h10l3 11H4z'/>",
	"empuxo": "<path d='M6 12l6-7 6 7M6 19l6-7 6 7'/>",
	"gravidade": "<path d='M12 3v11M7 10l5 5 5-5M4 20h16'/>",
	"escudo": "<path d='M12 3l8 3v6c0 5-4 8-8 9-4-1-8-4-8-9V6z'/>",
	"raio": "<path d='M13 2L5 14h6l-1 8 9-12h-6z'/>",
	"salvar": "<path d='M12 3v11M7 10l5 5 5-5M4 16v4h16v-4'/>",
	"carregar": "<path d='M12 15V4M7 8l5-5 5 5M4 16v4h16v-4'/>",
	"recomecar": "<path d='M5 12a7 7 0 1 0 2.500-5.400M4 3l3.500 3.600L4 10'/>",
	"livro": "<path d='M5 4h11a3 3 0 0 1 3 3v13H8a3 3 0 0 1-3-3zM5 17a3 3 0 0 1 3-3h11M9 8h6'/>",
	"foguete": "<path d='M12 2c4 3 5 7 5 11l-2 4H9l-2-4c0-4 1-8 5-11zM8 16l-3 5M16 16l3 5M12 18v4'/><circle cx='12' cy='10' r='1.800'/>",
	"menos": "<path d='M5 12h14'/>",
	"mais": "<path d='M12 5v14M5 12h14'/>",
	"voltar": "<path d='M15 5l-7 7 7 7'/>",
	"trofeu": "<path d='M7 4h10v5a5 5 0 0 1-10 0zM7 6H4c0 3 1 4 3 4M17 6h3c0 3-1 4-3 4M12 14v4M8 20h8'/>",
	"certo": "<path d='M4 13l5 5L20 6'/>",
	"aviso": "<path d='M12 3l10 18H2zM12 10v5M12 17.500v.500'/>",
	"info": "<circle cx='12' cy='12' r='9'/><path d='M12 11v6M12 7v.500'/>",
	"mira": "<circle cx='12' cy='12' r='7'/><path d='M12 2v6M12 16v6M2 12h6M16 12h6'/>",
	"tripulacao": "<circle cx='12' cy='8' r='4'/><path d='M4 21c0-5 4-7 8-7s8 2 8 7'/>",
	"trocar": "<path d='M4 8h14l-4-4M20 16H6l4 4'/>",
}

static var _icons: Dictionary = {}
static var _fonts: Dictionary = {}


static func font(weight: int) -> Font:
	if not _fonts.has(weight):
		var f := FontVariation.new()
		f.base_font = load("res://assets/fontes/Exo2.ttf")
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[weight] = f
	return _fonts[weight]


static func icon(id: String) -> Texture2D:
	if not _icons.has(id):
		var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24' fill='none' stroke='#ffffff' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'>%s</svg>" % ICONS[id]
		var img := Image.new()
		img.load_svg_from_string(svg, 4.0)
		img.generate_mipmaps()
		_icons[id] = ImageTexture.create_from_image(img)
	return _icons[id]


static func box(fill: Color, radius: int = 12, border: Color = Color.TRANSPARENT, pad: float = 12.0, width: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(width)
	return s


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = font(500)
	t.default_font_size = 15
	t.set_color("font_color", "Label", INK)
	t.set_font("normal_font", "RichTextLabel", font(500))
	t.set_font("bold_font", "RichTextLabel", font(750))
	t.set_color("default_color", "RichTextLabel", INK)
	t.set_font_size("normal_font_size", "RichTextLabel", 15)
	t.set_font_size("bold_font_size", "RichTextLabel", 15)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 16, LINE))
	_button_type(t, "Button", RAISED, INK, LINE)
	for kind: Array in [["Forte", TEAL, Color("04231c")], ["Ouro", GOLD, Color("2b2104")]]:
		t.set_type_variation(kind[0], "Button")
		_button_type(t, kind[0], kind[1], kind[2], Color.TRANSPARENT)
	t.set_type_variation("Doca", "Button")
	_button_type(t, "Doca", Color(1, 1, 1, 0.0), INK, Color.TRANSPARENT)
	t.set_font_size("font_size", "Doca", 13)
	t.set_constant("h_separation", "Doca", 2)
	var slim := StyleBoxFlat.new()
	slim.bg_color = Color(1, 1, 1, 0.18)
	slim.set_corner_radius_all(3)
	slim.content_margin_left = 3
	slim.content_margin_right = 3
	for part in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(part, "VScrollBar", slim)
	t.set_stylebox("scroll", "VScrollBar", StyleBoxEmpty.new())
	return t


static func _button_type(t: Theme, kind: String, fill: Color, ink: Color, border: Color) -> void:
	t.set_stylebox("normal", kind, box(fill, 12, border, 10))
	t.set_stylebox("hover", kind, box(fill.lightened(0.1) if fill.a > 0.0 else Color(1, 1, 1, 0.08), 12, border, 10))
	t.set_stylebox("pressed", kind, box(fill.darkened(0.2) if fill.a > 0.0 else Color(1, 1, 1, 0.16), 12, border, 10))
	t.set_stylebox("disabled", kind, box(Color(fill, fill.a * 0.35), 12, Color(border, border.a * 0.5), 10))
	t.set_stylebox("focus", kind, StyleBoxEmpty.new())
	t.set_font("font", kind, font(650))
	t.set_font_size("font_size", kind, 16)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		t.set_color(c, kind, ink)
	for c in ["font_disabled_color", "icon_disabled_color"]:
		t.set_color(c, kind, Color(ink, 0.4))
	t.set_constant("icon_max_width", kind, 22)


# ------------------------------------------------------------------ peças prontas
static func label(text: String, size: int = 15, color: Color = INK, weight: int = 500) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_font_override("font", font(weight))
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Texto que quebra linha na largura do pai.
static func para(text: String, size: int = 15, color: Color = INK, weight: int = 500) -> Label:
	var l: Label = label(text, size, color, weight)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func pic(id: String, size: float = 20.0, color: Color = INK) -> TextureRect:
	var r := TextureRect.new()
	r.texture = icon(id)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.custom_minimum_size = Vector2(size, size)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.modulate = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func button(text: String, icon_id: String, action: Callable, kind: String = "") -> Button:
	var b := Button.new()
	b.text = text
	if icon_id != "":
		b.icon = icon(icon_id)
	b.theme_type_variation = kind
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.custom_minimum_size = Vector2(TOUCH, TOUCH)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	if text == "":
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if kind == "Doca":
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	if action.is_valid():
		b.pressed.connect(action)
	b.button_down.connect(squeeze.bind(b, 0.95))
	b.button_up.connect(squeeze.bind(b, 1.0))
	return b


## Resposta ao toque: o botão afunda e volta.
static func squeeze(c: Control, to: float) -> void:
	if not c.is_inside_tree():
		return
	c.pivot_offset = c.size * 0.5
	c.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(c, "scale", Vector2(to, to), 0.12)


static func row(gap: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


static func col(gap: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Número com ícone: a unidade básica de leitura do jogo.
static func stat(icon_id: String, text: String, color: Color = INK, size: int = 16) -> HBoxContainer:
	var h: HBoxContainer = row(3)
	h.add_child(pic(icon_id, size + 3.0, color))
	h.add_child(label(text, size, INK, 700))
	return h


static func clear(c: Node) -> void:
	for child in c.get_children():
		c.remove_child(child)
		child.queue_free()
