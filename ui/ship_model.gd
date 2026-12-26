class_name ShipModel extends Node3D
## Monta o modelo 3D da nave a partir dos módulos que ela leva.
## Cada peça vem com a proa em +X. Da proa para a popa: carga
## sobre treliças, geradores e motores; os tanques vão em volta do eixo.

const KIT := "res://assets/nave/kit/%s.glb"
const MAX_TANKS := 6
const TRUSS := "trelica"
const TANK := "tanque"
const ON_AXIS := ["capsula_criogenica", "tanque", "trelica"]
## Ângulos dos tanques em volta da nave (90 é para cima, onde fica a antena).
const TANK_SLOTS := [[], [270.0], [0.0, 180.0], [0.0, 180.0, 270.0], [0.0, 180.0, 240.0, 300.0],
	[30.0, 150.0, 210.0, 270.0, 330.0], [0.0, 60.0, 120.0, 180.0, 240.0, 300.0]]

## Bocais de cada motor: raio, cor do jato e posições fora do eixo.
const NOZZLES := {
	"capsula_criogenica": {"r": 0.58, "cor": Color("ff9a3c"), "at": [Vector2.ZERO], "len": 8.0},
	"motor_nuclear_termico": {"r": 0.72, "cor": Color("8fd0ff"), "at": [Vector2.ZERO], "len": 8.0},
	"propulsor_hall": {"r": 0.3, "cor": Color("9a7bff"), "at": [Vector2(0.42, 0.42), Vector2(-0.42, 0.42), Vector2(0.42, -0.42), Vector2(-0.42, -0.42)], "len": 9.0},
	"motor_ionico": {"r": 0.7, "cor": Color("5fe3ff"), "at": [Vector2.ZERO], "len": 5.0},
}

static var _boxes: Dictionary = {}

## Camada de luz: a nave do mapa tem luzes só dela.
var layer := 1

## Tamanho aparente da nave montada, para quem precisa enquadrá-la.
var span := 1.0
var height := 1.0
var length := 1.0                 # da proa à popa

var _jets: Dictionary = {}        # motor -> materiais do jato
var _rcs: Array[ShaderMaterial] = []

var _key := "?"
var _body: Node3D
var _x := 0.0
var _box := AABB()


## Estúdio com luzes próprias para fotografar uma nave; a câmera é o filho "Camera".
static func studio(transparent: bool) -> SubViewport:
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = transparent
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	var env := Environment.new()
	if not transparent:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color("0b1222")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b4c4e6")
	env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	view.add_child(we)
	for spec: Array in [[Vector3(-38, 35, 0), 1.7, Color("fff3dd")], [Vector3(15, -140, 0), 0.7, Color("7fa8ff")]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = spec[0]
		light.light_energy = spec[1]
		light.light_color = spec[2]
		view.add_child(light)
	var cam := Camera3D.new()
	cam.name = "Camera"
	cam.fov = 26.0
	view.add_child(cam)
	cam.make_current()
	return view


## Enquadra a nave inteira, em qualquer giro, numa imagem com esta proporção.
func frame(cam: Camera3D, aspect: float) -> void:
	var tall: float = height + span * 0.4
	var dist: float = maxf(tall, span * 1.4 / aspect) * 1.75 + span * 0.2
	cam.look_at_from_position(Vector3(0, 0.3, 0.954) * dist, Vector3.ZERO)


## Quantos tanques desenhar para uma quantidade de água.
static func tanks_for(water: float) -> int:
	return 0 if water <= 0.0 else clampi(ceili(water / 2.0), 1, MAX_TANKS)


func show_ship(db: ContentDB, ship: StackState) -> void:
	var ids: PackedStringArray = []
	for m in ship.modules:
		ids.append(m.tech_id)
	var water: float = maxf(0.0, Flight.wet_mass(db, ship) - Flight.dry_mass(db, ship)) if not ids.is_empty() else 0.0
	build(db, ids, tanks_for(water + ship.cargo_tanks))


func build(db: ContentDB, tech_ids: PackedStringArray, tanks: int) -> void:
	var key := "%s|%d" % [",".join(tech_ids), tanks]
	if key == _key:
		return
	_key = key
	if _body != null:
		_body.queue_free()
	_body = Node3D.new()
	add_child(_body)
	_x = 0.0
	_box = AABB()
	_jets.clear()
	_rcs.clear()
	var by_type := {"tripulacao": [], "carga": [], "gerador": [], "propulsor": [], "vela": []}
	for id in tech_ids:
		var kind: String = str(db.tech(id).get("type", "carga"))
		if id == "vela_fotonica":
			kind = "vela"
		(by_type[kind if by_type.has(kind) else "carga"] as Array).append(id)
	var crew: Array = by_type["tripulacao"]
	var engines: Array = by_type["propulsor"]
	# A cápsula tem motor próprio, e nada pode ficar atrás de um bocal. Se é o
	# único motor, ela vai na popa e empurra o resto. Se há outros motores na popa,
	# ela viaja na proa, acoplada pelo nariz, com o bocal livre para a frente.
	var pushes: bool = engines.is_empty() and not crew.is_empty()
	if not pushes:
		for id: String in crew:
			_x -= _place(id, Vector3(_x, 0, 0), true).size.x
	for id: String in by_type["carga"]:
		_carry(id)
	for id: String in by_type["vela"]:
		_stack(id)
	if tanks > 0 and not pushes:
		var spine: float = _x
		_stack(TRUSS)
		_tanks_around(tanks, (spine + _x) * 0.5, 0.98)
	for id: String in by_type["gerador"]:
		_stack(id)
	if pushes:
		for id: String in crew:
			var b: AABB = _bounds(id)
			_place(id, Vector3(_x, 0, 0))
			_tanks_around(tanks, _x - b.end.x + 0.12, 1.34)
			_x -= b.size.x
	_engines(engines)
	_body.position = -_box.get_center()
	height = maxf(1.0, _box.size.y)
	length = maxf(1.0, _box.size.x)
	_add_rcs()
	for v: Node in _body.find_children("*", "VisualInstance3D", true, false):
		(v as VisualInstance3D).layers = layer
	span = maxf(1.0, maxf(_box.size.x, _box.size.z))


## Encosta a peça atrás das anteriores.
func _stack(id: String) -> void:
	var b: AABB = _place(id, Vector3(_x, 0, 0))
	_x -= b.size.x * 0.96


## Tanques em volta do eixo, como propulsores laterais: nenhum tampa um bocal.
func _tanks_around(count: int, at_x: float, radius: float) -> void:
	for deg: float in TANK_SLOTS[clampi(count, 0, MAX_TANKS)]:
		var a: float = deg_to_rad(deg)
		var node: Node3D = _spawn(TANK)
		node.position = Vector3(at_x, sin(a) * radius, cos(a) * radius)
		node.rotation.x = PI / 2.0 - a   # as escoras apontam para o eixo
		var size := Vector3(1.9, 0.9, 0.9)
		_grow(AABB(node.position - size * 0.5, size))


func _grow(b: AABB) -> void:
	_box = b if _box.size == Vector3.ZERO else _box.merge(b)


## Carga viaja deitada sobre um trecho de treliça.
func _carry(id: String) -> void:
	var b: AABB = _bounds(id)
	var t: AABB = _bounds(TRUSS)
	var n: int = maxi(1, ceili(b.size.x / t.size.x))
	var start: float = _x
	for i in n:
		_stack(TRUSS)
	var mid: float = (start + _x) * 0.5
	_place(id, Vector3(mid + b.size.x * 0.5, t.size.y * 0.5 + b.size.y * 0.5, 0))


## Um motor fica no eixo; dois ou mais ficam um sobre o outro, numa treliça em pé.
func _engines(ids: Array) -> void:
	if ids.size() < 2:
		for id: String in ids:
			_stack(id)
		return
	var total := 0.0
	for id: String in ids:
		total += _bounds(id).size.y + 0.1
	var t: AABB = _bounds(TRUSS)
	var pieces: int = ceili(total * 0.6 / t.size.x)
	for i in pieces:
		var m: Node3D = _spawn(TRUSS)
		m.rotation.z = PI / 2.0
		m.position = Vector3(_x - t.size.y * 0.5, (float(i) - float(pieces - 1) * 0.5) * t.size.x, 0)
	_x -= t.size.y
	var y: float = total * 0.5
	var longest := 0.0
	for id: String in ids:
		var b: AABB = _bounds(id)
		y -= b.size.y * 0.5 + 0.05
		_place(id, Vector3(_x, y, 0))
		y -= b.size.y * 0.5 + 0.05
		longest = maxf(longest, b.size.x)
	_x -= longest


## Põe a peça com a face da frente em `front` e devolve a caixa dela.
## Peças torneadas já têm o eixo no zero; as outras se centram pela caixa.
func _place(id: String, front: Vector3, flip: bool = false) -> AABB:
	var b: AABB = _bounds(id)
	var node: Node3D = _spawn(id)
	if flip:
		node.rotation.y = PI
		b = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * b
	var mid := Vector3(b.end.x, 0, 0) if ON_AXIS.has(id) else Vector3(b.end.x, b.get_center().y, b.get_center().z)
	node.position = front - mid
	_grow(AABB(b.position + node.position, b.size))
	if NOZZLES.has(id):
		_add_jets(id, front + Vector3(0.0 if flip else -b.size.x, 0, 0), 1.0 if flip else -1.0)
	return b


# ------------------------------------------------------------------ motores
## Acende o motor indicado (0 a 1). Os outros ficam apagados.
func burn(engine_id: String, power: float, room: float = 999.0) -> void:
	for id: String in _jets:
		for m: ShaderMaterial in _jets[id]:
			m.set_shader_parameter("forca", power if id == engine_id else 0.0)
			m.set_shader_parameter("corte", room / float(m.get_meta("alcance")))


## Jatinhos de manobra, usados enquanto a nave gira.
func thrusters(power: float) -> void:
	for m in _rcs:
		m.set_shader_parameter("forca", power)


## +1 se o jato do motor sai pela popa; -1 se sai pela proa (cápsula acoplada pelo nariz).
func push_dir(engine_id: String) -> float:
	if _jets.has(engine_id):
		return float((_jets[engine_id][0] as ShaderMaterial).get_meta("empurra"))
	return 1.0


func _add_jets(id: String, at: Vector3, dir: float) -> void:
	var spec: Dictionary = NOZZLES[id]
	_jets[id] = []
	for off: Vector2 in spec["at"]:
		var r: float = spec["r"]
		var m: ShaderMaterial = _jet(at + Vector3(0, off.x, off.y), Vector3(dir, 0, 0), r, r * float(spec["len"]), spec["cor"])
		m.set_meta("empurra", -dir)
		m.set_meta("alcance", r * float(spec["len"]))
		(_jets[id] as Array).append(m)


func _add_rcs() -> void:
	for spec: Array in [[_box.end.x - 0.9, 1.0], [_box.position.x + 1.1, -1.0]]:
		for side: float in [1.0, -1.0]:
			_rcs.append(_jet(Vector3(spec[0], 0, 0.85 * side), Vector3(0, 0, side), 0.09, 1.1, Color("dfe9ff")))


func _jet(at: Vector3, dir: Vector3, r: float, length_: float, color: Color) -> ShaderMaterial:
	var cone := CylinderMesh.new()
	cone.top_radius = r
	cone.bottom_radius = r * 0.35
	cone.height = 1.0
	cone.cap_top = false
	cone.cap_bottom = false
	cone.radial_segments = 20
	cone.rings = 3
	var mat := ShaderMaterial.new()
	mat.shader = load("res://ui/jato.gdshader")
	mat.set_shader_parameter("cor", color)
	mat.set_shader_parameter("forca", 0.0)
	var inst := MeshInstance3D.new()
	inst.mesh = cone
	inst.material_override = mat
	var y: Vector3 = -dir
	var x: Vector3 = y.cross(Vector3.UP).normalized()
	inst.transform = Transform3D(Basis(x, y * length_, x.cross(y)), at + dir * length_ * 0.5)
	_body.add_child(inst)
	return mat


## Desmonta a nave em pedaços que se afastam (0 = inteira).
func scatter(t: float) -> void:
	var i := 0
	for piece: Node3D in _body.get_children():
		if not piece.has_meta("inicio"):
			piece.set_meta("inicio", piece.transform)
		var start: Transform3D = piece.get_meta("inicio")
		var dir := Vector3(sin(i * 2.4), cos(i * 1.7), sin(i * 3.1 + 1.0)).normalized()
		piece.transform = Transform3D(start.basis.rotated(dir, t * 2.2), start.origin + dir * t * 4.0)
		i += 1


func _spawn(id: String) -> Node3D:
	var path: String = KIT % id
	if not ResourceLoader.exists(path):
		path = KIT % TRUSS
	var node: Node3D = (load(path) as PackedScene).instantiate()
	_body.add_child(node)
	return node


static func _bounds(id: String) -> AABB:
	if _boxes.has(id):
		return _boxes[id]
	var path: String = KIT % id
	if not ResourceLoader.exists(path):
		path = KIT % TRUSS
	var root: Node3D = (load(path) as PackedScene).instantiate()
	var box := AABB()
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = m.transform * m.get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	root.free()
	_boxes[id] = box
	return box
