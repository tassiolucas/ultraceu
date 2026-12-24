class_name ModuleState extends RefCounted
## Um equipamento físico numa pilha (a patente é a ideia; isto é o hardware).

var tech_id: String = ""
var built: String = "terra"   # "terra" (lançado da Terra) ou "espaco" (fabricado fora)


func _init(p_tech_id: String = "", p_built: String = "terra") -> void:
	tech_id = p_tech_id
	built = p_built


func to_dict() -> Dictionary:
	return {"tech": tech_id, "built": built}


static func from_dict(d: Dictionary) -> ModuleState:
	return ModuleState.new(str(d["tech"]), str(d.get("built", "terra")))
