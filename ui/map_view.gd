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
## Degraus de qualidade da cena 3D: suavização e escala.
const QUALITY := [[Viewport.MSAA_4X, 1.0], [Viewport.MSAA_2X, 0.85], [Viewport.MSAA_DISABLED, 0.7]]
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
var paused := false               # o hangar cobre o mapa
var quality := 0
var _dirty := true
var _tick := 0
var _slow := 0
var _fps_time := 0.0
var _fps_frames := 0
var _layer: SubViewport
var _layer_rect: TextureRect
var _symbols: MapSymbols
var _fx: Node2D
var _routes: ShaderMaterial


func _ready() -> void:
	_font = ThemeDB.fallback_font
	_world = Node3D.new()
	add_child(_world)
	_build_world()
	for e in db.map.edges:
		_curves.append(_curve(e))
	_build_routes()
	_build_layers()
	_place_camera()


func _process(delta: float) -> void:
	for sp in _spinners:
		sp.rotate_y(delta * 0.05)
	_time += delta
	_tick += 1
	var sailing := false
	if ship_node != "":
		var goal: Vector3 = db.map.nodes[ship_node]["pos"]
		_ship_at = goal if _ship_at == Vector3.INF else _ship_at.lerp(goal, 1.0 - exp(-delta * 2.2))
		sailing = _ship_at.distance_to(goal) > 0.02
	else:
		_ship_at = Vector3.INF
	if _dirty:
		_dirty = false
		_project()
		_symbols.queue_redraw()
		_layer.render_target_update_mode = SubViewport.UPDATE_ONCE
		_place_ship()
	elif sailing and _tick % 8 == 0:
		_place_ship()
	# A foto da nave gira devagar: metade dos quadros basta.
	if ship_node != "" and not paused and _tick % 2 == 0:
		_ship_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not paused:
		_fx.queue_redraw()
	_tune(delta)


## Avisa que algo mudou e o mapa precisa de nova imagem.
func refresh() -> void:
	_dirty = true


func _project() -> void:
	_screen.clear()
	_hidden.clear()
	for id: String in db.map.nodes:
		var p: Vector3 = db.map.nodes[id]["pos"]
		if _camera.is_position_behind(p):
			continue
		_screen[id] = _camera.unproject_position(p)
		if _behind(p, str(db.map.nodes[id]["body"])):
			_hidden[id] = true


func _place_ship() -> void:
	if _ship_at != Vector3.INF and not _camera.is_position_behind(_ship_at):
		_free_offset(_camera.unproject_position(_ship_at))


## Se o aparelho não acompanha, baixa a qualidade da cena 3D um degrau por vez.
## Textos e símbolos continuam nítidos, porque ficam em outra camada.
func _tune(delta: float) -> void:
	if delta > 0.5:   # aba escondida ou carregamento
		_fps_time = 0.0
		_fps_frames = 0
		return
	_fps_time += delta
	_fps_frames += 1
	if _fps_time < 2.0:
		return
	var fps: float = _fps_frames / _fps_time
	_fps_time = 0.0
	_fps_frames = 0
	_slow = _slow + 1 if fps < 45.0 and _time > 4.0 else 0
	if _slow >= 2 and quality < QUALITY.size() - 1:
		_slow = 0
		_set_quality(quality + 1)


func _set_quality(level: int) -> void:
	quality = level
	var view: Viewport = get_viewport()
	view.msaa_3d = QUALITY[level][0]
	view.scaling_3d_scale = QUALITY[level][1]


## Imagem dos símbolos no tamanho real da janela, para os textos ficarem nítidos.
func _fit_layer() -> void:
	var logical: Vector2 = get_viewport_rect().size
	_layer.size = Vector2i((logical * get_viewport().get_screen_transform().get_scale()).ceil())
	_layer.size_2d_override = Vector2i(logical)
	_layer_rect.size = logical
	refresh()


func _build_layers() -> void:
	_layer = SubViewport.new()
	_layer.transparent_bg = true
	_layer.disable_3d = true
	_layer.size_2d_override_stretch = true
	_layer.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_layer)
	_symbols = MapSymbols.new()
	_symbols.map = self
	_layer.add_child(_symbols)
	_layer_rect = TextureRect.new()
	_layer_rect.texture = _layer.get_texture()
	_layer_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_layer_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_layer_rect.material = mat
	add_child(_layer_rect)
	_fx = Node2D.new()
	_fx.draw.connect(_draw_fx)
	add_child(_fx)
	get_viewport().size_changed.connect(_fit_layer)
	_fit_layer()


## Todas as rotas comuns numa malha só: uma chamada de desenho, custo zero parado.
func _build_routes() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in db.map.edges.size():
		if db.map.edges[i]["aerobrake"]:
			continue
		var c: PackedVector3Array = _curves[i]
		for k in c.size() - 1:
			var d0: Vector3 = (c[k + 1] - c[maxi(k - 1, 0)]).normalized()
			var d1: Vector3 = (c[mini(k + 2, c.size() - 1)] - c[k]).normalized()
			for v: Array in [[c[k], d0, -1.0], [c[k], d0, 1.0], [c[k + 1], d1, 1.0], [c[k], d0, -1.0], [c[k + 1], d1, 1.0], [c[k + 1], d1, -1.0]]:
				st.set_normal(v[1])
				st.set_uv(Vector2(v[2], 0))
				st.add_vertex(v[0])
	_routes = ShaderMaterial.new()
	_routes.shader = load("res://ui/rotas.gdshader")
	_routes.set_shader_parameter("cor", Color(COL_LINE, 0.75))
	_routes.render_priority = 2
	var inst := MeshInstance3D.new()
	inst.mesh = st.commit()
	inst.material_override = _routes
	inst.extra_cull_margin = 100.0
	_world.add_child(inst)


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
	_ship_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_ship_view.msaa_3d = Viewport.MSAA_2X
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
	_routes.set_shader_parameter("largura", 2.2 * clampf(60.0 / distance, 0.45, 1.0))
	refresh()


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
				refresh()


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


## Camada que se mexe: o anel do próximo passo e o balão da nave.
func _draw_fx() -> void:
	if hint_node != "" and _screen.has(hint_node) and not _hidden.has(hint_node):
		var k: float = _symbol_scale()
		var pulse: float = (27.0 + 4.0 * sin(_time * 5.0)) * k
		_fx.draw_arc(_screen[hint_node], pulse, 0.0, TAU, 40, Color("faf089"), 3.5 * k, true)
		_fx.draw_arc(_screen[hint_node], pulse + 7.0 * k, 0.0, TAU, 40, Color(0.98, 0.94, 0.54, 0.35), 2.0 * k, true)
	_draw_ship()


func _draw_ship() -> void:
	_ship.visible = ship_node != "" and _ship_at != Vector3.INF and not _camera.is_position_behind(_ship_at)
	if not _ship.visible:
		return
	# A nave é fotografada num estúdio à parte e entra por cima do mapa, ligada
	# ao ponto onde está. Assim linhas e símbolos nunca a escondem.
	_ship.rotation = Vector3(0.0, 0.55 + 0.35 * sin(_time * 0.35), 0.06 * sin(_time * 0.7))
	var at: Vector2 = _camera.unproject_position(_ship_at)
	_ship_off = _ship_off.lerp(_ship_goal, 0.12)
	var center: Vector2 = at + _ship_off + Vector2(0.0, 3.0 * sin(_time * 1.6))
	var dir: Vector2 = (center - at).normalized()
	_fx.draw_arc(at, 17.0, 0.0, TAU, 40, COL_SHIP, 2.5, true)
	_fx.draw_line(at + dir * 17.0, center - dir * 44.0, COL_SHIP, 1.5, true)
	_fx.draw_circle(center, 62.0, Color(0.04, 0.07, 0.13, 0.72))
	_fx.draw_arc(center, 62.0, 0.0, TAU, 64, Color(COL_SHIP, 0.55), 1.5, true)
	_fx.draw_texture_rect(_ship_view.get_texture(), Rect2(center - Vector2(SHIP_PX) * 0.5, SHIP_PX), false)


## Tamanho de um pixel da tela, em unidades do mundo, na profundidade do ponto.
func _pixel_at(p: Vector3) -> float:
	var depth: float = maxf(1.0, (_camera.position - p).dot(_camera.basis.z))
	return depth * 2.0 * tan(deg_to_rad(_camera.fov / 2.0)) / get_viewport_rect().size.y


