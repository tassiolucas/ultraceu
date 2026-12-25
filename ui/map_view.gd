class_name MapView extends Node2D
## Mapa heliocêntrico em 3D. Os mundos são malhas numa cena 3D; as rotas e os
## símbolos são desenhados por cima, projetados pela câmera, para ficarem nítidos.
## Arrastar move; botão direito (ou Shift) gira; a roda aproxima.

signal node_clicked(id: String)
signal node_hovered(id: String)

const SHIP_PX := Vector2i(170, 120)      # tamanho da nave sobre o mapa
const COL_SHIP := Color("ffe08a")
const COL_BG := Color("05070f")
const COL_LINE := Color("6f86b5")
const COL_TEXT := Color("dbe4f0")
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
## Vistas prontas: centro, distância e inclinação.
const VIEWS := {
	"sistema": [Vector3(10, 0, -2), 150.0, 56.0],
	"corrida": [Vector3(9.5, 0, 24.0), 44.0, 46.0],
	"terra": [Vector3(1.5, 0, 26.5), 27.0, 48.0],
	"marte": [Vector3(19.5, 0, 26.5), 24.0, 46.0],
	"venus": [Vector3(-13, 0, 11), 30.0, 50.0],
	"cinturao": [Vector3(47, 0, 3), 62.0, 58.0],
}

var db: ContentDB
var reach: Dictionary = {}       # id -> Flight.Leg (melhor rota até lá neste ano)
var route: Array[String] = []    # espaços da rota em prévia
var selected: String = ""
var ship_node: String = ""
var base_node: String = ""
var hint_node: String = ""       # espaço que a missão manda clicar

var target := Vector3(9.5, 0, 24.0)
var distance := 44.0
var pitch := 46.0
var yaw := 0.0

var _time := 0.0
var _ship_at := Vector3.INF      # onde a nave aparece; desliza até ship_node
var _font: Font
var _camera: Camera3D
var _world: Node3D
var _ship: ShipModel
var _ship_view: SubViewport
var _ship_goal := Vector2(-90, 90)
var _ship_off := Vector2(-90, 90)
var _spinners: Array[Node3D] = []
var _bodies: Dictionary = {}      # id -> {pos, r, name}
var _curves: Array[PackedVector3Array] = []
var _screen: Dictionary = {}      # id -> posição na tela (só os visíveis)
var _hidden: Dictionary = {}      # id -> atrás do próprio mundo
var _dragging := 0                # 0 nada, 1 mover, 2 girar
var _drag_dist := 0.0
var _hover := ""
var _tween: Tween


func _ready() -> void:
	_font = ThemeDB.fallback_font
	_world = Node3D.new()
	add_child(_world)
	_build_world()
	for e in db.map.edges:
		_curves.append(_curve(e))
	_place_camera()


func _process(delta: float) -> void:
	for s in _spinners:
		s.rotate_y(delta * 0.05)
	_time += delta
	if ship_node != "":
		var goal: Vector3 = db.map.nodes[ship_node]["pos"]
		_ship_at = goal if _ship_at == Vector3.INF else _ship_at.lerp(goal, 1.0 - exp(-delta * 2.2))
	else:
		_ship_at = Vector3.INF
	if hint_node != "" or ship_node != "" or _ship.visible:
		queue_redraw()


# ------------------------------------------------------------------ cena 3D
func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = COL_BG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8fa3cc")
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	_camera.far = 600.0
	_world.add_child(_camera)
	_camera.make_current()
	# O Sol ilumina os mundos; uma luz presa à câmera evita que o lado voltado
	# para o jogador fique no escuro.
	var sunlight := OmniLight3D.new()
	sunlight.omni_range = 130.0
	sunlight.omni_attenuation = 0.35
	sunlight.light_energy = 2.2
	sunlight.light_color = Color("fff1d6")
	_world.add_child(sunlight)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.95
	fill.rotation_degrees = Vector3(-12, 28, 0)
	_camera.add_child(fill)

	_build_stars()
	_build_rings()
	for b: Dictionary in db.map.meta.get("bodies", []):
		_build_body(b)
	_build_belt()
	_ship_view = ShipModel.studio(true)
	_ship_view.size = SHIP_PX * 2
	_ship_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_ship_view)
	_ship = ShipModel.new()
	_ship_view.add_child(_ship)


## Refaz o modelo da nave quando os módulos ou o combustível mudam.
func set_ship(ship: StackState) -> void:
	_ship.show_ship(db, ship)
	_ship.frame(_ship_view.get_node("Camera"), float(SHIP_PX.x) / float(SHIP_PX.y))


func _build_body(b: Dictionary) -> void:
	var p: Array = b["pos"]
	var pos := Vector3(float(p[0]), float(p[1]), float(p[2]))
	var r: float = float(b["r"])
	var id: String = str(b["id"])
	_bodies[id] = {"pos": pos, "r": r, "name": str(b["name"])}
	var mesh := MeshInstance3D.new()
	mesh.position = pos
	mesh.scale = Vector3.ONE * r
	var mat := StandardMaterial3D.new()
	mat.roughness = 1.0
	mat.metallic_specular = 0.15
	if b.has("shape"):
		mesh.mesh = load("res://assets/rochas/%s.obj" % b["shape"])
		mat.albedo_color = (CLASS_COLORS.get(str(b.get("class", "")), Color.GRAY) as Color).lerp(Color("a39b90"), 0.35)
		mat.albedo_texture = load("res://assets/mundos/fobos.jpg")
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3.ONE * 0.6
	else:
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 2.0
		sphere.radial_segments = 64
		sphere.rings = 32
		mesh.mesh = sphere
		if b.has("tex"):
			mat.albedo_texture = load("res://assets/mundos/%s.jpg" % b["tex"])
	mesh.material_override = mat
	if id == "sol":
		var fire := ShaderMaterial.new()
		fire.shader = load("res://ui/sol.gdshader")
		mesh.material_override = fire
		_halo(pos, r * 6.5, Color(1.0, 0.62, 0.2, 0.85))
	elif id in ["terra", "venus", "marte", "jupiter"]:
		var glow: Color = {"terra": Color(0.3, 0.6, 1.0), "venus": Color(1.0, 0.75, 0.35),
			"marte": Color(1.0, 0.45, 0.25), "jupiter": Color(0.95, 0.7, 0.45)}[id]
		var air := MeshInstance3D.new()
		air.mesh = mesh.mesh
		air.position = pos
		air.scale = Vector3.ONE * r * 1.045
		var am := ShaderMaterial.new()
		am.shader = load("res://ui/atmosfera.gdshader")
		am.set_shader_parameter("cor", glow)
		air.material_override = am
		_world.add_child(air)
	mesh.rotation.z = 0.2
	_world.add_child(mesh)
	_spinners.append(mesh)


func _halo(pos: Vector3, size: float, color: Color) -> void:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.28, 0.45, 1.0])
	grad.colors = PackedColorArray([color, Color(color, 0.55), Color(color, 0.16), Color(color, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_texture = tex
	quad.material = mat
	var inst := MeshInstance3D.new()
	inst.mesh = quad
	inst.position = pos
	_world.add_child(inst)


## Faixas das zonas solares e órbitas dos planetas, no plano da eclíptica.
func _build_rings() -> void:
	var prev := 5.5
	var n := 0
	for z: Dictionary in db.map.meta.get("zones", []):
		var r: float = float(z["r"])
		if r <= prev:
			continue
		var t: float = clampf(float(int(z["solar"]) + 4) / 7.0, 0.0, 1.0)
		_ring(prev, r, Color("2c5fb8").lerp(Color("e07b2d"), t), 0.2 if n % 2 == 0 else 0.11)
		prev = r
		n += 1
	for r: float in db.map.meta.get("orbits", []):
		_ring(r - 0.07, r + 0.07, Color("a9c1f0"), 0.55)


func _ring(r0: float, r1: float, color: Color, alpha: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 193:
		var d := Vector3(sin(TAU * i / 192.0), 0, cos(TAU * i / 192.0))
		st.add_vertex(d * r0)
		st.add_vertex(d * r1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color, alpha)
	mat.render_priority = -10
	st.set_material(mat)
	var inst := MeshInstance3D.new()
	inst.mesh = st.commit()
	inst.position.y = -0.4
	_world.add_child(inst)


## Estrelas como pontos numa esfera distante, sempre voltados para a câmera.
func _build_stars() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	quad.material = mat
	mm.mesh = quad
	mm.instance_count = 2600
	for i in mm.instance_count:
		var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var glow: float = pow(rng.randf(), 4.0)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * lerpf(0.55, 1.5, glow)), d * 430.0))
		var tint: Color = Color("ffd9b0").lerp(Color("b9d2ff"), rng.randf())
		mm.set_instance_color(i, COL_BG.lerp(tint, lerpf(0.22, 1.0, glow)))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	_world.add_child(inst)


func _build_belt() -> void:
	var span: Array = db.map.meta.get("belt", [])
	if span.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var rock := SphereMesh.new()
	rock.radius = 1.0
	rock.height = 1.7
	rock.radial_segments = 6
	rock.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("8d8377")
	mat.roughness = 1.0
	rock.material = mat
	mm.mesh = rock
	mm.instance_count = 1700
	for i in mm.instance_count:
		var r: float = rng.randfn((float(span[0]) + float(span[1])) / 2.0, (float(span[1]) - float(span[0])) / 3.2)
		var a: float = rng.randf() * TAU
		var basis := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, 0)).scaled(Vector3.ONE * rng.randf_range(0.04, 0.16))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(sin(a) * r, rng.randfn(-1.0, 0.8), cos(a) * r)))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	_world.add_child(inst)


## Pontos de um trecho: reta, ou espiral em torno do Sol quando "arc" > 0.
func _curve(e: Dictionary) -> PackedVector3Array:
	var a: Vector3 = db.map.nodes[e["a"]]["pos"]
	var b: Vector3 = db.map.nodes[e["b"]]["pos"]
	var arc: float = float(e["arc"])
	if arc <= 0.0:
		return PackedVector3Array([a, b])
	var out := PackedVector3Array()
	var ra: float = Vector2(a.x, a.z).length()
	var rb: float = Vector2(b.x, b.z).length()
	var ta: float = atan2(a.x, a.z)
	var tb: float = ta + wrapf(atan2(b.x, b.z) - ta, -PI, PI)
	for i in 25:
		var t: float = i / 24.0
		var r: float = lerpf(ra, rb, t if arc >= 1.0 else sin(t * PI / 2.0))
		var th: float = lerpf(ta, tb, t)
		out.append(Vector3(sin(th) * r, lerpf(a.y, b.y, t), cos(th) * r))
	return out


# ------------------------------------------------------------------ câmera
func _place_camera() -> void:
	var p: float = deg_to_rad(pitch)
	var y: float = deg_to_rad(yaw)
	var dir := Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p))
	_camera.position = target + dir * distance
	_camera.look_at(target)
	queue_redraw()


func go_to(view: String, animate: bool = true) -> void:
	var v: Array = VIEWS[view]
	_move_camera(v[0], v[1], v[2], 0.0, animate)


func center_on(id: String) -> void:
	_move_camera(db.map.nodes[id]["pos"], minf(distance, 30.0), pitch, yaw, true)


func _move_camera(to: Vector3, dist: float, pit: float, yw: float, animate: bool) -> void:
	if _tween != null:
		_tween.kill()
	var from := [target, distance, pitch, yaw]
	var step := func(t: float) -> void:
		target = (from[0] as Vector3).lerp(to, t)
		distance = lerpf(from[1], dist, t)
		pitch = lerpf(from[2], pit, t)
		yaw = lerpf(from[3], yw, t)
		_place_camera()
	if not animate:
		step.call(1.0)
		return
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(step, 0.0, 1.0, 0.9)


# ------------------------------------------------------------------ entrada
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(1.0 / 1.12)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(1.12)
		elif mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_dragging = 2 if mb.button_index == MOUSE_BUTTON_RIGHT or mb.shift_pressed else 1
				_drag_dist = 0.0
			else:
				_dragging = 0
				if _drag_dist < 8.0 and mb.button_index == MOUSE_BUTTON_LEFT:
					var id: String = _node_at(mb.position)
					if id != "":
						node_clicked.emit(id)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging > 0:
			_drag_dist += mm.relative.length()
			if _tween != null:
				_tween.kill()
			if _dragging == 2:
				yaw -= mm.relative.x * 0.25
				pitch = clampf(pitch + mm.relative.y * 0.2, 14.0, 88.0)
			else:
				var k: float = distance * 2.0 * tan(deg_to_rad(_camera.fov / 2.0)) / get_viewport_rect().size.y
				var y: float = deg_to_rad(yaw)
				target -= Vector3(cos(y), 0, -sin(y)) * mm.relative.x * k
				target -= Vector3(sin(y), 0, cos(y)) * mm.relative.y * k / maxf(0.35, sin(deg_to_rad(pitch)))
				target = target.limit_length(95.0)
			_place_camera()
		else:
			var id: String = _node_at(mm.position)
			if id != _hover:
				_hover = id
				node_hovered.emit(id)
				queue_redraw()


func _zoom_by(factor: float) -> void:
	if _tween != null:
		_tween.kill()
	distance = clampf(distance * factor, 9.0, 210.0)
	_place_camera()


func _node_at(at: Vector2) -> String:
	var best := ""
	var best_d := 22.0
	for id: String in _screen:
		if _hidden.has(id):
			continue
		var d: float = at.distance_to(_screen[id])
		if d < best_d:
			best_d = d
			best = id
	return best


# ------------------------------------------------------------------ desenho por cima da cena
## O segmento câmera→ponto atravessa o corpo?
func _behind(p: Vector3, body: String) -> bool:
	if not _bodies.has(body):
		return false
	var b: Dictionary = _bodies[body]
	var o: Vector3 = _camera.position
	var closest: Vector3 = Geometry3D.get_closest_point_to_segment(b["pos"], o, p)
	return closest.distance_to(b["pos"]) < float(b["r"]) * 0.97 and closest.distance_to(p) > 0.05


func _symbol_scale() -> float:
	return clampf(36.0 / distance, 0.34, 1.15)


func _draw() -> void:
	if db == null or _camera == null:
		return
	var g: MapGraph = db.map
	_screen.clear()
	_hidden.clear()
	for id: String in g.nodes:
		var p: Vector3 = g.nodes[id]["pos"]
		if _camera.is_position_behind(p):
			continue
		_screen[id] = _camera.unproject_position(p)
		if _behind(p, str(g.nodes[id]["body"])):
			_hidden[id] = true
	var on_route: Dictionary = {}
	for i in range(route.size() - 1):
		on_route["%s|%s" % [route[i], route[i + 1]]] = true
		on_route["%s|%s" % [route[i + 1], route[i]]] = true
	var far: float = clampf(60.0 / distance, 0.45, 1.0)
	for i in g.edges.size():
		var e: Dictionary = g.edges[i]
		if not _screen.has(e["a"]) or not _screen.has(e["b"]):
			continue
		var pts := PackedVector2Array()
		for q in _curves[i]:
			if not _camera.is_position_behind(q):
				pts.append(_camera.unproject_position(q))
		if pts.size() < 2:
			continue
		var dim: float = 0.2 if _hidden.has(e["a"]) or _hidden.has(e["b"]) else 1.0
		if on_route.has("%s|%s" % [e["a"], e["b"]]):
			draw_polyline(pts, Color(COL_ROUTE, 0.25), 11.0 * far, true)
			draw_polyline(pts, COL_ROUTE, 4.5 * far, true)
		elif e["aerobrake"]:
			var col := Color(COL_HAZARD, 0.6 * dim)
			draw_dashed_line(pts[0], pts[1], col, 1.8 * far, 6.0)
			if distance < 70.0 and dim == 1.0:
				_arrow(pts[0].lerp(pts[1], 0.62), (pts[1] - pts[0]).normalized(), col)
		else:
			draw_polyline(pts, Color(COL_LINE, 0.75 * dim), 2.2 * far, true)
	var s: float = _symbol_scale()
	for id: String in _screen:
		if _hidden.has(id):
			continue
		draw_set_transform(_screen[id], 0.0, Vector2(s, s))
		_draw_node(g.nodes[id])
	draw_set_transform(Vector2.ZERO)
	_draw_labels()
	_draw_ship()


func _draw_labels() -> void:
	var taken: Array[Rect2] = []
	for id: String in _bodies:
		var b: Dictionary = _bodies[id]
		if str(b["name"]) == "" or _camera.is_position_behind(b["pos"]):
			continue
		var top: Vector2 = _camera.unproject_position(b["pos"] + _camera.basis.y * float(b["r"]) * 1.12)
		var size: int = 19 if distance < 90.0 else 15
		var w: float = _font.get_string_size(str(b["name"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		_put(str(b["name"]).to_upper(), top + Vector2(-w / 2.0, -6), size, Color("ffe9b8"))
		taken.append(Rect2(top + Vector2(-w / 2.0, -6.0 - size), Vector2(w, size + 4)))
	var order: Array[String] = []
	for id: String in _screen:
		if not _hidden.has(id):
			order.append(id)
	var rank := func(id: String) -> int:
		if id == selected or id == hint_node or id == _hover:
			return 0
		return {"sitio": 1, "orbita": 2, "polo": 3, "lagrange": 4, "sobrevoo": 4, "cinturao": 5, "limite": 5}.get(str(db.map.nodes[id]["kind"]), 9)
	order.sort_custom(func(a: String, b: String) -> bool: return rank.call(a) < rank.call(b))
	var s: float = _symbol_scale()
	var limit: int = 1 if distance > 100.0 else (3 if distance > 62.0 else 5)
	for id in order:
		var r: int = rank.call(id)
		if r > limit:
			break
		var n: Dictionary = db.map.nodes[id]
		var size: int = 14 if r == 0 else 12
		var text: String = str(n["name"])
		var w: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var p: Vector2 = _screen[id]
		var gap: float = 20.0 * s
		# Tenta à direita, à esquerda, embaixo e em cima; se nada couber, omite.
		for at: Vector2 in [Vector2(gap + 4, 5), Vector2(-w - gap - 4, 5), Vector2(-w / 2.0, gap + 14), Vector2(-w / 2.0, -gap - 4)]:
			var box := Rect2(p + at + Vector2(-2, -size), Vector2(w + 4, size + 4))
			var free := true
			for t in taken:
				if t.intersects(box):
					free = false
					break
			if free or r == 0:
				_put(text, p + at, size, Color.WHITE if r == 0 else COL_TEXT)
				taken.append(box)
				break


## Lugar para o balão da nave que cubra menos pontos do mapa e fuja dos painéis.
## Só troca de lado quando o ganho é claro, para não ficar pulando.
func _free_offset(at: Vector2) -> Vector2:
	var area: Vector2 = get_viewport_rect().size
	var best: Vector2 = _ship_goal
	var best_cost := INF
	for i in 16:
		var off: Vector2 = Vector2.from_angle(TAU * float(i % 8) / 8.0 + 0.4) * (125.0 if i < 8 else 175.0)
		var c: Vector2 = at + off
		var cost: float = 0.0 if i < 8 else 0.5
		for id: String in _screen:
			if not _hidden.has(id) and c.distance_to(_screen[id]) < 78.0:
				cost += 1.0
		for b: Dictionary in _bodies.values():
			if not _camera.is_position_behind(b["pos"]):
				var disc: float = float(b["r"]) / _pixel_at(b["pos"])
				if disc > 25.0 and c.distance_to(_camera.unproject_position(b["pos"])) < disc + 50.0:
					cost += 1.5
		if c.x < 450.0 or c.x > area.x - 80.0 or c.y < 140.0 or c.y > area.y - 110.0:
			cost += 6.0
		if off.is_equal_approx(_ship_goal):
			cost -= 1.2
		if cost < best_cost:
			best_cost = cost
			best = off
	_ship_goal = best
	return best


func _draw_ship() -> void:
	_ship.visible = ship_node != "" and _ship_at != Vector3.INF and not _camera.is_position_behind(_ship_at)
	if base_node != "" and _screen.has(base_node) and not _hidden.has(base_node):
		var c: Vector2 = _screen[base_node] + Vector2(-20, -16)
		draw_rect(Rect2(c - Vector2(6, 6), Vector2(12, 12)), COL_BG)
		draw_rect(Rect2(c - Vector2(6, 6), Vector2(12, 12)), COL_HUB, false, 2.0)
		draw_line(c - Vector2(12, 0), c + Vector2(12, 0), COL_HUB, 2.0)
	if not _ship.visible:
		return
	# A nave é fotografada num estúdio à parte e entra por cima do mapa, ligada
	# ao ponto onde está. Assim linhas e símbolos nunca a escondem.
	_ship.rotation = Vector3(0.0, 0.55 + 0.35 * sin(_time * 0.35), 0.06 * sin(_time * 0.7))
	var at: Vector2 = _camera.unproject_position(_ship_at)
	_ship_off = _ship_off.lerp(_free_offset(at), 0.12)
	var center: Vector2 = at + _ship_off + Vector2(0.0, 3.0 * sin(_time * 1.6))
	var dir: Vector2 = (center - at).normalized()
	draw_arc(at, 17.0, 0.0, TAU, 40, COL_SHIP, 2.5, true)
	draw_line(at + dir * 17.0, center - dir * 44.0, COL_SHIP, 1.5, true)
	draw_circle(center, 62.0, Color(0.04, 0.07, 0.13, 0.72))
	draw_arc(center, 62.0, 0.0, TAU, 64, Color(COL_SHIP, 0.55), 1.5, true)
	draw_texture_rect(_ship_view.get_texture(), Rect2(center - Vector2(SHIP_PX) * 0.5, SHIP_PX), false)


## Tamanho de um pixel da tela, em unidades do mundo, na profundidade do ponto.
func _pixel_at(p: Vector3) -> float:
	var depth: float = maxf(1.0, (_camera.position - p).dot(_camera.basis.z))
	return depth * 2.0 * tan(deg_to_rad(_camera.fov / 2.0)) / get_viewport_rect().size.y


func _draw_node(n: Dictionary) -> void:
	var p := Vector2.ZERO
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
	if reach.has(id) and distance < 70.0:
		var leg: Flight.Leg = reach[id]
		draw_string(_font, Vector2(15, -12), str(leg.spent()), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COL_ROUTE)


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


func _text(center: Vector2, text: String, size: int, color: Color, width: float) -> void:
	draw_string(_font, center - Vector2(width / 2.0, 0), text, HORIZONTAL_ALIGNMENT_CENTER, width, size, color)


func _arrow(at: Vector2, dir: Vector2, color: Color) -> void:
	var side: Vector2 = dir.orthogonal() * 5.0
	draw_colored_polygon(PackedVector2Array([at + dir * 8.0, at - dir * 4.0 + side, at - dir * 4.0 - side]), color)


func _put(text: String, at: Vector2, size: int, color: Color) -> void:
	draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0.01, 0.02, 0.05, 0.85))
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
