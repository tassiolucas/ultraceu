#!/usr/bin/env python3
"""Prepara texturas e formas dos mundos a partir de arquivos públicos da NASA.

Uso: python3 tools/mundos.py <NASA-3D-Resources> <pasta com earth.jpg, moon.jpg, stars.jpg>
"""
import sys
from pathlib import Path
import numpy as np, trimesh, fast_simplification
from PIL import Image, ImageFilter
Image.MAX_IMAGE_PIXELS = None
nasa, extra = Path(sys.argv[1]), Path(sys.argv[2])
raiz = Path(__file__).resolve().parents[1] / "assets"
T = nasa / "Images and Textures"

def salvar(im, nome, larg=1024):
    im.convert("RGB").resize((larg, larg // 2), Image.LANCZOS).save(raiz / "mundos" / f"{nome}.jpg", quality=88)

salvar(Image.open(extra / "earth.jpg"), "terra", 2048)
salvar(Image.open(extra / "moon.jpg"), "lua")
for nome, d in dict(venus="Venus", marte="Mars", fobos="Mars - Phobos", deimos="Mars - Deimos", jupiter="Jupiter").items():
    salvar(Image.open(T / d / f"{d}.jpg"), nome)
# Mercúrio e Ceres não têm mapa neste acervo: usam o relevo da Lua recolorido (ver CREDITOS.md).
lua = np.asarray(Image.open(extra / "moon.jpg").convert("L").resize((1024, 512)), float) / 255
rng = np.random.default_rng(4)
for nome, cor, giro in (("mercurio", (205, 182, 158), 300), ("ceres", (140, 142, 150), 640)):
    base = np.roll(lua, giro, 1)[::-1]
    base = 0.45 + 0.6 * (base - base.mean()) + 0.25
    salvar(Image.fromarray(np.clip(base[..., None] * np.array(cor), 0, 255).astype("uint8")), nome)
# Céu: Via Láctea da NASA esmaecida e estrelas nítidas por cima.
ceu = np.asarray(Image.open(extra / "stars.jpg").convert("RGB").resize((2048, 1024)).filter(ImageFilter.GaussianBlur(5)), float) * 0.75
ceu = np.clip(ceu, 0, 70) + np.array([4, 6, 13])
for _ in range(5200):
    lat = np.arcsin(rng.uniform(-1, 1)); y = int((0.5 - lat / np.pi) * 1023); x = rng.integers(0, 2047)
    b = 60 + 195 * rng.random() ** 5
    ceu[y, x] = np.maximum(ceu[y, x], b * np.array([1, rng.uniform(.88, 1), rng.uniform(.8, 1)]))
Image.fromarray(np.clip(ceu, 0, 255).astype("uint8")).save(raiz / "mundos" / "ceu.jpg", quality=90)

def gravar(m, nome, faces=1600):
    m.merge_vertices()
    if len(m.faces) > faces:
        v, f = fast_simplification.simplify(m.vertices.astype("float32"), m.faces, 1 - faces / len(m.faces))
        m = trimesh.Trimesh(v, f)
    m.apply_translation(-m.bounding_box.centroid)
    m.apply_scale(1.0 / np.abs(m.vertices).max())
    m.vertex_normals
    linhas = [f"v {a:.4f} {c:.4f} {-b:.4f}" for a, b, c in m.vertices]
    linhas += [f"vn {a:.3f} {c:.3f} {-b:.3f}" for a, b, c in m.vertex_normals]
    linhas += ["f " + " ".join(f"{i+1}//{i+1}" for i in f) for f in m.faces]
    (raiz / "rochas" / f"{nome}.obj").write_text("\n".join(linhas) + "\n")
    print(nome, len(m.faces))

P = nasa / "3D Printing"
for nome, d in dict(vesta="Asteroid 4 Vesta (A)", eros="Asteroid 433 Eros", itokawa="Asteroid 25143 Itokawa", bennu="Asteroid 101955 Bennu").items():
    gravar(trimesh.load(P / d / f"{d}.stl"), nome)
for k in (1, 2, 3):
    m = trimesh.creation.icosphere(subdivisions=3)
    v = m.vertices.copy(); r = np.ones(len(v)); g = np.random.default_rng(k)
    for _ in range(26):
        c = g.normal(size=3); c /= np.linalg.norm(c); w = g.uniform(.25, .8)
        r += g.uniform(-.2, .12) * np.exp(-((v - c) ** 2).sum(1) / w**2)
    m.vertices = v * r[:, None] * np.array([1.0, .78, .85])
    gravar(m, f"rocha{k}")
