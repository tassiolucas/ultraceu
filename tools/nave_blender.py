"""Nave de referência do Ultracéu, modelada por script no Blender (bpy).

Uso: python3 tools/nave_blender.py <pasta de saída>   -> nave.glb e nave.png
Eixo longo em X; proa em +X.
"""
import math, sys
from pathlib import Path
import bpy
from mathutils import Vector
fora = Path(sys.argv[1]); fora.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

def mat(nome, cor, metal=0.0, rug=0.5, emite=None):
    m = bpy.data.materials.new(nome); m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*cor, 1); b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rug
    if emite:
        b.inputs["Emission Color"].default_value = (*emite, 1); b.inputs["Emission Strength"].default_value = 3
    return m

BRANCO = mat("casco", (.82, .84, .86), .1, .45); CINZA = mat("trelica", (.33, .35, .39), .6, .4)
OURO = mat("manta", (.85, .52, .12), .7, .35); ESCURO = mat("bocal", (.09, .09, .1), .8, .35)
RADIA = mat("radiador", (.62, .16, .08), .1, .6); AZUL = mat("faixa", (.04, .36, .42), .1, .5)
VIDRO = mat("janela", (.05, .1, .15), .2, .1, (.5, .8, 1))

def fim(o, m, liso=True):
    o.data.materials.append(m)
    for p in o.data.polygons: p.use_smooth = liso and len(p.vertices) == 4
    return o
def cil(x, r1, r2, comp, m, y=0, z=0, v=28):
    bpy.ops.mesh.primitive_cone_add(vertices=v, radius1=r1, radius2=r2, depth=comp, location=(x, y, z), rotation=(0, math.pi / 2, 0))
    return fim(bpy.context.object, m)
def esf(x, r, m, y=0, z=0, ex=1.0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=r, location=(x, y, z)); o = bpy.context.object
    o.scale = (ex, 1, 1); return fim(o, m)
def cx(x, y, z, sx, sy, sz, m, rx=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, z), rotation=(rx, 0, 0)); o = bpy.context.object
    o.scale = (sx, sy, sz); return fim(o, m, False)
def barra(a, b, r=.035):
    a, b = Vector(a), Vector(b); d = b - a
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=r, depth=d.length, location=(a + b) / 2)
    o = bpy.context.object; o.rotation_mode = "QUATERNION"; o.rotation_quaternion = d.to_track_quat("Z", "Y"); return fim(o, CINZA)

# cápsula e habitat
cil(4.55, .78, .3, .9, BRANCO); cil(5.12, .3, .22, .25, CINZA); cil(3.4, .85, .85, 1.4, BRANCO); cil(3.05, .87, .87, .16, AZUL)
for k in range(8):
    a = k * math.pi / 4; esf(3.62, .09, VIDRO, .82 * math.cos(a), .82 * math.sin(a))
# tanques em feixe
for k in range(4):
    a = math.pi / 4 + k * math.pi / 2; y, z = .74 * math.cos(a), .74 * math.sin(a)
    cil(1.4, .58, .58, 1.7, OURO if k % 2 else BRANCO, y, z); esf(2.25, .58, OURO if k % 2 else BRANCO, y, z, .7); esf(.55, .58, OURO if k % 2 else BRANCO, y, z, .7)
# treliça
q = [(.3, .3), (-.3, .3), (-.3, -.3), (.3, -.3)]
for y, z in q: barra((-3.4, y, z), (2.8, y, z), .045)
for i in range(9):
    x = -3.3 + i * .42
    for j in range(4):
        (y1, z1), (y2, z2) = q[j], q[(j + 1) % 4]; barra((x, y1, z1), (x, y2, z2)); barra((x, y1, z1), (x + .42, y2, z2), .025)
# radiadores, escudo, reator e bocal
for s in (1, -1):
    for i in range(3): cx(-2.75 + i * .95, s * 1.6, 0, .85, 2.3, .05, RADIA)
    barra((-3.2, s * .45, 0), (-.4, s * .45, 0), .05)
cil(-3.5, .8, .55, .22, CINZA); cil(-4.05, .42, .42, .9, ESCURO); cil(-4.95, .72, .2, 1.0, ESCURO)
# antena
barra((3.0, 0, .8), (3.0, 0, 1.5)); esf(3.0, .34, BRANCO, 0, 1.6, 1).scale = (1, 1, .35)

objs = [o for o in bpy.data.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in objs: o.select_set(True)
bpy.context.view_layer.objects.active = objs[0]; bpy.ops.object.join()
nave = bpy.context.object; nave.name = "nave"
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
print("triangulos", sum(len(p.vertices) - 2 for p in nave.data.polygons))
bpy.ops.export_scene.gltf(filepath=str(fora / "nave.glb"), export_format="GLB", use_selection=True)

cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); bpy.context.collection.objects.link(cam)
cam.location = (8.5, -11, 6.5); cam.rotation_euler = (Vector((-.2, 0, -.1)) - cam.location).to_track_quat("-Z", "Y").to_euler(); cam.data.lens = 48
bpy.context.scene.camera = cam
for loc, e in (((6, -10, 10), 1700), ((-8, -6, 4), 700), ((0, 10, 6), 600)):
    l = bpy.data.objects.new("l", bpy.data.lights.new("l", "AREA")); l.data.energy = e; l.data.size = 5; l.location = loc
    l.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler(); bpy.context.collection.objects.link(l)
w = bpy.data.worlds.new("w"); bpy.context.scene.world = w; w.use_nodes = True
fundo = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND"); fundo.inputs[0].default_value = (.6, .65, .75, 1); fundo.inputs[1].default_value = .5
s = bpy.context.scene; s.render.engine = "CYCLES"; s.cycles.samples = 24; s.cycles.use_denoising = False; s.cycles.max_bounces = 3
s.render.film_transparent = True; s.render.resolution_x = s.render.resolution_y = 768; s.render.filepath = str(fora / "nave.png"); s.view_settings.view_transform = "Standard"
bpy.ops.render.render(write_still=True)
