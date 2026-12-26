class_name FlightScene extends Control
## Cenas curtas do voo em tela cheia: partida, aerofrenagem, pouso, decolagem e
## perda. As regras já resolveram tudo; aqui só se mostra. Tocar pula a cena.

signal finished

const TIMES := {"partida": 3.6, "aerofreio": 3.4, "pouso": 4.4, "decolagem": 4.0, "perda": 3.4}

var kind := ""
var clock := 0.0
var frozen := false              # capturas de tela
var skip_all := false

var _view: SubViewport
var _picture: TextureRect
var _world: Node3D
var _cam: Camera3D
var _ship: ShipModel
var _env: Environment
var _sun: DirectionalLight3D
var _back: MeshInstance3D        # paisagem
var _planet: MeshInstance3D
var _air: MeshInstance3D
var _shadow: MeshInstance3D
var _plasma: MeshInstance3D
var _chute: Node3D
var _dust: CPUParticles3D
var _sparks: CPUParticles3D
var _flash: MeshInstance3D
var _caption: Label
var _engine := ""
var _powered := true
var _size := 6.0                 # comprimento da nave


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_picture = TextureRect.new()
	_picture.texture = _view.get_texture()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	_world = Node3D.new()
	_view.add_child(_world)
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color.BLACK
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color("a9bbe0")
	var we := WorldEnvironment.new()
	we.environment = _env
	_world.add_child(we)
	_sun = DirectionalLight3D.new()
	_world.add_child(_sun)
	_cam = Camera3D.new()
	_cam.fov = 35.0
	_cam.far = 900.0
	_world.add_child(_cam)
	_ship = ShipModel.new()
	_world.add_child(_ship)
	_back = _quad(Vector2(1, 1), false)
	_shadow = _quad(Vector2(1, 1), true)
	_build_planet()
	_build_effects()
	var bar := MarginContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	for side in ["left", "right", "bottom"]:
		bar.add_theme_constant_override("margin_" + side, 18)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var h: HBoxContainer = Style.row(10)
	bar.add_child(h)
	_caption = Style.para("", 22, Style.INK, 750)
	_caption.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_caption.add_theme_constant_override("outline_size", 6)
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	h.add_child(_caption)
	h.add_child(Style.button("Pular cenas", "ano", func() -> void:
		skip_all = true
		clock = 99.0))


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and clock > 0.3:
		clock = 99.0


func _quad(size_: Vector2, soft: bool) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size_
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if soft:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		m.albedo_texture = t
	q.material = m
	var inst := MeshInstance3D.new()
	inst.mesh = q
	_world.add_child(inst)
	return inst


func _build_planet() -> void:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 128
	sphere.rings = 64
	sphere.radius = 1.0
	sphere.height = 2.0
	_planet = MeshInstance3D.new()
	_planet.mesh = sphere
	_world.add_child(_planet)
	_air = MeshInstance3D.new()
	_air.mesh = sphere
	var am := ShaderMaterial.new()
	am.shader = load("res://ui/atmosfera.gdshader")
	_air.material_override = am
	_world.add_child(_air)


func _particles(amount: int, life: float, size_: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	var q := QuadMesh.new()
	q.size = Vector2(size_, size_)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = ((_shadow.mesh as QuadMesh).material as StandardMaterial3D).albedo_texture
	q.material = m
	p.mesh = q
	p.emitting = false
	_world.add_child(p)
	return p


func _fade(from: Color) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	g.colors = PackedColorArray([Color(from, 0.0), from, Color(from, 0.0)])
	return g


func _build_effects() -> void:
	_plasma = MeshInstance3D.new()
	var bow := SphereMesh.new()
	bow.radial_segments = 48
	bow.rings = 24
	_plasma.mesh = bow
	var pm := ShaderMaterial.new()
	pm.shader = load("res://ui/plasma.gdshader")
	_plasma.material_override = pm
	_world.add_child(_plasma)
	_chute = Node3D.new()
	_world.add_child(_chute)
	var dome := SphereMesh.new()
	dome.is_hemisphere = true
	dome.radius = 1.0
	dome.height = 0.75
	dome.radial_segments = 32
	var cloth := MeshInstance3D.new()
	cloth.mesh = dome
	var cm := ShaderMaterial.new()
	cm.shader = load("res://ui/paraquedas.gdshader")
	cloth.material_override = cm
	_chute.add_child(cloth)
	for k in 10:
		var a: float = TAU * k / 10.0
		var line := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.006
		cyl.bottom_radius = 0.006
		cyl.height = 1.0
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color("d8dce6")
		cyl.material = lm
		line.mesh = cyl
		var top := Vector3(cos(a), 0, sin(a))
		var low := Vector3(0, -1.9, 0)
		var y: Vector3 = top - low
		var x: Vector3 = y.cross(Vector3.FORWARD).normalized()
		line.transform = Transform3D(Basis(x, y, x.cross(y).normalized()), (top + low) * 0.5)
		_chute.add_child(line)
	_dust = _particles(90, 1.5, 2.6)
	_dust.direction = Vector3(1, 0.12, 0)
	_dust.spread = 180.0
	_dust.flatness = 0.9
	_dust.gravity = Vector3(0, 0.25, 0)
	_dust.scale_amount_min = 0.5
	_dust.scale_amount_max = 1.3
	_sparks = _particles(60, 0.55, 0.5)
	_sparks.spread = 14.0
	_sparks.gravity = Vector3.ZERO
	_sparks.color_ramp = _fade(Color(1.0, 0.62, 0.25, 0.9))
	_flash = _quad(Vector2(1, 1), true)
	var fm := (_flash.mesh as QuadMesh).material as StandardMaterial3D
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.billboard_keep_scale = true


# ------------------------------------------------------------------ tocar
## ids e tanks: como a nave estava; place: {"body", "node", "site"}; powered: pouso com motor.
func play(p_kind: String, db: ContentDB, ids: PackedStringArray, tanks: int, engine_id: String, place: Dictionary, caption: String, powered: bool = true) -> void:
	if skip_all:
		return
	kind = p_kind
	_engine = engine_id
	_powered = powered
	_caption.text = caption
	_ship.build(db, ids, tanks)
	_size = _ship.length
	_ship.transform = Transform3D.IDENTITY
	_ship.burn("", 0.0)
	_ship.thrusters(0.0)
	_ship.scatter(0.0)
	_stage(place)
	clock = 0.0
	visible = true
	_fit()
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	modulate.a = 0.0
	_animate(0.0)
	await finished
	visible = false
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_dust.emitting = false
	_sparks.emitting = false


func _fit() -> void:
	var sharp: float = minf(1.5, get_viewport().get_screen_transform().get_scale().x)
	_view.size = Vector2i((size * sharp).max(Vector2(16, 16)))


func _process(delta: float) -> void:
	if not visible or frozen:
		return
	clock += minf(delta, 0.05) if clock < 90.0 else 0.0
	var total: float = TIMES[kind]
	if clock >= total:
		modulate.a = 0.0
		finished.emit()
		return
	modulate.a = minf(smoothstep(0.0, 0.3, clock), 1.0 - smoothstep(total - 0.25, total, clock))
	_animate(clock)


func _landscape(body: String, node: String) -> String:
	if body == "marte":
		return "polo" if node == "marte_boreal" else "marte"
	if body in ["lua", "mercurio"]:
		return "lua"
	return "venus" if body == "venus" else "asteroide"


func _stage(place: Dictionary) -> void:
	var ground: bool = kind in ["pouso", "decolagem"]
	_back.visible = true
	_shadow.visible = ground
	_planet.visible = not ground
	_air.visible = false
	_plasma.visible = kind == "aerofreio"
	_chute.visible = kind == "pouso" and not _powered
	_flash.visible = kind == "perda"
	_dust.emitting = false
	_sparks.emitting = kind == "aerofreio"
	var land_mat := (_back.mesh as QuadMesh).material as StandardMaterial3D
	land_mat.albedo_color = Color.WHITE if ground else Color(0.62, 0.62, 0.7)
	land_mat.albedo_texture = load("res://assets/cenas/ceu.jpg")
	_env.ambient_light_energy = 0.55 if not ground else 0.8
	_sun.light_energy = 1.7
	_sun.rotation_degrees = Vector3(-32, -55, 0)
	var body: String = str(place.get("body", ""))
	if ground:
		var land: String = _landscape(body, str(place.get("node", "")))
		land_mat.albedo_texture = load("res://assets/cenas/cena_%s.jpg" % land)
		_env.ambient_light_color = {"marte": Color("e8b48a"), "polo": Color("ead9c8"), "lua": Color("c3cad8"), "asteroide": Color("b9c0ce"), "venus": Color("f1e2ad")}[land]
		_dust.color_ramp = _fade({"marte": Color(0.80, 0.45, 0.27, 0.55), "polo": Color(0.95, 0.90, 0.86, 0.6), "lua": Color(0.62, 0.62, 0.64, 0.5), "asteroide": Color(0.38, 0.38, 0.41, 0.5), "venus": Color(1.0, 0.95, 0.75, 0.4)}[land])
		_shadow.visible = land != "venus"
		return
	var tex: String = body if ResourceLoader.exists("res://assets/mundos/%s.jpg" % body) and body not in ["fobos", "deimos"] else ""
	_planet.visible = tex != "" and kind != "perda"
	if _planet.visible:
		var pm := StandardMaterial3D.new()
		pm.albedo_texture = load("res://assets/mundos/%s.jpg" % tex)
		pm.roughness = 1.0
		_planet.material_override = pm
		_air.visible = tex in ["terra", "marte", "venus"]
		(_air.material_override as ShaderMaterial).set_shader_parameter("cor", {"terra": Color(0.3, 0.6, 1.0), "venus": Color(1.0, 0.75, 0.35)}.get(tex, Color(1.0, 0.45, 0.25)))


func _shake(amount: float) -> Vector3:
	return Vector3(sin(clock * 71.0) + sin(clock * 43.0), sin(clock * 83.0) + sin(clock * 57.0), 0) * amount * 0.5


func _animate(t: float) -> void:
	match kind:
		"partida":
			_animate_departure(t)
		"aerofreio":
			_animate_aerobrake(t)
		"pouso":
			_animate_ground(t, false)
		"decolagem":
			_animate_ground(t, true)
		"perda":
			_animate_loss(t)


## Quanto a câmera precisa recuar para a nave caber, em pé ou deitada.
func _reach(across: float, up: float, fill: float) -> float:
	var half: float = tan(deg_to_rad(_cam.fov * 0.5))
	var aspect: float = maxf(0.3, size.x / maxf(1.0, size.y))
	return maxf(up / (2.0 * half), across / (2.0 * half * aspect)) / fill


func _planet_at(center: Vector3, r: float, turn: float) -> void:
	_planet.transform = Transform3D(Basis.from_euler(Vector3(0.35, turn, 0.2)).scaled(Vector3.ONE * r), center)
	_air.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * r * 1.035), center)


## Céu ou paisagem ao fundo, cobrindo a tela inteira sem esticar.
func _place_back(ratio: float, zoom: float, slide: Vector2) -> void:
	var far := 420.0
	var tall: float = 2.0 * far * tan(deg_to_rad(_cam.fov * 0.5)) * zoom
	var q: float = maxf(tall, tall * (size.x / maxf(1.0, size.y)) / ratio)
	var b: Basis = _cam.basis
	_back.transform = Transform3D(Basis(b.x * q * ratio, b.y * q, b.z), _cam.position - b.z * far + (b.x * slide.x + b.y * slide.y) * q)


func _animate_departure(t: float) -> void:
	var push: float = _ship.push_dir(_engine)
	var turn: float = smoothstep(0.2, 1.15, t)
	_ship.thrusters(1.0 if t > 0.2 and t < 0.6 or t > 0.85 and t < 1.15 else 0.0)
	var fire: float = smoothstep(1.35, 1.6, t)
	_ship.burn(_engine, fire)
	var run: float = maxf(0.0, t - 1.5)
	var x: float = 0.9 * _size * run * run
	_ship.rotation = Vector3(0.35 - 0.2 * turn, (0.0 if push > 0.0 else PI) + lerpf(1.5, 0.28, turn), lerpf(-0.35, 0.06, turn))
	_ship.position = Vector3(x, 0.03 * x, -0.25 * x)
	var d: float = _reach(_size * 1.3, _ship.height * 2.0, 0.62)
	_cam.position = Vector3(x * 0.72 - _size * 0.1, _size * 0.16, d) + _shake(0.03 * _size * fire * exp(-run * 1.2))
	_cam.look_at(Vector3(x * 0.8, 0, 0))
	_planet_at(Vector3(-46.0, -58.0, -120.0), 62.0, 0.6 + t * 0.02)
	_place_back(2.0, 1.25, Vector2(-0.02 * t, 0))


func _animate_aerobrake(t: float) -> void:
	var heat: float = smoothstep(0.3, 1.0, t) * (1.0 - smoothstep(2.6, 3.2, t))
	_ship.rotation = Vector3(0.15 * sin(t * 3.0), PI + 0.35, 0.22 + 0.03 * sin(t * 17.0) * heat)
	_ship.position = Vector3.ZERO
	var dir: Vector3 = -_ship.basis.x   # a popa vai na frente, como escudo
	_plasma.visible = heat > 0.01
	var r: float = maxf(_ship.height, 2.2) * 0.62
	var y: Vector3 = Vector3.UP
	var z: Vector3 = dir.cross(y).normalized()
	_plasma.transform = Transform3D(Basis(dir * _size * 0.75, z.cross(dir).normalized() * r * 1.5, z * r * 1.5), dir * _size * 0.12)
	var pm := _plasma.material_override as ShaderMaterial
	pm.set_shader_parameter("forca", heat)
	_sparks.emitting = heat > 0.1
	_sparks.position = dir * _size * 0.45
	_sparks.direction = -dir
	_sparks.initial_velocity_min = _size * 3.0
	_sparks.initial_velocity_max = _size * 5.0
	_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_sparks.emission_sphere_radius = r
	var d: float = _reach(_size * 1.5, _ship.height * 2.4, 0.62)
	_cam.position = Vector3(_size * (0.35 - 0.12 * t), _size * 0.2, d) + _shake(0.035 * _size * heat)
	_cam.look_at(Vector3.ZERO)
	_planet_at(Vector3(10.0, -106.0, -70.0), 98.0, 1.0 + t * 0.09)
	_place_back(2.0, 1.25, Vector2(0.02 * t, 0))


func _animate_ground(t: float, up: bool) -> void:
	var wide: float = _ship.span
	var d: float = _reach(wide * 1.2, _size * (2.3 if up or _powered else 3.6), 1.0)
	var eye: float = d * 0.15
	var h := 0.0
	var fire := 0.0
	if up:
		fire = smoothstep(0.7, 1.0, t)
		var run: float = maxf(0.0, t - 1.15)
		h = 0.42 * _size * run * run
	else:
		var fall: float = clampf(1.0 - t / 3.1, 0.0, 1.0)
		h = _size * 2.6 * pow(fall, 1.7)
		fire = (1.0 if _powered else 0.0) * (1.0 - smoothstep(3.05, 3.2, t))
	var tail_first: float = _ship.push_dir(_engine)   # o motor em uso fica embaixo
	_ship.rotation = Vector3(0, 0, PI * 0.5 * tail_first)
	_ship.rotate_y(0.55 + 0.05 * t)
	_ship.position = Vector3(0, _size * 0.5 + h, 0)
	_ship.burn(_engine, fire, h + 0.35)
	_ship.thrusters(0.7 if not up and t < 2.6 and fmod(t, 0.7) < 0.22 else 0.0)
	var near: float = 1.0 - clampf(h / (_size * 1.4), 0.0, 1.0)
	_dust.emitting = (fire > 0.1 and near > 0.05) or (not up and not _powered and t > 3.0 and t < 3.3)
	_dust.position = Vector3(0, 0.15 * _size, 0)
	_dust.initial_velocity_min = _size * 0.5
	_dust.initial_velocity_max = _size * 1.5
	_dust.scale_amount_min = _size * 0.09
	_dust.scale_amount_max = _size * 0.26
	var tilt: float = clampf((h - _size * 0.9) / d, 0.0, 0.5) * 0.75
	_cam.position = Vector3(0, eye, d) + _shake(0.012 * _size * fire * near)
	_cam.rotation = Vector3(atan(tilt), 0, 0)
	# A paisagem acompanha só parte do movimento da câmera, para o céu nunca acabar.
	_place_back(2.4, 1.12, Vector2(0, -0.06 * smoothstep(0.0, 0.37, tilt)))
	var s: float = wide * (0.75 + 0.5 * (1.0 - near))
	_shadow.transform = Transform3D(Basis(Vector3(s, 0, 0), Vector3(0, 0, -s * 0.6), Vector3(0, 1, 0)), Vector3(0.12 * s, 0.02, 0))
	((_shadow.mesh as QuadMesh).material as StandardMaterial3D).albedo_color = Color(0.03, 0.02, 0.03, 0.75 * near)
	var open: float = smoothstep(0.1, 0.8, t) * (1.0 - smoothstep(3.1, 3.7, t))
	_chute.position = _ship.position + Vector3(0.05 * _size * sin(t * 2.0), _size * 0.5 + _size * 0.95, 0)
	_chute.scale = Vector3(maxf(0.02, open), maxf(0.05, open), maxf(0.02, open)) * _size * 0.5


func _animate_loss(t: float) -> void:
	var boom: float = maxf(0.0, t - 0.7)
	_ship.rotation = Vector3(0.5 * t, 0.7 + 0.3 * t, 0.3 + 0.2 * t)
	_ship.scatter(_size * 0.35 * (1.0 - exp(-boom * 0.9)))
	var glow: float = 0.0 if boom <= 0.0 else exp(-boom * 1.5)
	_flash.scale = Vector3.ONE * maxf(0.01, _size * (1.0 + 7.0 * (1.0 - exp(-boom * 4.0))))
	((_flash.mesh as QuadMesh).material as StandardMaterial3D).albedo_color = Color(1.0, 0.62 * glow + 0.25, 0.35 * glow + 0.05, 1.0) * glow
	var d: float = _reach(_size * 1.8, _size * 1.6, 0.7)
	_cam.position = Vector3(0, _size * 0.15, d) + _shake(0.1 * _size * glow)
	_cam.look_at(Vector3.ZERO)
	_place_back(2.0, 1.25, Vector2.ZERO)
