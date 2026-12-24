class_name ContentDB extends RefCounted
## Pacote de conteúdo carregado: constantes de regra, tecnologias e mapa.
## O motor só conhece este formato; trocar de pacote não mexe em código.

var dir: String = ""
var pack: Dictionary = {}
var rules: Dictionary = {}
var techs: Dictionary = {}   # id -> Dictionary
var map: MapGraph
var strip: FuelStrip


static func load_pack(pack_dir: String) -> ContentDB:
	var db := ContentDB.new()
	db.dir = pack_dir
	db.pack = read_json(pack_dir.path_join("pack.json"))
	db.rules = db.pack["rules"]
	var files: Dictionary = db.pack["files"]
	for t: Dictionary in read_json(pack_dir.path_join(str(files["techs"])))["techs"]:
		db.techs[str(t["id"])] = t
	db.map = MapGraph.from_data(read_json(pack_dir.path_join(str(files["map"]))))
	db.strip = FuelStrip.new()
	db.strip.setup(db.rules)
	return db


static func read_json(path: String) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(data is Dictionary, "JSON inválido: " + path)
	return data


func tech(id: String) -> Dictionary:
	return techs.get(id, {})


func tech_name(id: String) -> String:
	return str(tech(id).get("name", id))
