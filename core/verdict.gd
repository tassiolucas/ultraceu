class_name Verdict extends RefCounted
## Resultado de uma validação: vazio = pode; senão, a lista de motivos.

var reasons: Array[Reason] = []

var ok: bool:
	get:
		return reasons.is_empty()


func add(code: String, params: Dictionary = {}, rule_id: String = "") -> Verdict:
	reasons.append(Reason.new(code, params, rule_id))
	return self


func has(code: String) -> bool:
	for r in reasons:
		if r.code == code:
			return true
	return false


func text() -> String:
	var parts: PackedStringArray = []
	for r in reasons:
		parts.append(r.text())
	return "\n".join(parts)
