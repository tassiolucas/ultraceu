class_name Reason extends RefCounted
## Motivo estruturado de uma recusa. A interface transforma em frase (Texts)
## e, no futuro, liga rule_id ao verbete do códex que explica a regra.

var code: String = ""
var params: Dictionary = {}
var rule_id: String = ""


func _init(p_code: String = "", p_params: Dictionary = {}, p_rule_id: String = "") -> void:
	code = p_code
	params = p_params
	rule_id = p_rule_id


func text() -> String:
	return Texts.reason(code, params)
