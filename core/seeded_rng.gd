class_name SeededRng extends RefCounted
## Dados com semente: a mesma semente e as mesmas ações dão a mesma partida,
## o que permite salvar, repetir e testar.

var _rng := RandomNumberGenerator.new()

var state: int:
	get:
		return _rng.state
	set(value):
		_rng.state = value


func _init(seed_value: int = 0) -> void:
	_rng.seed = seed_value


func d6() -> int:
	return _rng.randi_range(1, 6)
