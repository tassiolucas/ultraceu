class_name MapGraph extends RefCounted
## Mapa como grafo: espaços (nós) ligados por trechos de rota (arestas).
## Cada aresta pertence a uma linha; num cruzamento de Hohmann, trocar de
## linha sem parar é um pivô.

var meta: Dictionary = {}
var home: String = ""
var nodes: Dictionary = {}          # id -> Dictionary normalizado
var edges: Array[Dictionary] = []   # {a, b, line, oneway, aerobrake}
var exits: Dictionary = {}          # id -> Array de {to, edge}


static func from_data(data: Dictionary) -> MapGraph:
	var g := MapGraph.new()
	g.meta = data.get("meta", {})
	g.home = str(g.meta.get("home", ""))
	for raw: Dictionary in data["nodes"]:
		var id: String = str(raw["id"])
		var kind: String = str(raw["kind"])
		var p: Array = raw.get("pos", [0, 0])
		g.nodes[id] = {
			"id": id,
			"kind": kind,
			"name": str(raw.get("name", id)),
			"pos": Vector3(float(p[0]), float(p[1]), float(p[2]) if p.size() > 2 else 0.0),
			"body": str(raw.get("body", "")),
			"solar": int(raw.get("solar", 0)),
			"burn": int(raw.get("burn", 0)),
			"lander": str(raw.get("lander", "")),
			"turn": str(raw.get("turn", "pivo" if kind == "hohmann" else "livre")),
			"hazard": str(raw.get("hazard", "")),
			"flyby": int(raw.get("flyby", 0)),
			"radiation": bool(raw.get("radiation", false)),
			"site": raw.get("site", {}),
			"label": str(raw.get("label", "")),
		}
		g.exits[id] = []
	var index: int = 0
	for raw: Dictionary in data["edges"]:
		var e := {
			"a": str(raw["a"]),
			"b": str(raw["b"]),
			"line": str(raw.get("line", "")),
			"oneway": bool(raw.get("oneway", false)),
			"aerobrake": bool(raw.get("aerobrake", false)),
			"arc": float(raw.get("arc", 0.0)),
		}
		g.edges.append(e)
		g.exits[e["a"]].append({"to": e["b"], "edge": index})
		if not e["oneway"]:
			g.exits[e["b"]].append({"to": e["a"], "edge": index})
		index += 1
	return g


func is_site(id: String) -> bool:
	return str(nodes[id]["kind"]) == "sitio"


func can_stop(id: String) -> bool:
	return str(nodes[id]["lander"]) == ""


func site_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in nodes:
		if is_site(id):
			out.append(id)
	return out
