"""Kit modular de naves do Ultracéu, modelado por script no Blender (bpy).

Uso: python3 tools/kit_blender.py
Grava assets/nave/kit/<peça>.glb e build/refs/<peça>.png.
Cada peça é centrada no eixo X (proa em +X); o jogo as encosta uma na outra
pela caixa envolvente (ui/ship_model.gd).
"""
import math
from pathlib import Path
import bpy
from mathutils import Vector

RAIZ = Path(__file__).resolve().parents[1] / "assets/nave"
KIT, FOTOS = RAIZ / "kit", RAIZ.parents[1] / "build/refs"
KIT.mkdir(parents=True, exist_ok=True); FOTOS.mkdir(parents=True, exist_ok=True)
CORES = dict(casco=((.80, .82, .85), .1, .45), trelica=((.33, .35, .39), .6, .4), ouro=((.85, .52, .12), .7, .35),
             escuro=((.08, .08, .09), .7, .35), radiador=((.62, .16, .08), .1, .6), faixa=((.04, .36, .42), .1, .5),
             solar=((.03, .07, .28), .4, .25), vela=((.88, .90, .95), .9, .18), laranja=((.80, .30, .04), .1, .5),
             verde=((.16, .38, .24), .1, .5), janela=((.45, .75, 1.0), .0, .2, 2.0), plasma=((.25, .55, 1.0), .0, .3, 4.0),
             brasa=((1.0, .35, .08), .0, .3, 3.0))

def limpar():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for nome, c in CORES.items():
        m = bpy.data.materials.new(nome); m.use_nodes = True
        b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Base Color"].default_value = (*c[0], 1); b.inputs["Metallic"].default_value = c[1]; b.inputs["Roughness"].default_value = c[2]
        if len(c) > 3:
            b.inputs["Emission Color"].default_value = (*c[0], 1); b.inputs["Emission Strength"].default_value = c[3]

def fim(m, liso=True):
    o = bpy.context.object; o.data.materials.append(bpy.data.materials[m])
    for p in o.data.polygons: p.use_smooth = liso and len(p.vertices) == 4
    return o
def cil(x, r1, r2, comp, m, y=0, z=0, v=24):
    """Tronco de cone ao longo de X: r1 na popa, r2 na proa."""
    bpy.ops.mesh.primitive_cone_add(vertices=v, radius1=r1, radius2=r2, depth=comp, location=(x, y, z), rotation=(0, math.pi / 2, 0)); return fim(m)
def esf(x, r, m, y=0, z=0, esc=(1, 1, 1), s=20):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=s, ring_count=s // 2, radius=r, location=(x, y, z)); bpy.context.object.scale = esc; return fim(m)
def cx(x, y, z, sx, sy, sz, m, rx=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, z), rotation=(rx, 0, 0)); bpy.context.object.scale = (sx, sy, sz); return fim(m, False)
def anel(x, r, e, m):
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=e, major_segments=28, minor_segments=8, location=(x, 0, 0), rotation=(0, math.pi / 2, 0)); return fim(m)
def barra(a, b, r=.035, m="trelica"):
    a, b = Vector(a), Vector(b); d = b - a
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=r, depth=d.length, location=(a + b) / 2)
    o = bpy.context.object; o.rotation_mode = "QUATERNION"; o.rotation_quaternion = d.to_track_quat("Z", "Y"); return fim(m)
def viga(x0, x1, l=.3):
    q = [(l, l), (-l, l), (-l, -l), (l, -l)]; n = max(1, round((x1 - x0) / .45)); p = (x1 - x0) / n
    for y, z in q: barra((x0, y, z), (x1, y, z), .045)
    for i in range(n + 1):
        x = x0 + i * p
        for j in range(4):
            (y1, z1), (y2, z2) = q[j], q[(j + 1) % 4]; barra((x, y1, z1), (x, y2, z2))
            if i < n: barra((x, y1, z1), (x + p, y2, z2), .025)
def radiadores(x, n, larg, m="radiador"):
    for s in (1, -1):
        for i in range(n): cx(x + i * .8, s * (.45 + larg / 2), 0, .7, larg, .05, m)
        barra((x - .4, s * .42, 0), (x + n * .8 - .4, s * .42, 0), .05)

def capsula_criogenica():
    cil(1.9, .8, .3, 1.0, "casco"); cil(2.5, .3, .22, .24, "trelica"); cil(.8, .86, .86, 1.2, "casco"); cil(.35, .89, .89, .14, "faixa")
    for k in range(8):
        a = k * math.pi / 4; esf(1.0, .1, "janela", .82 * math.cos(a), .82 * math.sin(a), s=10)
    cil(-.4, .8, .8, 1.1, "ouro"); cil(-1.05, .5, .8, .2, "trelica"); cil(-1.55, .6, .2, .8, "escuro")
    barra((.7, 0, .8), (.7, 0, 1.4)); esf(.7, .32, "casco", 0, 1.5, (1, 1, .35))
def motor_nuclear_termico():
    viga(.2, 1.6); radiadores(.5, 2, 1.3); cil(0, .8, .55, .25, "trelica"); cil(-.55, .45, .45, .9, "escuro")
    for k in range(6):
        a = k * math.pi / 3; cil(-.55, .08, .08, .85, "laranja", .46 * math.cos(a), .46 * math.sin(a), 10)
    cil(-1.6, .8, .2, 1.25, "escuro"); cil(-2.2, .7, .7, .03, "brasa")
def propulsor_hall():
    viga(.1, 1.0, .25); cx(0, 0, 0, .16, 1.7, 1.7, "casco")
    for y in (-.45, .45):
        for z in (-.45, .45):
            cil(-.25, .36, .36, .35, "trelica", y, z); cil(-.44, .27, .27, .04, "plasma", y, z); cil(-.45, .11, .11, .08, "escuro", y, z)
def motor_ionico():
    viga(.1, 1.0, .25); cil(-.1, .95, .5, .4, "casco"); cil(-.45, .95, .95, .35, "trelica"); cil(-.64, .82, .82, .04, "plasma")
    for i in range(-3, 4): cx(-.67, i * .23, 0, .02, .03, 1.55, "escuro"); cx(-.67, 0, i * .23, .02, 1.55, .03, "escuro")
    esf(.45, .3, "ouro", .5, 0); esf(.45, .3, "ouro", -.5, 0)
def vela_fotonica():
    cil(0, .35, .35, .7, "trelica"); L = 3.6
    pt = [(0, L, 0), (0, 0, L), (0, -L, 0), (0, 0, -L)]
    for p in pt: barra((0, 0, 0), p, .05)
    for k in range(4):
        a, b = pt[k], pt[(k + 1) % 4]; me = bpy.data.meshes.new("v"); c = Vector((.0, 0, 0)); a2, b2 = Vector(a) * .97, Vector(b) * .97
        g = .16; d = (a2 + b2).normalized() * g; vs = [c + d, a2 + d * .4, (a2 + b2) / 2 * .93 + Vector((-.25, 0, 0)), b2 + d * .4]
        vs += [v + Vector((-.02, 0, 0)) for v in vs]
        me.from_pydata(vs, [], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]); me.update()
        o = bpy.data.objects.new("v", me); bpy.context.collection.objects.link(o); me.materials.append(bpy.data.materials["vela"])
def painel_fotovoltaico():
    viga(-.55, .55)
    for s in (1, -1):
        barra((0, s * .3, 0), (0, s * 4.3, 0), .05)
        for i in range(4): cx(0, s * (.95 + i * .95), 0, 1.35, .88, .04, "solar"); cx(0, s * (.95 + i * .95), 0, .04, .88, .06, "casco"); cx(0, s * (1.42 + i * .95), 0, 1.35, .04, .06, "casco")
def gerador_nuclear():
    viga(-1.1, 1.1); cil(-.75, .5, .7, .5, "trelica"); esf(-.35, .52, "escuro"); anel(-.35, .56, .06, "laranja")
    for y in (.5, -.5): cil(.4, .2, .2, .9, "verde", 0, y); esf(.85, .2, "verde", 0, y, s=12)
    radiadores(-.5, 2, 2.0, "casco")
def robo_minerador():
    cx(0, 0, .15, 1.5, .95, .6, "laranja"); cx(.35, 0, .6, .6, .7, .35, "casco"); esf(.68, .1, "janela", .2, .62, s=10); esf(.68, .1, "janela", -.2, .62, s=10)
    for s in (1, -1):
        cx(0, s * .62, -.25, 1.75, .28, .45, "escuro")
        for i in range(4):
            bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=.2, depth=.34, location=(-.6 + i * .4, s * .62, -.32), rotation=(math.pi / 2, 0, 0)); fim("trelica")
    barra((.7, 0, .3), (1.25, 0, .55), .09, "trelica"); barra((1.25, 0, .55), (1.45, 0, .05), .08, "trelica"); cil(1.5, .24, .02, .5, "escuro", 0, -.1, 10)
    cil(-.6, .25, .25, .5, "ouro", 0, .65)
def refinaria_isru():
    cx(0, 0, -.55, 2.3, 1.5, .12, "trelica")
    for x, z, m in ((-.75, 0, "ouro"), (0, .1, "casco"), (.75, 0, "verde")):
        bpy.ops.mesh.primitive_cylinder_add(vertices=22, radius=.34, depth=1.0 + z, location=(x, -.3, z), rotation=(0, 0, 0)); fim(m); esf(x, .34, m, -.3, .5 + z * 1.5, (1, 1, .5))
    cx(0, .42, -.15, 1.8, .55, .7, "casco"); cx(-.5, .42, .28, .5, .4, .2, "laranja"); cx(.5, .71, -.1, .7, .03, .3, "faixa")
    for z in (.15, .4): barra((-.75, -.3, z), (.75, -.3, z), .05, "laranja")
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=.09, depth=.9, location=(.7, .45, .6)); fim("escuro"); esf(.7, .09, "brasa", .45, 1.05, s=10)
def tanque():
    cil(0, .74, .74, .75, "casco", v=30); esf(.37, .74, "casco", esc=(.42, 1, 1)); esf(-.37, .74, "casco", esc=(.42, 1, 1)); cil(0, .76, .76, .12, "faixa", v=30)
def tanque_carga():
    cil(0, .74, .74, .75, "ouro", v=30); esf(.37, .74, "ouro", esc=(.42, 1, 1)); esf(-.37, .74, "ouro", esc=(.42, 1, 1))
def trelica(): viga(-.9, .9)

def foto(nome, o):
    pts = [o.matrix_world @ Vector(c) for c in o.bound_box]; mi = Vector([min(p[i] for p in pts) for i in range(3)]); ma = Vector([max(p[i] for p in pts) for i in range(3)])
    c = (mi + ma) / 2; r = (ma - mi).length / 2; d = Vector((.62, -.75, .5)).normalized()
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); bpy.context.collection.objects.link(cam); cam.data.type = "ORTHO"; cam.data.ortho_scale = r * 2.02
    cam.location = c + d * 20; cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler(); s = bpy.context.scene; s.camera = cam
    for dv, e in ((Vector((.3, -1, 1)), 3.2), (Vector((-1, -.4, .2)), 1.4)):
        l = bpy.data.objects.new("l", bpy.data.lights.new("l", "SUN")); l.data.energy = e; l.rotation_euler = (-dv).to_track_quat("-Z", "Y").to_euler(); bpy.context.collection.objects.link(l)
    w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True; f = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND"); f.inputs[0].default_value = (.55, .65, .85, 1); f.inputs[1].default_value = .7
    s.render.engine = "CYCLES"; s.cycles.samples = 32; s.cycles.use_denoising = False; s.cycles.max_bounces = 3; s.render.film_transparent = True
    s.render.resolution_x = s.render.resolution_y = 768; s.view_settings.view_transform = "Standard"; s.render.filepath = str(FOTOS / f"{nome}.png"); bpy.ops.render.render(write_still=True)

for f in (capsula_criogenica, motor_nuclear_termico, propulsor_hall, motor_ionico, vela_fotonica, painel_fotovoltaico, gerador_nuclear, robo_minerador, refinaria_isru, tanque, tanque_carga, trelica):
    limpar(); f(); bpy.ops.object.select_all(action="DESELECT"); objs = [o for o in bpy.data.objects if o.type == "MESH"]
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1: bpy.ops.object.join()
    o = bpy.context.object; o.name = f.__name__; bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    print("PECA", f.__name__, sum(len(p.vertices) - 2 for p in o.data.polygons))
    bpy.ops.export_scene.gltf(filepath=str(KIT / f"{f.__name__}.glb"), export_format="GLB", use_selection=True, export_texcoords=False)
    if f.__name__ not in ("tanque_carga", "trelica"): foto(f.__name__, o)
