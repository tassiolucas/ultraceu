class_name MapView extends Node2D
## Desenha o mapa (grafo do pacote) e devolve cliques em espaços.
## Arrastar move a câmera; a roda do mouse aproxima.

signal node_clicked(id: String)
signal node_hovered(id: String)

const UNIT := 112.0
const COL_BG := Color("0a0f1e")
const COL_LINE := Color("3b4a66")
const COL_TEXT := Color("cbd5e0")
const COL_ROUTE := Color("7df9c4")
const COL_ORBIT := Color("e2e8f0")
const COL_BURN := Color("f6ad55")
const COL_LANDER := Color("fc8181")
const COL_HUB := Color("4fd1c5")
const COL_HAZARD := Color("f6e05e")
const COL_RAD := Color("b794f4")
const COL_FLYBY := Color("68d391")
const CLASS_COLORS := {
	"carbono": Color("64748b"), "silicato": Color("c9a66b"),
	"metal": Color("a8b8cc"), "basalto": Color("b5651d"),
}
const ALWAYS_LABELED := ["orbita", "polo", "lagrange", "sitio", "limite", "sobrevoo", "cinturao"]

var db: ContentDB
var reach: Dictionary = {}       # id -> Flight.Leg (melhor rota até lá neste ano)
var route: Array[String] = []    # espaços da rota em prévia
var selected: String = ""
var ship_node: String = ""
var base_node: String = ""
var camera: Camera2D
var hint_node: String = ""   # espaço que a missão manda clicar

var _time := 0.0
var _stars: Array[Vector3] = []

var _font: Font
var _dragging := false
var _drag_dist := 0.0
var _hover := ""


func _ready() -> void:
	_font = ThemeDB.fallback_font
	camera = Camera2D.new()
	camera.position = Vector2(1.45, 3.3) * UNIT
	camera.zoom = Vector2(0.82, 0.82)
	add_child(camera)
	camera.make_current()
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for i in 700:
		_stars.append(Vector3(r.randf_range(-17.0, 21.0) * UNIT, r.randf_range(-5.0, 12.0) * UNIT, r.randf()))


func _process(delta: float) -> void:
	if hint_node != "":
		_time += delta
		queue_redraw()


func pos_of(id: String) -> Vector2:
	return db.map.nodes[id]["pos"] * UNIT


func center_on(id: String) -> void:
	camera.position = pos_of(id)


# ------------------------------------------------------------------ entrada
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(1.12)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(1.0 / 1.12)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_drag_dist = 0.0
			else:
				_dragging = false
				if _drag_dist < 8.0:
					var id: String = _node_at(_world_mouse())
					if id != "":
						node_clicked.emit(id)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			_drag_dist += mm.relative.length()
			camera.position -= mm.relative / camera.zoom.x
		else:
			var id: String = _node_at(_world_mouse())
			if id != _hover:
				_hover = id
				node_hovered.emit(id)
				queue_redraw()


func _world_mouse() -> Vector2:
	var m: Vector2 = get_viewport().get_mouse_position() - get_viewport_rect().size / 2.0
	return camera.position + m / camera.zoom.x


func _zoom_by(factor: float) -> void:
	var m: Vector2 = get_viewport().get_mouse_position() - get_viewport_rect().size / 2.0
	var world: Vector2 = camera.position + m / camera.zoom.x
	var z: float = clampf(camera.zoom.x * factor, 0.35, 2.6)
	camera.zoom = Vector2(z, z)
	camera.position = world - m / z
	queue_redraw()


func _node_at(world: Vector2) -> String:
	var best := ""
	var best_d := 24.0
	for id: String in db.map.nodes:
		var d: float = world.distance_to(pos_of(id))
		if d < best_d:
			best_d = d
			best = id
	return best


# ------------------------------------------------------------------ desenho
func _draw() -> void:
	if db == null:
		return
	var g: MapGraph = db.map
	_draw_backdrop(g)
	for banner: Dictionary in g.meta.get("banners", []):
		var bp: Array = banner["pos"]
		_text(Vector2(float(bp[0]), float(bp[1])) * UNIT, str(banner["text"]), 24, Color(1, 1, 1, 0.17), 420.0)
	for e in g.edges:
		var a: Vector2 = pos_of(e["a"])
		var b: Vector2 = pos_of(e["b"])
		if e["aerobrake"]:
			var col: Color = COL_HAZARD.darkened(0.3)
			draw_dashed_line(a, b, col, 2.0, 7.0)
			_arrow(a.lerp(b, 0.62), (b - a).normalized(), col)
		else:
			draw_line(a, b, COL_LINE, 2.5, true)
	for i in range(route.size() - 1):
		draw_line(pos_of(route[i]), pos_of(route[i + 1]), COL_ROUTE, 6.0, true)
	for id: String in g.nodes:
		_draw_node(g.nodes[id])
	if base_node != "":
		var bp2: Vector2 = pos_of(base_node) + Vector2(22, -22)
		draw_rect(Rect2(bp2 - Vector2(7, 7), Vector2(14, 14)), COL_BG)
		draw_rect(Rect2(bp2 - Vector2(7, 7), Vector2(14, 14)), COL_HUB, false, 2.0)
		draw_line(bp2 - Vector2(13, 0), bp2 + Vector2(13, 0), COL_HUB, 2.0)
	if ship_node != "":
		var sp: Vector2 = pos_of(ship_node) + Vector2(-22, -22)
		draw_colored_polygon(PackedVector2Array([sp + Vector2(0, -11), sp + Vector2(7, 8), sp + Vector2(-7, 8)]), Color.WHITE)
		draw_colored_polygon(PackedVector2Array([sp + Vector2(-4, 8), sp + Vector2(4, 8), sp + Vector2(0, 15)]), COL_BURN)


func _draw_node(n: Dictionary) -> void:
	var p: Vector2 = n["pos"] * UNIT
	var id: String = n["id"]
	var kind: String = n["kind"]
	if reach.has(id):
		draw_circle(p, 18.0, Color(COL_ROUTE, 0.16))
		draw_arc(p, 18.0, 0.0, TAU, 36, COL_ROUTE, 2.0, true)
	if id == selected:
		draw_arc(p, 23.0, 0.0, TAU, 36, Color("faf089"), 2.5, true)
	match kind:
		"orbita":
			draw_circle(p, 9.0, COL_BG)
			draw_arc(p, 9.0, 0.0, TAU, 28, COL_ORBIT, 2.5, true)
		"queima":
			draw_circle(p, 8.0, COL_BURN)
		"pouso":
			var tri := PackedVector2Array([p + Vector2(-9, -7), p + Vector2(9, -7), p + Vector2(0, 9)])
			if str(n["lander"]) == "inteiro":
				draw_colored_polygon(tri, COL_LANDER)
			else:
				draw_colored_polygon(tri, COL_BG)
				tri.append(tri[0])
				draw_polyline(tri, COL_LANDER, 2.0, true)
		"polo", "lagrange":
			draw_circle(p, 10.0, COL_BURN if int(n["burn"]) > 0 else COL_BG)
			draw_arc(p, 10.0, 0.0, TAU, 28, COL_HUB, 2.5, true)
			draw_circle(p, 3.5, COL_HUB)
		"hohmann":
			draw_circle(p, 8.0, COL_BG)
			draw_arc(p, 8.0, 0.0, TAU, 24, COL_ORBIT, 1.5, true)
			draw_line(p + Vector2(-5, -5), p + Vector2(5, 5), COL_ORBIT, 1.5, true)
			draw_line(p + Vector2(-5, 5), p + Vector2(5, -5), COL_ORBIT, 1.5, true)
		"aerofreio":
			var warn := PackedVector2Array([p + Vector2(0, -10), p + Vector2(10, 8), p + Vector2(-10, 8)])
			draw_colored_polygon(warn, COL_BG)
			warn.append(warn[0])
			draw_polyline(warn, COL_HAZARD, 2.0, true)
			draw_line(p + Vector2(0, -3), p + Vector2(0, 3), COL_HAZARD, 2.0)
		"cinturao":
			draw_circle(p, 9.0, COL_RAD.darkened(0.55))
			draw_arc(p, 9.0, 0.0, TAU, 28, COL_RAD, 2.0, true)
			draw_arc(p, 4.0, 0.0, TAU, 16, COL_RAD, 1.5, true)
		"sobrevoo":
			draw_circle(p, 11.0, COL_FLYBY)
			_text(p + Vector2(0, 4), "+%d" % int(n["flyby"]), 12, COL_BG, 30.0)
		"sitio":
			_draw_site(p, n["site"])
		_:
			draw_circle(p, 5.0, COL_LINE.lightened(0.3))
	if id == hint_node:
		var pulse: float = 27.0 + 4.0 * sin(_time * 5.0)
		draw_arc(p, pulse, 0.0, TAU, 40, Color("faf089"), 3.5, true)
		draw_arc(p, pulse + 7.0, 0.0, TAU, 40, Color(0.98, 0.94, 0.54, 0.35), 2.0, true)
	var labeled: bool = id == _hover or id == selected or camera.zoom.x >= 1.4
	if not labeled and kind in ALWAYS_LABELED:
		labeled = camera.zoom.x >= 0.62 or kind == "polo" or kind == "orbita"
	if labeled:
		_label(p, str(n["name"]), str(n["label"]), kind == "sitio")
	if reach.has(id):
		var leg: Flight.Leg = reach[id]
		draw_string(_font, p + Vector2(15, -12), str(leg.spent()), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COL_ROUTE)


## Céu, Sol, órbitas e os discos dos mundos: é cenário, não entra nas regras.
func _draw_backdrop(g: MapGraph) -> void:
	for s in _stars:
		draw_circle(Vector2(s.x, s.y), 0.8 + s.z * 1.3, Color(1, 1, 1, 0.12 + s.z * 0.4))
	if g.meta.has("sun"):
		var sp: Array = g.meta["sun"]
		var sun: Vector2 = Vector2(float(sp[0]), float(sp[1])) * UNIT
		for k in 6:
			draw_circle(sun, (3.3 - float(k) * 0.45) * UNIT, Color(1.0, 0.75, 0.3, 0.035 + float(k) * 0.02))
		draw_circle(sun, 0.9 * UNIT, Color("fbd38d"))
		for radius: float in g.meta.get("orbits", []):
			draw_arc(sun, radius * UNIT, -0.62, 0.62, 96, Color(0.6, 0.75, 1.0, 0.13), 1.5, true)
	for disc: Dictionary in g.meta.get("discs", []):
		var dp: Array = disc["pos"]
		var c: Vector2 = Vector2(float(dp[0]), float(dp[1])) * UNIT
		var rad: float = float(disc["r"]) * UNIT
		var col := Color(str(disc["color"]))
		draw_circle(c, rad + 10.0, Color(Color(str(disc["glow"])), 0.10))
		draw_circle(c, rad, col.darkened(0.45))
		draw_circle(c - Vector2(rad * 0.10, rad * 0.10), rad * 0.9, col.darkened(0.2))
		draw_circle(c - Vector2(rad * 0.22, rad * 0.22), rad * 0.68, col)
		draw_arc(c, rad, PI * 1.05, PI * 1.75, 48, Color(Color(str(disc["glow"])), 0.6), 2.0, true)


func _draw_site(p: Vector2, site: Dictionary) -> void:
	var hexagon := PackedVector2Array()
	for k in 6:
		hexagon.append(p + Vector2.from_angle(TAU * float(k) / 6.0 + PI / 6.0) * 16.0)
	var col: Color = CLASS_COLORS.get(str(site.get("class", "")), Color.GRAY)
	draw_colored_polygon(hexagon, col)
	hexagon.append(hexagon[0])
	draw_polyline(hexagon, Color(1, 1, 1, 0.75), 1.5, true)
	_text(p + Vector2(0, 5), str(int(site.get("size", 1))), 14, Color.WHITE, 30.0)
	var drops: int = int(site.get("water", 0))
	for k in drops:
		draw_circle(p + Vector2((float(k) - float(drops - 1) / 2.0) * 7.0, 20.0), 2.6, Color("63b3ed"))


## Nome do espaço, com tamanho constante na tela e do lado pedido pelo mapa.
func _label(p: Vector2, text: String, side: String, is_site: bool) -> void:
	var size: int = int(clampf(12.0 / camera.zoom.x, 12.0, 22.0))
	var w: float = 260.0 * float(size) / 12.0
	match side:
		"l":
			draw_string(_font, p + Vector2(-w - 16.0, 5.0), text, HORIZONTAL_ALIGNMENT_RIGHT, w, size, COL_TEXT)
		"tl":
			draw_string(_font, p + Vector2(-w - 12.0, -14.0), text, HORIZONTAL_ALIGNMENT_RIGHT, w, size, COL_TEXT)
		"tr":
			draw_string(_font, p + Vector2(12.0, -14.0), text, HORIZONTAL_ALIGNMENT_LEFT, w, size, COL_TEXT)
		"r":
			draw_string(_font, p + Vector2(16.0, 5.0), text, HORIZONTAL_ALIGNMENT_LEFT, w, size, COL_TEXT)
		_:
			_text(p + Vector2(0, (24.0 if is_site else 16.0) + float(size)), text, size, COL_TEXT, w)


func _text(center: Vector2, text: String, size: int, color: Color, width: float) -> void:
	draw_string(_font, center - Vector2(width / 2.0, 0), text, HORIZONTAL_ALIGNMENT_CENTER, width, size, color)


func _arrow(at: Vector2, dir: Vector2, color: Color) -> void:
	var side: Vector2 = dir.orthogonal() * 5.0
	draw_colored_polygon(PackedVector2Array([at + dir * 8.0, at - dir * 4.0 + side, at - dir * 4.0 - side]), color)
