class_name MapView extends Node2D
## Mapa heliocêntrico em 3D. Os mundos são malhas numa cena 3D; as rotas e os
## símbolos são desenhados por cima, projetados pela câmera, para ficarem nítidos.
## Arrastar move; botão direito (ou Shift) gira; a roda aproxima.

signal node_clicked(id: String)
signal node_hovered(id: String)
signal arrived                    # a nave terminou a viagem animada

const SHIP_PX := 120.0           # comprimento da nave na tela, parada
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
var _owner := -1                 # de quem é a nave principal
var _rivals: Array[Dictionary] = []   # outras naves: {model, node, color, name, px}
var drift := false               # menu: o mapa gira sozinho
var rate := 1.0                  # velocidade da viagem animada
var fixed_quality := 0           # 0 automática, 1 alta, 2 leve
var _ship_at := Vector3.INF      # onde a nave aparece; desliza até ship_node
var _font: Font
var _camera: Camera3D
var _world: Node3D
var _ship: ShipModel
var _voyage := PackedVector3Array()     # pontos do caminho; vazio = parada
var _marks := PackedFloat32Array()      # distância percorrida em cada ponto
var _burns: Array = []                  # [distância, freia?]
var _done := 0.0                        # quanto já andou
var _pace := 1.0
var _flip := 0.0                        # 0 = proa à frente; 1 = popa à frente, freando
var _heading := Vector3.RIGHT
var _engine := ""
var _ship_px := Vector2.ZERO           # onde a nave está na tela
var _big := 0.0                         # 0 parada, 1 em viagem (nave maior)
var _cam_from: Array = []
var _ship_goal := Vector2(-50, -50)
var _ship_off := Vector2(-50, -50)
var _spinners: Array[Node3D] = []
var _bodies: Dictionary = {}      # id -> {pos, r, name}
var _curves: Array[PackedVector3Array] = []
var _screen: Dictionary = {}      # id -> posição na tela (só os visíveis)
var _hidden: Dictionary = {}      # id -> atrás do próprio mundo
var _touches: Dictionary = {}     # dedo -> posição
var _pinching := false
var _dragging := 0                # 0 nada, 1 mover, 2 girar
var _drag_dist := 0.0
var _hover := ""
var _tween: Tween
var compact := false              # tela de celular
var free_area := Rect2(450, 140, 1000, 650)   # onde não há painéis por cima
var cinema := false              # um voo está sendo mostrado
var paused := false               # o hangar cobre o mapa
var quality := 0
var base_scale := 1.0              # telas muito densas não precisam de todos os pixels na cena 3D
var _dirty := true
var _tick := 0
var _slow := 0
var _fps_time := 0.0
var _fps_frames := 0
var _layer: SubViewport
var _layer_rect: TextureRect
var _symbols: MapSymbols
var _fx: Node2D
var _lines: Array[ShaderMaterial] = []


func _ready() -> void:
	_font = Style.font(600)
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
	if drift:
		yaw += delta * 1.6
		_place_camera()
	var sailing: bool = is_sailing()
	if sailing:
		_advance_voyage(delta)
	elif ship_node != "":
		var goal: Vector3 = db.map.nodes[ship_node]["pos"]
		_ship_at = goal if _ship_at == Vector3.INF else _ship_at.lerp(goal, 1.0 - exp(-delta * 4.0))
	else:
		_ship_at = Vector3.INF
	_big = lerpf(_big, 1.0 if sailing else 0.0, 1.0 - exp(-delta * 3.0))
	_layer_rect.modulate.a = lerpf(_layer_rect.modulate.a, 0.0 if sailing or cinema or drift else 1.0, 1.0 - exp(-delta * 7.0))
	if _dirty and not ((sailing or drift) and _layer_rect.modulate.a < 0.05):
		_dirty = false
		_project()
		_place_ship()
		_symbols.queue_redraw()
		_layer.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not paused:
		_pose_ship(delta)
		_pose_rivals()
		_fx.queue_redraw()
	_tune(delta)


func body_name(id: String) -> String:
	return str(_bodies[id]["name"]).capitalize() if _bodies.has(id) else ""


func is_sailing() -> bool:
	return not _voyage.is_empty()


## A nave percorre a rota voada. Acelera nas queimas de partida, vira de popa e
## freia nas de chegada, e a câmera vai junto. Emite `arrived` no fim.
func sail(path: Array, last_node: String, engine_id: String) -> void:
	_voyage = PackedVector3Array()
	_marks = PackedFloat32Array()
	_burns.clear()
	_engine = engine_id
	var total := 0.0
	var stops: Array = []
	for leg: Dictionary in path:
		if leg.edge_in >= 0:
			var pts: PackedVector3Array = _curves[leg.edge_in].duplicate()
			var here: Vector3 = db.map.nodes[leg.node]["pos"]
			if pts[0].distance_to(here) < pts[pts.size() - 1].distance_to(here):
				pts.reverse()
			for q in pts:
				if not _voyage.is_empty():
					total += q.distance_to(_voyage[_voyage.size() - 1])
				_voyage.append(q)
				_marks.append(total)
			if (leg.notes as Array).any(func(n: String) -> bool: return n in ["queima", "queima_pouso"]):
				stops.append(total)
		if leg.node == last_node:
			break
	if total < 0.01:
		_voyage = PackedVector3Array()
		arrived.emit.call_deferred()
		return
	for k in stops.size():
		_burns.append([stops[k], stops.size() > 1 and k == stops.size() - 1 or float(stops[k]) > total * 0.6])
	_done = 0.0
	_flip = 0.0
	_pace = total / clampf(2.4 + total * 0.12, 3.2, 6.5)
	_ship_at = _voyage[0]
	_heading = (_voyage[1] - _voyage[0]).normalized()
	_stop_tween()
	_cam_from = [target, distance, pitch, yaw]


func skip_voyage() -> void:
	if is_sailing():
		_done = _marks[_marks.size() - 1]


func _advance_voyage(delta: float) -> void:
	var total: float = _marks[_marks.size() - 1]
	var u: float = _done / total
	# Parte devagar, ganha velocidade e chega devagar.
	var speed: float = _pace * (0.25 + 1.45 * sin(PI * clampf(u, 0.02, 0.98)))
	_done = minf(total, _done + speed * rate * minf(delta, 0.05))
	var at: Vector3 = _along(_done)
	var ahead: Vector3 = _along(minf(total, _done + total * 0.03))
	if ahead.distance_to(at) > 0.001:
		_heading = _heading.slerp((ahead - at).normalized(), 1.0 - exp(-delta * 6.0)).normalized()
	_ship_at = at
	var span: float = clampf(total * 0.13, 0.5, 3.0)
	var power := 0.0
	var turned := false
	for b: Array in _burns:
		var d: float = _done - float(b[0])
		if b[1]:
			turned = turned or (d > -span * 2.6 and d < span)
			power = maxf(power, smoothstep(-span * 1.5, -span * 1.1, d) * (1.0 - smoothstep(0.0, span * 0.5, d)))
		else:
			power = maxf(power, smoothstep(-span * 0.5, -span * 0.2, d) * (1.0 - smoothstep(span, span * 1.7, d)))
	var before: float = _flip
	_flip = move_toward(_flip, 1.0 if turned else 0.0, delta * 1.6)
	_ship.burn(_engine, power)
	_ship.thrusters(1.0 if absf(_flip - before) > 0.0001 else 0.0)
	# Câmera: entra na viagem em meio segundo e segue de perto.
	var k: float = smoothstep(0.0, 0.18, u)
	target = (_cam_from[0] as Vector3).lerp(at, k)
	distance = lerpf(_cam_from[1], 17.0 * fit(), k)
	pitch = lerpf(_cam_from[2], 30.0, k)
	yaw = float(_cam_from[3]) + 16.0 * sin(u * PI)
	_place_camera()
	if _done >= total:
		_voyage = PackedVector3Array()
		_ship.burn("", 0.0)
		_ship.thrusters(0.0)
		arrived.emit()


func _along(d: float) -> Vector3:
	var i: int = clampi(_marks.bsearch(d), 1, _marks.size() - 1)
	var a: float = _marks[i - 1]
	var b: float = _marks[i]
	return _voyage[i - 1].lerp(_voyage[i], 0.0 if b - a < 0.00001 else clampf((d - a) / (b - a), 0.0, 1.0))


## A nave fica na própria cena do mapa, à frente dos mundos, com tamanho de tela
## constante: flutua ao lado do ponto quando parada e vai sobre a rota em viagem.
func _pose_ship(_delta: float) -> void:
	_ship.visible = _ship_at != Vector3.INF and not _camera.is_position_behind(_ship_at)
	if not _ship.visible:
		return
	_ship_off = _ship_off.lerp(_ship_goal, 0.1)
	var k: float = _ship_scale()
	var at: Vector2 = _camera.unproject_position(_ship_at)
	_ship_px = at + (_ship_off + Vector2(0, 3.0 * sin(_time * 1.6))) * (1.0 - _big)
	var depth: float = maxf(2.0, (_camera.position - _ship_at).dot(_camera.basis.z) * 0.62)
	_ship.position = _camera.project_position(_ship_px, depth)
	var px: float = depth * 2.0 * tan(deg_to_rad(_camera.fov / 2.0)) / get_viewport_rect().size.y
	_ship.scale = Vector3.ONE * px * SHIP_PX * k * (1.0 + 0.9 * _big) / _ship.span
	var rest: Basis = _camera.basis * Basis.from_euler(Vector3(0.25, 0.5 + 0.4 * sin(_time * 0.3), 0.08 * sin(_time * 0.7)))
	var x: Vector3 = _heading * _ship.push_dir(_engine)
	var z: Vector3 = _camera.basis.z
	var y: Vector3 = z.cross(x).normalized() if absf(z.dot(x)) < 0.98 else _camera.basis.y
	var fly_basis := Basis(x, y, x.cross(y)).rotated(y, PI * smoothstep(0.0, 1.0, _flip)).rotated(x, 0.25 * sin(_time * 0.8))
	_ship.basis = Basis(rest.get_rotation_quaternion().slerp(fly_basis.get_rotation_quaternion(), smoothstep(0.1, 0.6, _big))).scaled(_ship.scale)


## Naves dos outros jogadores: menores, com a cor e o nome de cada um.
func set_rivals(list: Array) -> void:
	while _rivals.size() < list.size():
		var m := ShipModel.new()
		m.layer = 2
		_world.add_child(m)
		_rivals.append({"model": m, "node": "", "px": Vector2.ZERO})
	for i in _rivals.size():
		var r: Dictionary = _rivals[i]
		if i >= list.size():
			r["node"] = ""
			(r["model"] as ShipModel).visible = false
			continue
		r.merge(list[i], true)
		(r["model"] as ShipModel).show_ship(db, list[i]["ship"])


func _pose_rivals() -> void:
	var spots := [Vector2(-62, -50), Vector2(66, -46), Vector2(-66, 48)]
	var k: float = _ship_scale()
	for i in _rivals.size():
		var r: Dictionary = _rivals[i]
		var m: ShipModel = r["model"]
		m.visible = r["node"] != "" and not cinema
		if not m.visible:
			continue
		var home: Vector3 = db.map.nodes[r["node"]]["pos"]
		if _camera.is_position_behind(home) or _hidden.has(r["node"]):
			m.visible = false
			continue
		r["at"] = _camera.unproject_position(home)
		r["px"] = (r["at"] as Vector2) + ((spots[i] as Vector2) + Vector2(0, 2.5 * sin(_time * 1.3 + i * 2.0))) * k
		var depth: float = maxf(2.0, (_camera.position - home).dot(_camera.basis.z) * 0.62)
		m.position = _camera.project_position(r["px"], depth)
		var px: float = depth * 2.0 * tan(deg_to_rad(_camera.fov / 2.0)) / get_viewport_rect().size.y
		m.basis = (_camera.basis * Basis.from_euler(Vector3(0.25, 0.5 + 0.4 * sin(_time * 0.27 + i), 0.05))).scaled(Vector3.ONE * px * 68.0 * k / m.span)


func _draw_rivals() -> void:
	for r in _rivals:
		if not (r["model"] as ShipModel).visible or not r.has("at"):
			continue
		var color: Color = r["color"]
		var at: Vector2 = r["at"]
		var dir: Vector2 = ((r["px"] as Vector2) - at).normalized()
		_fx.draw_line(at + dir * 14.0, (r["px"] as Vector2) - dir * 18.0 * _ship_scale(), Color(color, 0.7), 1.5, true)
		var w: float = _font.get_string_size(r["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var p: Vector2 = (r["px"] as Vector2) + Vector2(-w * 0.5, 34.0 * _ship_scale() + 6.0)
		_fx.draw_string_outline(_font, p, r["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 5, COL_BG)
		_fx.draw_string(_font, p, r["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)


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
	if fixed_quality == 0 and _slow >= 2 and quality < QUALITY.size() - 1:
		_slow = 0
		_set_quality(quality + 1)


## Pixels reais por ponto da interface: acima de 1,5 a cena 3D não ganha nada visível.
func set_density(dense: float) -> void:
	base_scale = clampf(1.5 / maxf(0.1, dense), 0.45, 1.0)
	_set_quality(quality)


func use_quality(mode: int) -> void:
	fixed_quality = mode
	_set_quality([quality, 0, QUALITY.size() - 1][mode])


func _set_quality(level: int) -> void:
	quality = level
	var view: Viewport = get_viewport()
	view.msaa_3d = QUALITY[level][0]
	view.scaling_3d_scale = QUALITY[level][1] * base_scale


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
		_ribbon(st, _curves[i])
	_line_mesh(st, Color(COL_LINE, 0.75), 2.2, 2)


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
	_ship = ShipModel.new()
	_ship.layer = 2
	_world.add_child(_ship)
	for spec: Array in [[Vector3(-38, 35, 0), 1.5, Color("fff3dd")], [Vector3(15, -140, 0), 0.8, Color("7fa8ff")]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = spec[0]
		light.light_energy = spec[1]
		light.light_color = spec[2]
		light.light_cull_mask = 2
		_world.add_child(light)


## Refaz o modelo da nave quando os módulos ou o combustível mudam.
## Mostra uma nave como ela era antes do voo, para a animação.
func show_model(who: int, ids: PackedStringArray, tanks: int, node: String) -> void:
	_owner = who
	_ship.build(db, ids, tanks)
	ship_node = node
	_ship_at = db.map.nodes[node]["pos"]


func set_ship(ship: StackState, who: int = 0) -> void:
	if who != _owner:
		_owner = who
		_ship_at = Vector3.INF
	_ship.show_ship(db, ship)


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
		_orbit_line(r)


## Órbita de planeta: linha fina de largura constante, por mais que se aproxime.
func _orbit_line(r: float) -> void:
	var pts := PackedVector3Array()
	for i in 241:
		pts.append(Vector3(sin(TAU * i / 240.0) * r, -0.4, cos(TAU * i / 240.0) * r))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ribbon(st, pts)
	_line_mesh(st, Color(Color("a9c1f0"), 0.5), 0.7, -9)


func _line_mesh(st: SurfaceTool, color: Color, width: float, priority: int) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://ui/rotas.gdshader")
	mat.set_shader_parameter("cor", color)
	mat.render_priority = priority
	mat.set_meta("largura", width)
	_lines.append(mat)
	var inst := MeshInstance3D.new()
	inst.mesh = st.commit()
	inst.material_override = mat
	inst.extra_cull_margin = 100.0
	_world.add_child(inst)


func _ribbon(st: SurfaceTool, c: PackedVector3Array) -> void:
	for k in c.size() - 1:
		var d0: Vector3 = (c[k + 1] - c[maxi(k - 1, 0)]).normalized()
		var d1: Vector3 = (c[mini(k + 2, c.size() - 1)] - c[k]).normalized()
		for v: Array in [[c[k], d0, -1.0], [c[k], d0, 1.0], [c[k + 1], d1, 1.0], [c[k], d0, -1.0], [c[k + 1], d1, 1.0], [c[k + 1], d1, -1.0]]:
			st.set_normal(v[1])
			st.set_uv(Vector2(v[2], 0))
			st.add_vertex(v[0])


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
	for mat in _lines:
		mat.set_shader_parameter("largura", float(mat.get_meta("largura")) * clampf(60.0 / apparent(), 0.6, 1.0))
		mat.set_shader_parameter("altura", get_viewport_rect().size.y)
	refresh()


func go_to(view: String, animate: bool = true) -> void:
	var v: Array = VIEWS[view]
	_move_camera(v[0], v[1] * fit(), v[2], 0.0, animate)


## Em tela em pé, a câmera recua para caber a mesma largura de mapa.
func fit() -> float:
	var r: Vector2 = get_viewport_rect().size
	return clampf(1.15 / (r.x / r.y), 0.85, 2.15)


## Área sem painéis por cima. Quando ela muda, a nave procura outro lugar.
func set_free_area(area: Rect2) -> void:
	if area.position.distance_to(free_area.position) + area.end.distance_to(free_area.end) > 4.0:
		free_area = area
		if _camera != null:
			_place_ship()


## Move o mapa só o necessário para o ponto aparecer fora dos painéis.
func reveal(id: String, area: Rect2) -> void:
	if not _screen.has(id):
		center_on(id)
		return
	var at: Vector2 = _camera.unproject_position(db.map.nodes[id]["pos"])
	var to: Vector2 = at.clamp(area.position, area.end)
	if at.distance_to(to) < 2.0:
		return
	var from: Variant = _ground(at)
	var goal: Variant = _ground(area.get_center().lerp(to, 0.5))
	if from != null and goal != null:
		_move_camera(target + (from as Vector3) - (goal as Vector3), distance, pitch, yaw, true, 0.45)


func center_on(id: String, dist: float = 26.0) -> void:
	_move_camera(db.map.nodes[id]["pos"], minf(distance, dist * fit()), pitch, yaw, true)


func _move_camera(to: Vector3, dist: float, pit: float, yw: float, animate: bool, time: float = 0.9) -> void:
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
	_tween.tween_method(step, 0.0, 1.0, time)


# ------------------------------------------------------------------ entrada
func _unhandled_input(event: InputEvent) -> void:
	if drift:
		return
	if is_sailing():
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			skip_voyage()
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			if _touches.size() == 2:
				_pinching = true
				_dragging = 0
				_stop_tween()
	elif event is InputEventScreenDrag:
		_pinch(event as InputEventScreenDrag)
	elif event is InputEventMagnifyGesture:
		_zoom_at((event as InputEventMagnifyGesture).position, 1.0 / (event as InputEventMagnifyGesture).factor)
	elif event is InputEventPanGesture:
		_pan(-(event as InputEventPanGesture).delta * 12.0)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(mb.position, 1.0 / 1.12)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(mb.position, 1.12)
		elif _pinching:
			return   # o dedo que sobra de uma pinça não arrasta nem clica
		elif mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_dragging = 2 if mb.button_index == MOUSE_BUTTON_RIGHT or mb.shift_pressed else 1
				_drag_dist = 0.0
			else:
				var was: int = _dragging
				_dragging = 0
				if was > 0 and _drag_dist < 10.0 and mb.button_index == MOUSE_BUTTON_LEFT:
					node_clicked.emit(_node_at(mb.position))
	elif event is InputEventMouseMotion and not _pinching:
		var mm := event as InputEventMouseMotion
		if _dragging > 0:
			_drag_dist += mm.relative.length()
			if _drag_dist < 10.0:
				return   # tremor do dedo ainda é toque, não arrasto
			_stop_tween()
			if _dragging == 2:
				yaw -= mm.relative.x * 0.25
				pitch = clampf(pitch + mm.relative.y * 0.2, 14.0, 88.0)
				_place_camera()
			else:
				_pan(mm.relative)
		elif mm.device != InputEvent.DEVICE_ID_EMULATION:
			var id: String = _node_at(mm.position)
			if id != _hover:
				_hover = id
				node_hovered.emit(id)
				refresh()


## O fim do toque é visto aqui, porque o dedo pode sair por cima de um botão.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and not (event as InputEventScreenTouch).pressed:
		_touches.erase((event as InputEventScreenTouch).index)
		if _touches.is_empty():
			set_deferred("_pinching", false)


## Dois dedos: afastar aproxima, girar gira, arrastar juntos move.
func _pinch(drag: InputEventScreenDrag) -> void:
	if not _touches.has(drag.index):
		return
	var keys: Array = _touches.keys()
	if not _pinching or keys.size() < 2 or not (drag.index == keys[0] or drag.index == keys[1]):
		_touches[drag.index] = drag.position
		return
	var a0: Vector2 = _touches[keys[0]]
	var b0: Vector2 = _touches[keys[1]]
	_touches[drag.index] = drag.position
	var a1: Vector2 = _touches[keys[0]]
	var b1: Vector2 = _touches[keys[1]]
	yaw += rad_to_deg((b0 - a0).angle_to(b1 - a1))
	_pan((a1 + b1) * 0.5 - (a0 + b0) * 0.5)
	_zoom_at((a1 + b1) * 0.5, maxf(20.0, a0.distance_to(b0)) / maxf(20.0, a1.distance_to(b1)))


func _stop_tween() -> void:
	if _tween != null:
		_tween.kill()


func _pan(by: Vector2) -> void:
	var k: float = distance * 2.0 * tan(deg_to_rad(_camera.fov / 2.0)) / get_viewport_rect().size.y
	var y: float = deg_to_rad(yaw)
	target -= Vector3(cos(y), 0, -sin(y)) * by.x * k
	target -= Vector3(sin(y), 0, cos(y)) * by.y * k / maxf(0.35, sin(deg_to_rad(pitch)))
	target = target.limit_length(95.0)
	_place_camera()


## Aproxima mantendo parado o ponto do mapa que está sob os dedos ou o cursor.
func _zoom_at(at: Vector2, factor: float) -> void:
	_stop_tween()
	var before: Variant = _ground(at)
	distance = clampf(distance * factor, 7.0, 260.0)
	_place_camera()
	var after: Variant = _ground(at)
	if before != null and after != null:
		target = (target + (before as Vector3) - (after as Vector3)).limit_length(95.0)
		_place_camera()


func _ground(at: Vector2) -> Variant:
	return Plane(Vector3.UP, target.y).intersects_ray(_camera.project_ray_origin(at), _camera.project_ray_normal(at))


func _node_at(at: Vector2) -> String:
	var best := ""
	var best_d := 34.0 if DisplayServer.is_touchscreen_available() else 24.0
	for id: String in _screen:
		if _hidden.has(id):
			continue
		var d: float = at.distance_to(_screen[id])
		if id == hint_node:
			d *= 0.5   # o alvo da missão ganha a disputa quando há vizinhos colados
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
	return clampf(36.0 / apparent(), 0.42 if compact else 0.34, 1.15)


## Distância equivalente numa tela de 900 de altura: em tela menor, tudo parece mais longe.
func apparent() -> float:
	return distance * 900.0 / maxf(300.0, get_viewport_rect().size.y)


## Lugar para o balão da nave que cubra menos pontos do mapa e fuja dos painéis.
## Só troca de lado quando o ganho é claro, para não ficar pulando.
func _free_offset(at: Vector2) -> Vector2:
	var k: float = _ship_scale()
	var best: Vector2 = _ship_goal
	var best_cost := INF
	for i in 36:
		var off: Vector2 = Vector2.from_angle(TAU * float(i % 12) / 12.0 + 0.4) * [78.0, 112.0, 150.0][i / 12] * k
		var c: Vector2 = at + off
		var cost: float = 0.45 * float(i / 12)
		for id: String in _screen:
			if not _hidden.has(id) and c.distance_to(_screen[id]) < 14.0 + 52.0 * k:
				cost += 1.0
		for b: Dictionary in _bodies.values():
			if not _camera.is_position_behind(b["pos"]):
				var disc: float = float(b["r"]) / _pixel_at(b["pos"])
				if disc > 25.0 and c.distance_to(_camera.unproject_position(b["pos"])) < disc + 50.0:
					cost += 1.5
		if not free_area.has_point(c):
			cost += 12.0
		if off.distance_to(_ship_goal) < 1.0:
			cost -= 1.2
		if cost < best_cost:
			best_cost = cost
			best = off
	_ship_goal = best
	return best


## Camada que se mexe: o anel do próximo passo e o balão da nave.
func _draw_fx() -> void:
	if hint_node != "" and not cinema and _screen.has(hint_node) and not _hidden.has(hint_node):
		var k: float = _symbol_scale()
		var pulse: float = (27.0 + 4.0 * sin(_time * 5.0)) * k
		_fx.draw_arc(_screen[hint_node], pulse, 0.0, TAU, 40, Color("faf089"), 3.5 * k, true)
		_fx.draw_arc(_screen[hint_node], pulse + 7.0 * k, 0.0, TAU, 40, Color(0.98, 0.94, 0.54, 0.35), 2.0 * k, true)
	_draw_rivals()
	_draw_ship()


func _ship_scale() -> float:
	return 0.72 if compact else 1.0


func _draw_ship() -> void:
	if not _ship.visible:
		return
	if is_sailing():   # rastro da viagem, mais forte perto da nave
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var total: float = _marks[_marks.size() - 1]
		for i in 25:
			var d: float = _done - total * 0.3 * (1.0 - i / 24.0)
			if d < 0.0:
				continue
			var p: Vector3 = _along(d)
			if not _camera.is_position_behind(p):
				pts.append(_camera.unproject_position(p))
				cols.append(Color(COL_ROUTE, 0.75 * i / 24.0))
		if pts.size() > 1:
			_fx.draw_polyline_colors(pts, cols, 3.0, true)
		return
	var at: Vector2 = _camera.unproject_position(_ship_at)
	var dir: Vector2 = (_ship_px - at).normalized()
	_fx.draw_arc(at, 17.0, 0.0, TAU, 40, COL_SHIP, 2.5, true)
	_fx.draw_line(at + dir * 17.0, _ship_px - dir * 26.0 * _ship_scale(), Color(COL_SHIP, 0.6), 1.5, true)


## Área da tela ocupada pela nave parada; os nomes não passam por cima dela.
func ship_rect() -> Rect2:
	if _ship_at == Vector3.INF or _camera.is_position_behind(_ship_at):
		return Rect2()
	var half := Vector2(62, 44) * _ship_scale()
	return Rect2(_camera.unproject_position(_ship_at) + _ship_goal - half, half * 2.0)


## Tamanho de um pixel da tela, em unidades do mundo, na profundidade do ponto.
func _pixel_at(p: Vector3) -> float:
	var depth: float = maxf(1.0, (_camera.position - p).dot(_camera.basis.z))
	return depth * 2.0 * tan(deg_to_rad(_camera.fov / 2.0)) / get_viewport_rect().size.y


