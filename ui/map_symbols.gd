class_name MapSymbols extends Node2D
## Símbolos, nomes e rota em destaque por cima do mapa. Só é redesenhado quando
## a câmera ou o estado mudam; parado, o mapa reaproveita a mesma imagem.

var map: MapView


func _draw() -> void:
	if map == null:
		return
	var g: MapGraph = map.db.map
	var on_route: Dictionary = {}
	for i in range(map.route.size() - 1):
		on_route["%s|%s" % [map.route[i], map.route[i + 1]]] = true
		on_route["%s|%s" % [map.route[i + 1], map.route[i]]] = true
	var far: float = clampf(60.0 / map.apparent(), 0.45, 1.0)
	for i in g.edges.size():
		var e: Dictionary = g.edges[i]
		var lit: bool = on_route.has("%s|%s" % [e["a"], e["b"]])
		if not lit and not e["aerobrake"]:
			continue   # as rotas comuns são fitas na cena 3D
		if not map._screen.has(e["a"]) or not map._screen.has(e["b"]):
			continue
		var pts := PackedVector2Array()
		for q in map._curves[i]:
			if not map._camera.is_position_behind(q):
				pts.append(map._camera.unproject_position(q))
		if pts.size() < 2:
			continue
		var dim: float = 0.2 if map._hidden.has(e["a"]) or map._hidden.has(e["b"]) else 1.0
		if lit:
			draw_polyline(pts, Color(MapView.COL_ROUTE, 0.25), 11.0 * far, true)
			draw_polyline(pts, MapView.COL_ROUTE, 4.5 * far, true)
		elif e["aerobrake"]:
			var col := Color(MapView.COL_HAZARD, 0.6 * dim)
			draw_dashed_line(pts[0], pts[1], col, 1.8 * far, 6.0)
			if map.apparent() < 70.0 and dim == 1.0:
				_arrow(pts[0].lerp(pts[1], 0.62), (pts[1] - pts[0]).normalized(), col)
	var s: float = map._symbol_scale()
	for id: String in map._screen:
		if map._hidden.has(id):
			continue
		draw_set_transform(map._screen[id], 0.0, Vector2(s, s))
		_draw_node(g.nodes[id])
	draw_set_transform(Vector2.ZERO)
	_draw_labels()
	if map.base_node != "" and map._screen.has(map.base_node) and not map._hidden.has(map.base_node):
		var c: Vector2 = map._screen[map.base_node] + Vector2(-20, -16)
		draw_rect(Rect2(c - Vector2(6, 6), Vector2(12, 12)), MapView.COL_BG)
		draw_rect(Rect2(c - Vector2(6, 6), Vector2(12, 12)), MapView.COL_HUB, false, 2.0)
		draw_line(c - Vector2(12, 0), c + Vector2(12, 0), MapView.COL_HUB, 2.0)


func _draw_labels() -> void:
	var taken: Array[Rect2] = [map.ship_rect()]
	for id: String in map._bodies:
		var b: Dictionary = map._bodies[id]
		if str(b["name"]) == "" or map._camera.is_position_behind(b["pos"]):
			continue
		var top: Vector2 = map._camera.unproject_position(b["pos"] + map._camera.basis.y * float(b["r"]) * 1.12)
		var size: int = 19 if map.apparent() < 90.0 else 15
		var w: float = map._font.get_string_size(str(b["name"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		_put(str(b["name"]).to_upper(), top + Vector2(-w / 2.0, -6), size, Color("ffe9b8"))
		taken.append(Rect2(top + Vector2(-w / 2.0, -6.0 - size), Vector2(w, size + 4)))
	var order: Array[String] = []
	for id: String in map._screen:
		if not map._hidden.has(id):
			order.append(id)
	var rank := func(id: String) -> int:
		if id == map.selected or id == map.hint_node or id == map._hover:
			return 0
		return {"sitio": 1, "orbita": 2, "polo": 3, "lagrange": 4, "sobrevoo": 4, "cinturao": 5, "limite": 5}.get(str(map.db.map.nodes[id]["kind"]), 9)
	order.sort_custom(func(a: String, b: String) -> bool: return rank.call(a) < rank.call(b))
	var s: float = map._symbol_scale()
	var limit: int = 1 if map.apparent() > 100.0 else (3 if map.apparent() > 62.0 else 5)
	if map.compact:   # em tela pequena, menos nomes; tocar no símbolo mostra o resto
		limit = 0 if map.apparent() > 110.0 else (2 if map.apparent() > 50.0 else 5)
	var marks: Array[Rect2] = []   # os nomes também não cobrem os símbolos vizinhos
	for id in order:
		marks.append(Rect2(map._screen[id] - Vector2(11, 11) * s, Vector2(22, 22) * s))
	for id in order:
		var r: int = rank.call(id)
		if r > limit:
			break
		var n: Dictionary = map.db.map.nodes[id]
		var size: int = 14 if r == 0 else 12
		var text: String = str(n["name"])
		var w: float = map._font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var p: Vector2 = map._screen[id]
		var gap: float = 20.0 * s
		# Tenta à direita, à esquerda, embaixo e em cima; se nada couber, omite.
		for at: Vector2 in [Vector2(gap + 4, 5), Vector2(-w - gap - 4, 5), Vector2(-w / 2.0, gap + 14), Vector2(-w / 2.0, -gap - 4)]:
			var box := Rect2(p + at + Vector2(-2, -size), Vector2(w + 4, size + 4))
			var free := true
			for t in taken:
				if t.intersects(box):
					free = false
					break
			if free and r > 0:
				for t in marks:
					if t.intersects(box):
						free = false
						break
			if free or r == 0:
				_put(text, p + at, size, Color.WHITE if r == 0 else MapView.COL_TEXT)
				taken.append(box)
				break


func _draw_node(n: Dictionary) -> void:
	var p := Vector2.ZERO
	var id: String = n["id"]
	var kind: String = n["kind"]
	if map.reach.has(id):
		draw_circle(p, 18.0, Color(MapView.COL_ROUTE, 0.16))
		draw_arc(p, 18.0, 0.0, TAU, 36, MapView.COL_ROUTE, 2.0, true)
	if id == map.selected:
		draw_arc(p, 23.0, 0.0, TAU, 36, Color("faf089"), 2.5, true)
	match kind:
		"orbita":
			draw_circle(p, 9.0, MapView.COL_BG)
			draw_arc(p, 9.0, 0.0, TAU, 28, MapView.COL_ORBIT, 2.5, true)
		"queima":
			draw_circle(p, 8.0, MapView.COL_BURN)
		"pouso":
			var tri := PackedVector2Array([p + Vector2(-9, -7), p + Vector2(9, -7), p + Vector2(0, 9)])
			if str(n["lander"]) == "inteiro":
				draw_colored_polygon(tri, MapView.COL_LANDER)
			else:
				draw_colored_polygon(tri, MapView.COL_BG)
				tri.append(tri[0])
				draw_polyline(tri, MapView.COL_LANDER, 2.0, true)
		"polo", "lagrange":
			draw_circle(p, 10.0, MapView.COL_BURN if int(n["burn"]) > 0 else MapView.COL_BG)
			draw_arc(p, 10.0, 0.0, TAU, 28, MapView.COL_HUB, 2.5, true)
			draw_circle(p, 3.5, MapView.COL_HUB)
		"hohmann":
			draw_circle(p, 8.0, MapView.COL_BG)
			draw_arc(p, 8.0, 0.0, TAU, 24, MapView.COL_ORBIT, 1.5, true)
			draw_line(p + Vector2(-5, -5), p + Vector2(5, 5), MapView.COL_ORBIT, 1.5, true)
			draw_line(p + Vector2(-5, 5), p + Vector2(5, -5), MapView.COL_ORBIT, 1.5, true)
		"aerofreio":
			var warn := PackedVector2Array([p + Vector2(0, -10), p + Vector2(10, 8), p + Vector2(-10, 8)])
			draw_colored_polygon(warn, MapView.COL_BG)
			warn.append(warn[0])
			draw_polyline(warn, MapView.COL_HAZARD, 2.0, true)
			draw_line(p + Vector2(0, -3), p + Vector2(0, 3), MapView.COL_HAZARD, 2.0)
		"cinturao":
			draw_circle(p, 9.0, MapView.COL_RAD.darkened(0.55))
			draw_arc(p, 9.0, 0.0, TAU, 28, MapView.COL_RAD, 2.0, true)
			draw_arc(p, 4.0, 0.0, TAU, 16, MapView.COL_RAD, 1.5, true)
		"sobrevoo":
			draw_circle(p, 11.0, MapView.COL_FLYBY)
			_text(p + Vector2(0, 4), "+%d" % int(n["flyby"]), 12, MapView.COL_BG, 30.0)
		"sitio":
			_draw_site(p, n["site"])
		_:
			draw_circle(p, 5.0, MapView.COL_LINE.lightened(0.3))
	if map.reach.has(id) and map.apparent() < 70.0:
		var leg: Flight.Leg = map.reach[id]
		draw_string(map._font, Vector2(15, -12), str(leg.spent()), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, MapView.COL_ROUTE)


func _draw_site(p: Vector2, site: Dictionary) -> void:
	var hexagon := PackedVector2Array()
	for k in 6:
		hexagon.append(p + Vector2.from_angle(TAU * float(k) / 6.0 + PI / 6.0) * 16.0)
	var col: Color = MapView.CLASS_COLORS.get(str(site.get("class", "")), Color.GRAY)
	draw_colored_polygon(hexagon, col)
	hexagon.append(hexagon[0])
	draw_polyline(hexagon, Color(1, 1, 1, 0.75), 1.5, true)
	_text(p + Vector2(0, 5), str(int(site.get("size", 1))), 14, Color.WHITE, 30.0)
	var drops: int = int(site.get("water", 0))
	for k in drops:
		draw_circle(p + Vector2((float(k) - float(drops - 1) / 2.0) * 7.0, 20.0), 2.6, Color("63b3ed"))


func _text(center: Vector2, text: String, size: int, color: Color, width: float) -> void:
	draw_string(map._font, center - Vector2(width / 2.0, 0), text, HORIZONTAL_ALIGNMENT_CENTER, width, size, color)


func _arrow(at: Vector2, dir: Vector2, color: Color) -> void:
	var side: Vector2 = dir.orthogonal() * 5.0
	draw_colored_polygon(PackedVector2Array([at + dir * 8.0, at - dir * 4.0 + side, at - dir * 4.0 - side]), color)


func _put(text: String, at: Vector2, size: int, color: Color) -> void:
	draw_string_outline(map._font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0.01, 0.02, 0.05, 0.85))
	draw_string(map._font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
