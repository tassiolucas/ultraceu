"""Põe as peças geradas no padrão do jogo: proa em +X, tamanho do kit, cor linear, menos faces.

Uso: python normaliza.py <pasta com as peças geradas> <pasta do kit do Blender> <pasta de saída>
"""
import math
import sys
from pathlib import Path

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector

FACES = 18000
# giro em torno do eixo vertical (graus) e ajuste de tamanho
PECAS = {
    "capsula_criogenica": (90, 1.0), "motor_nuclear_termico": (180, 1.0), "propulsor_hall": (0, 1.0),
    "motor_ionico": (90, 1.0), "gerador_nuclear": (0, 1.0), "robo_minerador": (90, 1.0),
    "refinaria_isru": (0, 1.0), "tanque": (90, 1.0), "painel_fotovoltaico": (0, 1.0), "vela_fotonica": (0, 0.8),
}


def caixa(obs):
    p = np.array([o.matrix_world @ Vector(c) for o in obs for c in o.bound_box])
    return p.min(0), p.max(0)


def abre(f):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(f))
    return [o for o in bpy.data.objects if o.type == "MESH"]


ger, kit, out = map(Path, sys.argv[1:4])
out.mkdir(parents=True, exist_ok=True)
for nome, (giro, ajuste) in PECAS.items():
    a, b = caixa(abre(kit / f"{nome}.glb"))
    alvo = float((b - a).max()) * ajuste
    o = abre(ger / f"{nome}.glb")[0]
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    o.data.transform(Matrix.Rotation(math.radians(giro), 4, "Z") @ o.matrix_world)
    o.matrix_world = Matrix.Identity(4)
    if nome == "gerador_nuclear":  # um painel saiu queimado: espelha o lado bom (y < 0)
        m = o.modifiers.new("e", "MIRROR")
        m.use_axis = (False, True, False)
        m.use_bisect_axis = (False, True, False)
        m.use_bisect_flip_axis = (False, True, False)
        bpy.ops.object.modifier_apply(modifier="e")
    n = len(o.data.polygons)
    if n > FACES:
        d = o.modifiers.new("d", "DECIMATE")
        d.ratio = FACES / n
        bpy.ops.object.modifier_apply(modifier="d")
    a, b = caixa([o])
    o.data.transform(Matrix.Scale(alvo / float((b - a).max()), 4) @ Matrix.Translation(Vector(-(a + b) / 2)))
    cor = o.data.color_attributes[0]
    v = np.empty(len(cor.data) * 4, np.float32)
    cor.data.foreach_get("color", v)
    v = v.reshape(-1, 4)
    v[:, :3] = np.where(v[:, :3] <= .04045, v[:, :3] / 12.92, ((v[:, :3] + .055) / 1.055) ** 2.4)
    cor.data.foreach_set("color", v.ravel())
    o.data.color_attributes.active_color = cor
    o.data.color_attributes.render_color_index = 0
    for p in o.data.polygons:
        p.use_smooth = True
    mat = bpy.data.materials.new(nome)
    mat.use_nodes = True
    bs = next(x for x in mat.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
    bs.inputs["Roughness"].default_value = .5
    bs.inputs["Metallic"].default_value = .15
    at = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    at.layer_name = cor.name
    mat.node_tree.links.new(at.outputs[0], bs.inputs["Base Color"])
    o.data.materials.clear()
    o.data.materials.append(mat)
    o.name = o.data.name = nome
    bpy.ops.export_scene.gltf(filepath=str(out / f"{nome}.glb"), export_format="GLB", export_vertex_color="MATERIAL")
    a, b = caixa([o])
    print("PEÇA", nome, len(o.data.polygons), (b - a).round(2), (out / f"{nome}.glb").stat().st_size)
