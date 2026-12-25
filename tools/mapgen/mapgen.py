#!/usr/bin/env python3
"""Gerador do mapa do Ultracéu.

Transforma corpos reais (órbitas, massas, raios) num grafo de espaços e rotas.
Os custos em "queimas" de 2,5 km/s saem de cônicas remendadas (Hohmann +
efeito Oberth); a disposição no plano é nossa. Nada vem de mapa de terceiros.

Uso:  python3 tools/mapgen/mapgen.py            (grava content/packs/original/map.json)
      python3 tools/mapgen/mapgen.py --tabela   (só imprime a tabela de conferência)

Os elementos orbitais abaixo foram digitados de referência e devem ser
conferidos com o JPL SBDB (tools/mapgen/README.md) antes de um lançamento.
"""
from __future__ import annotations

import heapq
import json
import math
import sys
from pathlib import Path

V_TERRA = 29.7847        # km/s, velocidade orbital circular a 1 UA
QUEIMA = 2.5             # km/s por espaço de queima
MEIA = QUEIMA / 2        # meia queima de pouso
MARGEM_ENCONTRO = 0.5    # km/s de correções de curso no encontro com corpo pequeno
G = 6.674e-20            # km^3 kg^-1 s^-2

PLANETAS = {
    "mercurio": dict(nome="Mercúrio", a=0.3871, gm=22032.0, raio=2439.7, alt=200.0),
    "venus": dict(nome="Vênus", a=0.7233, gm=324859.0, raio=6051.8, alt=300.0),
    "terra": dict(nome="Terra", a=1.0, gm=398600.4, raio=6371.0, alt=300.0),
    "marte": dict(nome="Marte", a=1.5237, gm=42828.4, raio=3389.5, alt=250.0),
}
LUA = dict(gm=4902.8, raio=1737.4, alt=100.0, dist=384400.0, l1=326400.0)
FOBOS = dict(gm=7.11e-4, raio=11.1, dist=9376.0)
DEIMOS = dict(gm=9.8e-5, raio=6.2, dist=23463.0)

# Densidade típica (g/cm³) por classe, usada quando a massa não é conhecida.
DENSIDADE = {"carbono": 1.6, "silicato": 2.7, "metal": 4.0, "basalto": 3.4}

# id, nome, a (UA), e, i (graus), diâmetro (km), classe, água (0-4), grupo, GM (km³/s²) ou None
PEQUENOS = [
    ("apofis", "Apófis", 0.9224, 0.1914, 3.34, 0.34, "silicato", 0, "nea", None),
    ("bennu", "Bennu", 1.1260, 0.2037, 6.03, 0.49, "carbono", 2, "nea", None),
    ("ryugu", "Ryugu", 1.1900, 0.1903, 5.88, 0.90, "carbono", 2, "nea", None),
    ("itokawa", "Itokawa", 1.3240, 0.2801, 1.62, 0.33, "silicato", 0, "nea", None),
    ("nereu", "Nereu", 1.4890, 0.3600, 1.43, 0.33, "metal", 1, "nea", None),
    ("eros", "Eros", 1.4580, 0.2227, 10.83, 16.84, "silicato", 0, "nea", 4.463e-4),
    ("vesta", "Vesta", 2.3620, 0.0887, 7.14, 525.4, "basalto", 1, "int", 17.29),
    ("lutecia", "Lutécia", 2.4350, 0.1640, 3.06, 98.0, "metal", 1, "int", 0.1134),
    ("hebe", "Hebe", 2.4260, 0.2030, 14.74, 185.0, "silicato", 0, "int", None),
    ("ceres", "Ceres", 2.7670, 0.0785, 10.59, 939.4, "carbono", 4, "med", 62.63),
    ("palas", "Palas", 2.7700, 0.2305, 34.90, 513.0, "carbono", 2, "med", 13.6),
    ("juno", "Juno", 2.6690, 0.2562, 12.99, 247.0, "silicato", 0, "med", None),
    ("psique", "Psique", 2.9230, 0.1340, 3.10, 222.0, "metal", 0, "med", 1.53),
    ("higia", "Hígia", 3.1390, 0.1120, 3.83, 434.0, "carbono", 3, "ext", 5.6),
    ("temis", "Têmis", 3.1360, 0.1270, 0.75, 198.0, "carbono", 3, "ext", None),
]

GRUPOS = {
    "int": dict(x=8.5, a=2.36, nome="Cinturão interno"),
    "med": dict(x=12.5, a=2.77, nome="Cinturão médio"),
    "ext": dict(x=16.2, a=3.14, nome="Cinturão externo"),
}
LEQUE = {
    2: [(-0.9, 5.0), (0.9, 5.0)],
    3: [(-1.3, 4.9), (0.0, 5.7), (1.3, 4.9)],
    4: [(-1.9, 4.7), (-0.65, 5.8), (0.65, 5.8), (1.9, 4.7)],
}


# ---------------------------------------------------------------- física
def v_sol(r: float) -> float:
    return V_TERRA / math.sqrt(r)


def v_elipse(r: float, a: float) -> float:
    return V_TERRA * math.sqrt(2.0 / r - 1.0 / a)


def hohmann(r1: float, r2: float) -> tuple[float, float]:
    """Excessos de velocidade (km/s) na partida e na chegada entre órbitas circulares."""
    at = (r1 + r2) / 2
    return abs(v_elipse(r1, at) - v_sol(r1)), abs(v_sol(r2) - v_elipse(r2, at))


def oberth(vinf: float, gm: float, r: float) -> float:
    """Queima a partir de órbita circular de raio r para sair com excesso vinf."""
    return math.sqrt(vinf**2 + 2 * gm / r) - math.sqrt(gm / r)


def orbita_baixa(p: dict) -> tuple[float, float]:
    r = p["raio"] + p["alt"]
    return r, math.sqrt(p["gm"] / r)


def planeta_a_planeta(o: str, d: str) -> tuple[float, float]:
    vo, vd = hohmann(PLANETAS[o]["a"], PLANETAS[d]["a"])
    ro, _ = orbita_baixa(PLANETAS[o])
    rd, _ = orbita_baixa(PLANETAS[d])
    return oberth(vo, PLANETAS[o]["gm"], ro), oberth(vd, PLANETAS[d]["gm"], rd)


def encontro(a: float, e: float, inc: float, r0: float) -> tuple[float, float]:
    """De órbita circular de raio r0 até o ápside mais distante do corpo.

    Devolve (excesso na partida, queima de encontro). A mudança de plano é
    dividida meio a meio entre as duas pontas, como nas estimativas clássicas
    de acessibilidade de asteroides.
    """
    afelio, perielio = a * (1 + e), a * (1 - e)
    alvo = afelio if afelio > r0 else perielio
    at = (r0 + alvo) / 2
    v0, vd = v_sol(r0), v_elipse(r0, at)
    c = math.cos(math.radians(inc) / 2)
    vinf = math.sqrt(max(0.0, v0 * v0 + vd * vd - 2 * v0 * vd * c))
    vt, va = v_elipse(alvo, at), v_elipse(alvo, a)
    return vinf, math.sqrt(max(0.0, vt * vt + va * va - 2 * vt * va * c))


def gm_de(diam_km: float, classe: str) -> float:
    raio = diam_km / 2
    return G * DENSIDADE[classe] * 1e12 * 4 / 3 * math.pi * raio**3


def nivel_gravidade(gm: float, raio_km: float) -> int:
    """Nível 1 = 0,75 mili-g na superfície; cada nível dobra."""
    mg = gm / raio_km**2 * 1000 / 9.80665 * 1000
    return max(1, round(1 + math.log2(mg / 0.75))) if mg > 0.75 else 1


def solar(a: float) -> int:
    """Modificador de energia solar: fluxo cai com o quadrado da distância."""
    return int(round(-2 * math.log2(a)))


# ---------------------------------------------------------------- grafo
NOS: dict[str, dict] = {}
ARESTAS: list[dict] = []
FISICA: dict[str, float] = {}  # destino -> delta-v físico desde a órbita baixa da Terra
FISICA_MARTE: dict[str, float] = {}


def no(id_: str, tipo: str, nome: str, pos, **extra) -> str:
    assert id_ not in NOS, id_
    NOS[id_] = dict(id=id_, kind=tipo, name=nome, pos=[round(pos[0], 2), round(pos[1], 2)], **extra)
    return id_


def aresta(a: str, b: str, linha: str, **extra) -> None:
    assert a in NOS and b in NOS, (a, b)
    ARESTAS.append(dict(a=a, b=b, line=linha, **extra))


def trecho(a: str, b: str, linha: str, itens: list[dict], zona: int, inicio: float = 0.0) -> list[str]:
    """Liga a→b pondo os itens (nós intermediários) igualmente espaçados a partir da fração inicio."""
    pa, pb = NOS[a]["pos"], NOS[b]["pos"]
    ids, anterior = [], a
    for k, item in enumerate(itens, start=1):
        t = inicio + (1 - inicio) * k / (len(itens) + 1)
        pos = (pa[0] + (pb[0] - pa[0]) * t, pa[1] + (pb[1] - pa[1]) * t)
        item = dict(item)
        nid = no(item.pop("id"), item.pop("kind"), item.pop("name"), pos, solar=zona, **item)
        aresta(anterior, nid, linha)
        ids.append(nid)
        anterior = nid
    aresta(anterior, b, linha)
    return ids


def queimas(prefixo: str, nome: str, n: int) -> list[dict]:
    return [dict(id=f"{prefixo}_q{k}" if n > 1 else prefixo, kind="queima", name=nome, burn=1) for k in range(1, n + 1)]


def pousos(prefixo: str, meias: int) -> list[dict]:
    """meias = número de meias queimas de pouso; a meia isolada fica junto da órbita."""
    itens = []
    if meias % 2:
        itens.append(dict(id=f"{prefixo}_p0", kind="pouso", name="Meia queima de pouso", burn=1, lander="meio"))
    for k in range(1, meias // 2 + 1):
        itens.append(dict(id=f"{prefixo}_p{k}", kind="pouso", name="Queima de pouso", burn=1, lander="inteiro"))
    return itens


def ao_lado(a: str, b: str, dist: float) -> tuple[float, float]:
    """Ponto no meio de a→b, deslocado na perpendicular."""
    pa, pb = NOS[a]["pos"], NOS[b]["pos"]
    dx, dy = pb[0] - pa[0], pb[1] - pa[1]
    comp = math.hypot(dx, dy) or 1.0
    return ((pa[0] + pb[0]) / 2 - dy / comp * dist, (pa[1] + pb[1]) / 2 + dx / comp * dist)


def sitio(id_: str, nome: str, pos, corpo: str, tamanho: int, classe: str, agua: int, zona: int, **extra) -> str:
    return no(id_, "sitio", nome, pos, solar=zona,
              site=dict(body=corpo, size=tamanho, **{"class": classe}, water=agua, **extra))


def construir() -> None:
    gm_t = PLANETAS["terra"]["gm"]
    r_leo, v_leo = orbita_baixa(PLANETAS["terra"])

    # ---------------- Terra
    no("terra_leo", "orbita", "Órbita baixa da Terra", (0, 4.0), solar=0, home=True)
    no("terra_van_allen", "cinturao", "Cinturões de Van Allen", (0, 3.2), solar=0, radiation=True, label="l")
    no("terra_partida", "queima", "Partida da Terra", (0, 2.4), solar=0, burn=1)
    no("terra_vizinhanca", "polo", "Vizinhança da Terra", (0, 1.4), solar=0, label="tl")
    no("terra_injecao", "queima", "Injeção rápida", (0, 0.3), solar=0, burn=1)
    no("terra_reentrada", "aerofreio", "Aerofrenagem na Terra", (0.33, 2.6), solar=0, hazard="aerofreio")
    for a, b in [("terra_leo", "terra_van_allen"), ("terra_van_allen", "terra_partida"),
                 ("terra_partida", "terra_vizinhanca"), ("terra_vizinhanca", "terra_injecao")]:
        aresta(a, b, "poco_terra")
    aresta("terra_vizinhanca", "terra_reentrada", "reentrada_terra", oneway=True, aerobrake=True)
    aresta("terra_reentrada", "terra_leo", "reentrada_terra", oneway=True, aerobrake=True)
    FISICA["terra_vizinhanca"] = v_leo * (math.sqrt(2) - 1)

    # ---------------- Lua
    def apogeu(r_alvo: float) -> tuple[float, float]:
        at = (r_leo + r_alvo) / 2
        vp = math.sqrt(gm_t * (2 / r_leo - 1 / at))
        return vp - v_leo, vp * r_leo / r_alvo

    tli_l1, va_l1 = apogeu(LUA["l1"])
    c_l1 = tli_l1 + abs(math.sqrt(gm_t / LUA["dist"]) * LUA["l1"] / LUA["dist"] - va_l1)
    tli, va = apogeu(LUA["dist"])
    r_llo = LUA["raio"] + LUA["alt"]
    v_llo = math.sqrt(LUA["gm"] / r_llo)
    c_llo = tli + oberth(abs(math.sqrt(gm_t / LUA["dist"]) - va), LUA["gm"], r_llo)
    c_lua = c_llo + 1.1 * v_llo
    q_l1 = max(0, round(c_l1 / QUEIMA) - 1)
    q_llo = max(0, round(c_llo / QUEIMA) - 1 - q_l1)
    no("lua_l1", "lagrange", "Terra–Lua L1", (-1.25, 2.95), solar=0, burn=q_l1, label="tl")
    no("lua_orbita", "orbita", "Órbita baixa da Lua", (-2.4, 3.75), solar=0, label="tl")
    aresta("terra_partida", "lua_l1", "linha_lua")
    trecho("lua_l1", "lua_orbita", "linha_lua", queimas("lua_insercao", "Inserção lunar", q_llo), 0)
    tam_lua = nivel_gravidade(LUA["gm"], LUA["raio"])
    meias = max(0, round(c_lua / MEIA) - 2 * (1 + q_l1 + q_llo))
    for sid, nome, x, classe, agua in [("lua_shackleton", "Cratera Shackleton", -3.2, "silicato", 2),
                                       ("lua_tranquilidade", "Mar da Tranquilidade", -1.7, "basalto", 0)]:
        sitio(sid, nome, (x, 5.5), "Lua", tam_lua, classe, agua, 0)
        trecho("lua_orbita", sid, f"descida_{sid}", pousos(sid, meias), 0)
        FISICA[sid] = c_lua
    FISICA["lua_l1"], FISICA["lua_orbita"] = c_l1, c_llo

    # ---------------- Marte
    z_m = solar(PLANETAS["marte"]["a"])
    dv_tm, dv_mc = planeta_a_planeta("terra", "marte")
    r_lmo, v_lmo = orbita_baixa(PLANETAS["marte"])
    c_lmo = dv_tm + dv_mc
    assert round(c_lmo / QUEIMA) - 1 == 1, "o mapa supõe uma queima de captura em Marte"
    no("marte_vizinhanca", "polo", "Vizinhança de Marte", (5, 1.4), solar=z_m, label="tr")
    no("marte_captura", "queima", "Captura em Marte", (5, 2.3), solar=z_m, burn=1)
    no("marte_orbita_alta", "orbita", "Órbita alta de Marte", (5, 3.2), solar=z_m, label="l")
    no("marte_orbita", "orbita", "Órbita baixa de Marte", (5, 4.0), solar=z_m, label="l")
    no("marte_aerocaptura", "aerofreio", "Aerocaptura em Marte", (4.1, 2.45), solar=z_m, hazard="aerofreio")
    aresta("terra_vizinhanca", "marte_vizinhanca", "linha_terra_marte")
    aresta("marte_vizinhanca", "marte_captura", "poco_marte")
    aresta("marte_captura", "marte_orbita_alta", "poco_marte")
    aresta("marte_orbita_alta", "marte_orbita", "poco_marte")
    aresta("marte_vizinhanca", "marte_aerocaptura", "aerocaptura_marte", oneway=True, aerobrake=True)
    aresta("marte_aerocaptura", "marte_orbita_alta", "aerocaptura_marte", oneway=True, aerobrake=True)
    for sid, nome, corpo, y in [("fobos", "Fobos", FOBOS, 3.75), ("deimos", "Deimos", DEIMOS, 3.0)]:
        sitio(sid, nome, (6.15, y), nome, nivel_gravidade(corpo["gm"], corpo["raio"]), "carbono", 1, z_m)
        aresta("marte_orbita_alta", sid, f"linha_{sid}")
        vinf_m = hohmann(1.0, PLANETAS["marte"]["a"])[1]
        FISICA[sid] = dv_tm + oberth(vinf_m, PLANETAS["marte"]["gm"], corpo["dist"])
    tam_marte = nivel_gravidade(PLANETAS["marte"]["gm"], PLANETAS["marte"]["raio"])
    c_marte = c_lmo + 1.1 * v_lmo
    meias = max(0, round(c_marte / MEIA) - 4)
    for sid, nome, x, agua in [("marte_arcadia", "Arcadia Planitia", 3.9, 3),
                               ("marte_valles", "Valles Marineris", 5.0, 1),
                               ("marte_boreal", "Planum Boreum", 6.1, 4)]:
        sitio(sid, nome, (x, 6.4), "Marte", tam_marte, "basalto", agua, z_m, atmosphere=True)
        trecho("marte_orbita", sid, f"descida_{sid}", pousos(sid, meias), z_m)
        no(f"{sid}_entrada", "aerofreio", "Entrada atmosférica", ao_lado("marte_orbita", sid, -0.42), solar=z_m, hazard="aerofreio")
        aresta("marte_orbita", f"{sid}_entrada", f"entrada_{sid}", oneway=True, aerobrake=True)
        aresta(f"{sid}_entrada", sid, f"entrada_{sid}", oneway=True, aerobrake=True)
        FISICA[sid] = c_marte
    FISICA["marte_orbita"] = c_lmo

    # ---------------- Vênus
    z_v = solar(PLANETAS["venus"]["a"])
    dv_tv, dv_vc = planeta_a_planeta("terra", "venus")
    r_lvo, v_lvo = orbita_baixa(PLANETAS["venus"])
    c_lvo = dv_tv + dv_vc
    q_v = max(1, round(c_lvo / QUEIMA) - 1)
    no("venus_vizinhanca", "polo", "Vizinhança de Vênus", (-4.2, 1.4), solar=z_v, label="tl")
    no("venus_orbita", "orbita", "Órbita baixa de Vênus", (-4.2, 4.0), solar=z_v, label="l")
    aresta("terra_vizinhanca", "venus_vizinhanca", "linha_terra_venus")
    trecho("venus_vizinhanca", "venus_orbita", "poco_venus", queimas("venus_captura", "Captura em Vênus", q_v), z_v)
    no("venus_aerocaptura", "aerofreio", "Aerocaptura em Vênus", (-3.3, 2.7), solar=z_v, hazard="aerofreio")
    aresta("venus_vizinhanca", "venus_aerocaptura", "aerocaptura_venus", oneway=True, aerobrake=True)
    aresta("venus_aerocaptura", "venus_orbita", "aerocaptura_venus", oneway=True, aerobrake=True)
    tam_venus = nivel_gravidade(PLANETAS["venus"]["gm"], PLANETAS["venus"]["raio"])
    c_venus = c_lvo + 1.15 * v_lvo
    sitio("venus_aerostato", "Aeróstato de Vênus", (-4.2, 6.4), "Vênus", tam_venus, "carbono", 1, z_v, atmosphere=True)
    trecho("venus_orbita", "venus_aerostato", "descida_venus", pousos("venus_aerostato", max(0, round(c_venus / MEIA) - 2 * (1 + q_v))), z_v)
    no("venus_entrada", "aerofreio", "Entrada atmosférica", ao_lado("venus_orbita", "venus_aerostato", 0.6), solar=z_v, hazard="aerofreio")
    aresta("venus_orbita", "venus_entrada", "entrada_venus", oneway=True, aerobrake=True)
    aresta("venus_entrada", "venus_aerostato", "entrada_venus", oneway=True, aerobrake=True)
    FISICA["venus_orbita"], FISICA["venus_aerostato"] = c_lvo, c_venus

    # ---------------- Mercúrio (linha rápida com sobrevoo de Vênus)
    z_me = solar(PLANETAS["mercurio"]["a"])
    dv_tme, dv_mec = planeta_a_planeta("terra", "mercurio")
    r_lme, v_lme = orbita_baixa(PLANETAS["mercurio"])
    c_lme = dv_tme + dv_mec
    q_me = max(1, round(c_lme / QUEIMA) - 2)
    no("venus_sobrevoo", "sobrevoo", "Sobrevoo de Vênus", (-4.2, 0.3), solar=z_v, flyby=2, label="tl")
    no("mercurio_orbita", "orbita", "Órbita baixa de Mercúrio", (-8.4, 3.6), solar=z_me, label="l")
    aresta("terra_injecao", "venus_sobrevoo", "linha_mercurio")
    trecho("venus_sobrevoo", "mercurio_orbita", "linha_mercurio", queimas("mercurio_captura", "Captura em Mercúrio", q_me), z_me)
    tam_me = nivel_gravidade(PLANETAS["mercurio"]["gm"], PLANETAS["mercurio"]["raio"])
    c_me = c_lme + 1.1 * v_lme
    meias = max(0, round(c_me / MEIA) - 2 * (2 + q_me))
    for sid, nome, x, classe, agua in [("mercurio_caloris", "Bacia Caloris", -9.1, "metal", 0),
                                       ("mercurio_prokofiev", "Cratera Prokofiev", -7.7, "silicato", 2)]:
        sitio(sid, nome, (x, 6.0), "Mercúrio", tam_me, classe, agua, z_me)
        trecho("mercurio_orbita", sid, f"descida_{sid}", pousos(sid, meias), z_me)
        FISICA[sid] = c_me
    FISICA["mercurio_orbita"] = c_lme

    # ---------------- Asteroides próximos (saem da vizinhança da Terra)
    leque_nea = {"apofis": (61, 2.5), "bennu": (50, 3.6), "ryugu": (39, 2.5),
                 "itokawa": (28, 3.6), "nereu": (17, 2.5), "eros": (6, 3.6)}
    base = NOS["terra_vizinhanca"]["pos"]
    for pid, nome, a, e, inc, diam, classe, agua, grupo, gm in PEQUENOS:
        if grupo != "nea":
            continue
        gm = gm or gm_de(diam, classe)
        vinf, dv2 = encontro(a, e, inc, 1.0)
        c = oberth(vinf, gm_t, r_leo) + dv2 + MARGEM_ENCONTRO
        ang, raio = leque_nea[pid]
        pos = (base[0] + raio * math.cos(math.radians(ang)), base[1] + raio * math.sin(math.radians(ang)))
        sitio(pid, nome, pos, nome, nivel_gravidade(gm, diam / 2), classe, agua, solar(a), diameter_km=diam)
        trecho("terra_vizinhanca", pid, f"ramal_{pid}", queimas(f"{pid}_encontro", f"Encontro com {nome}", max(1, round(c / QUEIMA) - 1)), 0, inicio=0.66)
        FISICA[pid] = c

    # ---------------- Cinturão principal
    anterior_t, anterior_m = "terra_injecao", "marte_captura"
    for gid, g in GRUPOS.items():
        z = solar(g["a"])
        no(f"cruz_{gid}", "hohmann", f"Cruzamento: {g['nome'].lower()}", (g["x"], 0.3), solar=z, turn="pivo")
        no(f"chegada_{gid}", "queima", f"Chegada ao {g['nome'].lower()}", (g["x"], 1.35), solar=z, burn=1)
        no(f"cinturao_{gid}", "polo", g["nome"], (g["x"], 2.4), solar=z, label="tr")
        aresta(anterior_t, f"cruz_{gid}", "linha_cinturao")
        aresta(f"cruz_{gid}", f"chegada_{gid}", f"ramal_{gid}")
        aresta(f"chegada_{gid}", f"cinturao_{gid}", f"ramal_{gid}")
        aresta(anterior_m, f"cinturao_{gid}", "linha_marte_cinturao")
        anterior_t, anterior_m = f"cruz_{gid}", f"cinturao_{gid}"
        membros = [p for p in PEQUENOS if p[8] == gid]
        for (pid, nome, a, e, inc, diam, classe, agua, _g, gm), (dx, y) in zip(membros, LEQUE[len(membros)]):
            gm = gm or gm_de(diam, classe)
            vinf, dv2 = encontro(a, e, inc, 1.0)
            c = oberth(vinf, gm_t, r_leo) + dv2 + MARGEM_ENCONTRO
            vinf_m, dv2_m = encontro(a, e, inc, PLANETAS["marte"]["a"])
            tam = nivel_gravidade(gm, diam / 2)
            ramal = max(0, round(c / QUEIMA) - 3)
            c_sup = c + 1.1 * math.sqrt(gm / (diam / 2))
            meias = max(0, round(c_sup / MEIA) - 2 * (3 + ramal)) if tam >= 6 else 0
            sitio(pid, nome, (g["x"] + dx, y), nome, tam, classe, agua, solar(a), diameter_km=diam)
            trecho(f"cinturao_{gid}", pid, f"ramal_{pid}",
                   queimas(f"{pid}_encontro", f"Encontro com {nome}", ramal) + pousos(pid, meias), solar(a))
            # A rota mais barata desde a Terra passa por Marte: a queima no periastro
            # marciano (efeito Oberth) troca o excesso de chegada pelo de partida.
            partida_m = oberth(vinf_m, PLANETAS["marte"]["gm"], r_lmo)
            pouso = c_sup - c if meias else 0.0
            FISICA[pid] = min(c, dv_tm + max(0.0, partida_m - dv_mc) + dv2_m + MARGEM_ENCONTRO) + pouso
            FISICA_MARTE[pid] = partida_m + dv2_m + MARGEM_ENCONTRO + pouso
    no("rumo_jupiter", "limite", "Rumo a Júpiter (em breve)", (18.3, 0.3), solar=solar(5.2))
    aresta(anterior_t, "rumo_jupiter", "linha_cinturao")


# ---------------------------------------------------------------- disposição heliocêntrica
# O Sol fica na origem e cada mundo no raio da sua órbita (comprimido: 24 x a^0,7).
# Ângulo 0 aponta para a câmera (+z) e cresce para +x. Só a aparência muda aqui:
# custos e ligações vêm das contas acima.
def raio_orbita(a: float) -> float:
    return 24.0 * a**0.7


def polar(r: float, graus: float, y: float = 0.0) -> tuple[float, float, float]:
    t = math.radians(graus)
    return r * math.sin(t), y, r * math.cos(t)


CORPOS: list[dict] = []
_CENTRO: dict[str, tuple] = {}
_RAIO: dict[str, float] = {}


def corpo(id_: str, nome: str, pos, r: float, **extra) -> None:
    _CENTRO[id_], _RAIO[id_] = pos, r
    CORPOS.append(dict(id=id_, name=nome, pos=[round(c, 2) for c in pos], r=r, **extra))


def perto(c: str, az: float, d: float, elev: float = 0.0) -> tuple[float, float, float]:
    """Ponto a distância d do centro do corpo, em azimute e elevação locais."""
    e = math.radians(elev)
    x, _, z = polar(d * math.cos(e), az)
    o = _CENTRO[c]
    return o[0] + x, o[1] + d * math.sin(e), o[2] + z


def por(id_: str, p, c: str = "") -> None:
    NOS[id_]["pos"] = [round(v, 2) for v in p]
    if c:
        NOS[id_]["body"] = c


def cadeia(linha: str) -> list[str]:
    es = [e for e in ARESTAS if e["line"] == linha]
    return [es[0]["a"]] + [e["b"] for e in es]


def curva_polar(linha: str) -> None:
    """Repõe os nós do meio de uma linha ao longo de uma espiral em torno do Sol."""
    ids = cadeia(linha)
    a, b = NOS[ids[0]]["pos"], NOS[ids[-1]]["pos"]
    ra, rb = math.hypot(a[0], a[2]), math.hypot(b[0], b[2])
    ta, tb = math.degrees(math.atan2(a[0], a[2])), math.degrees(math.atan2(b[0], b[2]))
    for k, i in enumerate(ids[1:-1], start=1):
        t = k / (len(ids) - 1)
        por(i, polar(ra + (rb - ra) * t, ta + (tb - ta) * t, a[1] + (b[1] - a[1]) * t))


def reta(linha: str, inicio: float = 0.0) -> None:
    ids = cadeia(linha)
    a, b = NOS[ids[0]]["pos"], NOS[ids[-1]]["pos"]
    for k, i in enumerate(ids[1:-1], start=1):
        t = inicio + (1 - inicio) * k / (len(ids) - 1)
        por(i, [a[j] + (b[j] - a[j]) * t for j in range(3)])


def descida(linha: str, c: str, desvio: float = 0.0) -> None:
    """Da órbita ao sítio por um arco em volta do globo."""
    ids = cadeia(linha)
    o = _CENTRO[c]
    va, vb = ([NOS[i]["pos"][j] - o[j] for j in range(3)] for i in (ids[0], ids[-1]))
    da, db = math.hypot(*va), math.hypot(*vb)
    for k, i in enumerate(ids[1:-1], start=1):
        t = k / (len(ids) - 1)
        v = [va[j] / da * (1 - t) + vb[j] / db * t for j in range(3)]
        n = math.hypot(*v)
        d = da + (db - da) * t + desvio
        p = [o[j] + v[j] / n * d for j in range(3)]
        p[0] += desvio * 1.6
        por(i, p, c)


def dispor() -> None:
    corpo("sol", "Sol", (0, 0, 0), 4.6)
    corpo("mercurio", "Mercúrio", polar(raio_orbita(0.3871), -100), 1.3, tex="mercurio")
    corpo("venus", "Vênus", polar(raio_orbita(0.7233), -46), 2.0, tex="venus")
    corpo("terra", "Terra", polar(raio_orbita(1.0), 0), 2.2, tex="terra")
    corpo("lua", "Lua", perto("terra", 62, 7.6), 1.25, tex="lua")
    corpo("marte", "Marte", polar(raio_orbita(1.5237), 38), 2.1, tex="marte")
    corpo("jupiter", "Júpiter", polar(raio_orbita(5.2) + 4, 131), 5.2, tex="jupiter")

    for i, az, d in [("terra_leo", 0, 3.1), ("terra_van_allen", -10, 4.0), ("terra_partida", 2, 5.0),
                     ("terra_vizinhanca", -4, 6.4), ("terra_injecao", 6, 8.2), ("terra_reentrada", -24, 4.8)]:
        por(i, perto("terra", az, d), "terra")
    por("lua_orbita", perto("lua", -45, 2.1), "lua")
    por("lua_l1", [(NOS["terra_partida"]["pos"][j] + NOS["lua_orbita"]["pos"][j]) / 2 for j in range(3)])
    reta("linha_lua")
    por("lua_shackleton", perto("lua", -30, 1.25, 62), "lua")
    por("lua_tranquilidade", perto("lua", 35, 1.25, 18), "lua")
    for s in ("lua_shackleton", "lua_tranquilidade"):
        descida(f"descida_{s}", "lua")

    for i, az, d in [("marte_vizinhanca", -48, 6.6), ("marte_captura", -26, 5.3), ("marte_orbita_alta", -20, 4.1),
                     ("marte_orbita", 0, 3.1), ("marte_aerocaptura", -50, 4.7)]:
        por(i, perto("marte", az, d), "marte")
    corpo("fobos", "", perto("marte", 80, 3.9), 0.34, tex="fobos")
    corpo("deimos", "", perto("marte", 58, 5.2), 0.28, tex="deimos")
    for s in ("fobos", "deimos"):
        por(s, perto(s, 0, 0.75, 80), s)
    for s, az, el in [("marte_arcadia", -52, 38), ("marte_valles", 6, 24), ("marte_boreal", 60, 58)]:
        por(s, perto("marte", az, 2.1, el), "marte")
        descida(f"descida_{s}", "marte")
        descida(f"entrada_{s}", "marte", 0.45)

    por("venus_vizinhanca", perto("venus", 58, 6.0), "venus")
    por("venus_orbita", perto("venus", 0, 3.0), "venus")
    reta("poco_venus")
    por("venus_aerocaptura", perto("venus", 12, 5.0), "venus")
    por("venus_aerostato", perto("venus", -40, 2.3, 42), "venus")
    descida("descida_venus", "venus")
    descida("entrada_venus", "venus", 0.5)
    por("venus_sobrevoo", perto("venus", -38, 5.2), "venus")

    por("mercurio_orbita", perto("mercurio", 0, 2.2), "mercurio")
    por("mercurio_caloris", perto("mercurio", -55, 1.3, 40), "mercurio")
    por("mercurio_prokofiev", perto("mercurio", 45, 1.3, 55), "mercurio")
    for s in ("mercurio_caloris", "mercurio_prokofiev"):
        descida(f"descida_{s}", "mercurio")
    ids = cadeia("linha_mercurio")
    a, b = NOS["venus_sobrevoo"]["pos"], NOS["mercurio_orbita"]["pos"]
    meio = [i for i in ids if i.startswith("mercurio_captura")]
    for k, i in enumerate(meio, start=1):
        t = k / (len(meio) + 1)
        por(i, [a[j] + (b[j] - a[j]) * t for j in range(3)])

    # Asteroides próximos: raio pela órbita, altura pela inclinação.
    nea = {"apofis": (-17, 0), "bennu": (-27, 0), "ryugu": (-17, 2.2), "itokawa": (-27, 3.4),
           "nereu": (-18, 3.4), "eros": (-25, 5.6)}
    cint = {"vesta": (65, 4.0), "lutecia": (72, 6.0), "hebe": (79, 4.0), "ceres": (86, 5.0), "palas": (92, 7.5),
            "juno": (98, 7.5), "psique": (103, 4.5), "higia": (110, 6.0), "temis": (118, 6.0)}
    for gid, tc, tk in (("int", 74, 62), ("med", 94, 85), ("ext", 114, 106)):
        r = raio_orbita(GRUPOS[gid]["a"])
        por(f"cinturao_{gid}", polar(r, tc))
        por(f"cruz_{gid}", polar(r - 3.6, tk))
        reta(f"ramal_{gid}")
    por("rumo_jupiter", polar(raio_orbita(5.2) - 6, 127))
    formas = {"vesta": "vesta", "eros": "eros", "itokawa": "itokawa", "bennu": "bennu", "ryugu": "bennu"}
    for n, (pid, nome, a, _e, inc, _d, classe, _w, grupo, _gm) in enumerate(PEQUENOS):
        t, dr = nea.get(pid) or cint[pid]
        y = min(5.0, raio_orbita(a) * math.sin(math.radians(inc)) * 0.18)
        c = polar(raio_orbita(a) + dr, t, y)
        r = {"ceres": 0.95, "vesta": 0.8, "palas": 0.8, "higia": 0.75}.get(pid, 0.6)
        extra = dict(tex="ceres") if pid == "ceres" else dict(shape=formas.get(pid, f"rocha{n % 3 + 1}"))
        corpo(pid, "", c, r, **{"class": classe}, **extra)
        por(pid, (c[0], c[1] + r + 0.55, c[2]), pid)
        reta(f"ramal_{pid}", 0.3 if grupo == "nea" else 0.0)
    for e in ARESTAS:
        if e["line"] in ("linha_terra_marte", "linha_terra_venus", "linha_cinturao", "linha_marte_cinturao"):
            e["arc"] = 0.45 if e["a"] == "terra_injecao" else 1.0
    ARESTAS[[k for k, e in enumerate(ARESTAS) if e["line"] == "linha_mercurio"][0]]["arc"] = 1.0


# ---------------------------------------------------------------- conferência
def custo_no_mapa(origem: str) -> dict[str, float]:
    """Menor número de queimas (meia de pouso = 0,5) sem contar pivôs."""
    viz: dict[str, list[str]] = {n: [] for n in NOS}
    for ar in ARESTAS:
        viz[ar["a"]].append(ar["b"])
        if not ar.get("oneway"):
            viz[ar["b"]].append(ar["a"])
    dist = {origem: 0.0}
    fila = [(0.0, origem)]
    while fila:
        d, u = heapq.heappop(fila)
        if d > dist.get(u, 1e9):
            continue
        for v in viz[u]:
            n = NOS[v]
            if n.get("hazard"):
                continue  # a conferência usa só rotas com motor
            passo = 0.5 if n.get("lander") == "meio" else float(n.get("burn", 0))
            if d + passo < dist.get(v, 1e9):
                dist[v] = d + passo
                heapq.heappush(fila, (d + passo, v))
    return dist


def conferir() -> list[dict]:
    linhas = []
    for origem, fisica in (("terra_leo", FISICA), ("marte_orbita", FISICA_MARTE)):
        mapa = custo_no_mapa(origem)
        for destino, dv in sorted(fisica.items(), key=lambda kv: kv[1]):
            linhas.append(dict(origem=origem, destino=destino, dv_kms=round(dv, 2),
                               queimas_fisicas=round(dv / QUEIMA, 2), queimas_mapa=mapa.get(destino)))
    return linhas


def main() -> None:
    construir()
    dispor()
    tabela = conferir()
    print(f"{'origem':14} {'destino':20} {'km/s':>6} {'físico':>7} {'mapa':>5} {'erro':>6}")
    pior = 0.0
    for l in tabela:
        erro = l["queimas_mapa"] - l["queimas_fisicas"]
        pior = max(pior, abs(erro))
        print(f"{l['origem']:14} {l['destino']:20} {l['dv_kms']:6.2f} {l['queimas_fisicas']:7.2f} {l['queimas_mapa']:5.1f} {erro:+6.2f}")
    print(f"nós: {len(NOS)}  arestas: {len(ARESTAS)}  sítios: {sum(1 for n in NOS.values() if n['kind'] == 'sitio')}  pior erro: {pior:.2f} queima")
    if "--tabela" in sys.argv:
        return
    saida = Path(__file__).resolve().parents[2] / "content/packs/original/map.json"
    dados = dict(
        meta=dict(nome="Sistema interno e cinturão principal", versao=1, queima_kms=QUEIMA,
                  gerado_por="tools/mapgen/mapgen.py", home="terra_leo",
                  bodies=CORPOS,
                  orbits=[round(raio_orbita(p["a"]), 2) for p in PLANETAS.values()] + [round(raio_orbita(5.2) + 4, 2)],
                  zones=[dict(solar=z, r=round(raio_orbita(2 ** (-(z - 0.5) / 2)), 2)) for z in range(3, -5, -1)],
                  belt=[round(raio_orbita(2.15), 2), round(raio_orbita(3.3), 2)]),
        nodes=list(NOS.values()), edges=ARESTAS, validation=tabela)
    saida.write_text(json.dumps(dados, ensure_ascii=False, indent=1), encoding="utf-8")
    print("gravado:", saida)


if __name__ == "__main__":
    main()
