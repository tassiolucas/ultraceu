"""Cápsula e tanque do Ultracéu, modelados por script no Blender (bpy).

Peças redondas e lisas saem amassadas nos geradores de 3D por IA, então estas
duas são torneadas à mão. Eixo da nave em X, proa em +X, eixo passando por y=z=0.

Uso: python3 tools/pecas_torneadas.py   (grava assets/nave/kit e assets/cartas)
"""
import math
import random
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

RAIZ = Path(__file__).resolve().parents[1]
CORES = dict(  # cor, metal, rugosidade
    branco=((.78, .80, .84), .05, .42), cinza=((.36, .38, .42), .3, .45), escuro=((.045, .05, .06), .35, .4),
    junta=((.12, .13, .16), .1, .7), ouro=((.86, .50, .10), .45, .30), faixa=((.02, .34, .30), .05, .45),
    vidro=((.02, .07, .16), .2, .08), cobre=((.42, .17, .07), .5, .35), laranja=((.85, .26, .03), .05, .5))


def limpar():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for n, (c, me, ru) in CORES.items():
        m = bpy.data.materials.new(n)
        m.use_nodes = True
        b = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
        b.inputs["Base Color"].default_value = (*c, 1)
        b.inputs["Metallic"].default_value = me
        b.inputs["Roughness"].default_value = ru


def malha(vs, fs, mat, liso=True, m=None):
    me = bpy.data.meshes.new("p")
    me.from_pydata([m @ Vector(v) for v in vs] if m else vs, [], fs)
    me.materials.append(bpy.data.materials[mat])
    for p in me.polygons:
        p.use_smooth = liso
    o = bpy.data.objects.new("p", me)
    bpy.context.collection.objects.link(o)
    return o


def torno(perfil, mat, n=56, m=None):
    """Gira o perfil [(x, raio), ...] em torno do eixo X, da proa para a popa."""
    vs, fs = [], []
    for x, r in perfil:
        for k in range(n):
            a = math.tau * k / n
            vs.append((x, r * math.cos(a), r * math.sin(a)))
    for i in range(len(perfil) - 1):
        for k in range(n):
            j = (k + 1) % n
            fs.append((i * n + k, i * n + j, (i + 1) * n + j, (i + 1) * n + k))
    return malha(vs, fs, mat, True, m)


def disco(x, r, e, mat, n=40, m=None):
    return torno([(x + e / 2, 0), (x + e / 2, r), (x - e / 2, r), (x - e / 2, 0)], mat, n, m)


def caixa(c, s, mat, m=None):
    vs = [(c[0] + s[0] / 2 * a, c[1] + s[1] / 2 * b, c[2] + s[2] / 2 * d) for a in (-1, 1) for b in (-1, 1) for d in (-1, 1)]
    return malha(vs, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], mat, False, m)


def barra(a, b, r, mat, m=None):
    a, b = Vector(a), Vector(b)
    d = b - a
    q = Matrix.Translation(a) @ d.to_track_quat("X", "Z").to_matrix().to_4x4()
    return torno([(0, 0), (0, r), (d.length, r), (d.length, 0)][::-1], mat, 12, (m @ q) if m else q)


def manta(x0, x1, r, mat, n=44, passos=9, amassado=.016):
    """Manta térmica: facetas levemente irregulares, como folha metálica."""
    rnd = random.Random(4)
    vs, fs = [], []
    for i in range(passos + 1):
        x = x0 + (x1 - x0) * i / passos
        for k in range(n):
            a = math.tau * k / n
            q = r + (rnd.uniform(-amassado, amassado) if 0 < i < passos else 0)
            vs.append((x, q * math.cos(a), q * math.sin(a)))
    for i in range(passos):
        for k in range(n):
            j = (k + 1) % n
            a, b, c, d = i * n + k, i * n + j, (i + 1) * n + j, (i + 1) * n + k
            fs += [(a, b, c), (a, c, d)] if (i + k) % 2 else [(a, b, d), (b, c, d)]
    return malha(vs, fs, mat, False)


def radial(ang, x, r):
    """Base local cujo +X aponta para fora do casco no ângulo dado (graus; 90 = para cima)."""
    a = math.radians(ang)
    fora = Vector((0, math.cos(a), math.sin(a)))
    lado = Vector((1, 0, 0))
    return Matrix.Translation(Vector((x, 0, 0)) + fora * r) @ Matrix((fora, lado, fora.cross(lado))).transposed().to_4x4()


def domo(x, r, prof, sinal, passos=9):
    return [(x + sinal * prof * math.sin(t), r * math.cos(t)) for t in (math.pi / 2 * i / passos for i in range(passos + 1))]


def capsula_criogenica():
    # porto de acoplamento
    torno([(2.52, .0), (2.52, .19)], "escuro")
    torno([(2.50, .19), (2.58, .21), (2.58, .30), (2.42, .30), (2.42, .37), (2.34, .37), (2.34, .34)], "cinza")
    # cabine cônica, com juntas entre os painéis
    for a, b in ((2.34, 1.96), (1.94, 1.42)):
        raio = lambda x: .34 + (2.34 - x) * .54
        torno([(a, raio(a) - .02), (a, raio(a)), (b, raio(b)), (b, raio(b) - .02)], "branco")
    torno([(2.34, .30), (1.40, .80)], "junta")
    # casco de serviço
    for a, b in ((1.40, .98), (.96, .50)):
        torno([(a, .82), (a - .02, .86), (b + .02, .86), (b, .82)], "branco")
    torno([(1.42, .83), (.48, .83)], "junta")
    torno([(.48, .84), (.47, .895), (.35, .895), (.34, .84)], "faixa")
    # tanque criogênico em manta dourada
    torno([(.34, .85), (.28, .85), (.28, .80)], "cinza")
    manta(.28, -.84, .82, "ouro")
    torno([(-.84, .80), (-.84, .85), (-.92, .85), (-.92, .80), (-1.10, .46), (-1.10, .12)], "cinza")
    for g in (45, 135, 225, 315):
        caixa((.0, -.28, 0), (.07, 1.16, .16), "branco", radial(g, 0, .83))
    # motor: sino com paredes, nervuras e interior acobreado
    sino = [(-1.08 - .92 * t, .17 + .47 * t ** .62) for t in (i / 14 for i in range(15))]
    torno([(-1.02, .24), (-1.10, .24), (-1.10, .17)], "cinza")
    torno(sino, "escuro")
    torno([(x, r - .025) for x, r in reversed(sino)], "cobre")
    torno([(-2.00, .615), (-2.02, .63), (-2.02, .665), (-1.97, .665), (-1.97, .63)][::-1], "cinza")
    for i in (4, 8):
        x, r = sino[i]
        torno([(x + .02, r), (x + .02, r + .02), (x - .02, r + .03), (x - .02, r)], "cinza")
    for g in (30, 150, 270):
        a = math.radians(g)
        barra((-1.0, .5 * math.cos(a), .5 * math.sin(a)), (-1.42, .42 * math.cos(a), .42 * math.sin(a)), .022, "cinza")
    # vigias, escotilha, jatos de manobra e corrimãos
    for g in (20, 60, 120, 160, 200, 240, 300, 340):
        m = radial(g, 1.19, .845)
        torno([(.0, .115), (.045, .11), (.045, .08), (.02, .075)], "cinza", 22, m)
        disco(.022, .078, .01, "vidro", 22, m)
    for g in (35, 145):
        m = radial(g, 1.68, .70) @ Matrix.Rotation(math.radians(28), 4, "Z")
        caixa((.0, 0, 0), (.05, .22, .26), "cinza", m)
        caixa((.02, 0, 0), (.05, .16, .20), "vidro", m)
    m = radial(270, .74, .85)
    caixa((.01, 0, 0), (.04, .36, .42), "cinza", m)
    caixa((.025, 0, 0), (.04, .30, .36), "branco", m)
    for g in (0, 90, 180, 270):
        m = radial(g + 22, .72, .86)
        caixa((.04, 0, 0), (.09, .18, .18), "cinza", m)
        for d in ((0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)):
            d = Vector(d)
            q = m @ Matrix.Translation(Vector((.06, 0, 0)) + d * .08) @ d.to_track_quat("X", "Z").to_matrix().to_4x4()
            torno([(.0, .018), (.09, .045)][::-1], "escuro", 14, q)
    for g in (75, 105):
        m = radial(g, 1.18, .86)
        barra((.06, -.18, 0), (.06, .18, 0), .012, "laranja", m)
        for y in (-.17, .17):
            barra((0, y, 0), (.06, y, 0), .012, "laranja", m)
    # antena de prato, acima dos tanques laterais
    barra((.60, 0, .85), (.60, 0, 1.78), .035, "cinza")
    barra((.86, 0, .85), (.60, 0, 1.40), .02, "cinza")
    q = Matrix.Translation((.60, 0, 1.78)) @ Matrix.Rotation(math.radians(-68), 4, "Y")
    prato = [(.17 * (r / .36) ** 2, r) for r in (.36 * i / 9 for i in range(10))]
    torno(prato, "branco", 36, q)
    torno([(x - .02, r) for x, r in reversed(prato)], "cinza", 36, q)
    barra((0, 0, 0), (.24, 0, 0), .014, "cinza", q)
    disco(.25, .04, .04, "escuro", 14, q)


def tanque():
    """Tanque lateral de 1,8 de comprimento; as escoras (-Z) prendem no eixo da nave."""
    R, L = .42, .62
    torno(domo(L, R - .01, .27, 1)[::-1], "ouro")
    torno(domo(-L, R - .01, .27, -1), "ouro")
    for a, b in ((L, .24), (.22, -.22), (-.24, -L)):
        torno([(a, R - .02), (a - .012, R), (b + .012, R), (b, R - .02)], "branco")
    torno([(L, R - .015), (-L, R - .015)], "junta")
    torno([(.44, R), (.44, R + .012), (.34, R + .012), (.34, R)], "faixa")
    for s in (1, -1):
        torno([(s * L + .025, R - .02), (s * L + .025, R + .02), (s * L - .025, R + .02), (s * L - .025, R - .02)], "cinza")
    caixa((0, 0, R + .015), (1.2, .09, .05), "cinza")
    disco(.90, .07, .05, "cinza", 18)
    barra((-.88, 0, 0), (-.93, 0, 0), .07, "cinza")
    for x in (.45, -.45):
        torno([(x + .03, R), (x + .03, R + .025), (x - .03, R + .025), (x - .03, R)], "cinza")
        for y in (-.16, .16):
            barra((x, y, -R + .03), (x, y * .4, -.68), .03, "cinza")


def junta_tudo(nome):
    for o in list(bpy.data.objects):
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = o.data.name = nome
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=.0004)
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    e = o.modifiers.new("quinas", "EDGE_SPLIT")
    e.split_angle = math.radians(32)
    bpy.ops.object.modifier_apply(modifier="quinas")
    return o


def foto(o, destino):
    s = bpy.context.scene
    w = bpy.data.worlds.new("w")
    s.world = w
    w.use_nodes = True
    f = next(x for x in w.node_tree.nodes if x.type == "BACKGROUND")
    f.inputs[0].default_value = (.75, .84, 1, 1)
    f.inputs[1].default_value = .75
    l = bpy.data.objects.new("l", bpy.data.lights.new("l", "SUN"))
    l.data.energy = 3.2
    l.data.angle = .15
    l.rotation_euler = (.7, .25, .5)
    bpy.context.collection.objects.link(l)
    c = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    bpy.context.collection.objects.link(c)
    c.data.type = "ORTHO"
    c.data.ortho_scale = max(o.dimensions) * 1.15
    s.camera = c
    v = Vector((.62, -.75, .42)).normalized()
    c.location = v * 20 + Vector((.25, 0, .3))
    c.rotation_euler = (-v).to_track_quat("-Z", "Y").to_euler()
    s.render.engine = "CYCLES"
    s.cycles.samples = 64
    s.cycles.use_denoising = False
    s.render.film_transparent = True
    s.render.resolution_x = s.render.resolution_y = 460
    s.view_settings.view_transform = "Standard"
    s.render.filepath = "/tmp/foto.png"
    bpy.ops.render.render(write_still=True)
    from PIL import Image
    im = Image.open("/tmp/foto.png")
    im.crop(im.getchannel("A").getbbox()).save(destino)


if __name__ == "__main__":
    for peca, carta in ((capsula_criogenica, True), (tanque, False)):
        limpar()
        peca()
        o = junta_tudo(peca.__name__)
        bpy.ops.export_scene.gltf(filepath=str(RAIZ / f"assets/nave/kit/{peca.__name__}.glb"), export_format="GLB")
        print("PEÇA", peca.__name__, len(o.data.polygons), [round(x, 2) for x in o.dimensions])
        if carta:
            foto(o, RAIZ / f"assets/cartas/{peca.__name__}.png")
