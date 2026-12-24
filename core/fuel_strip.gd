class_name FuelStrip extends RefCounted
## Régua de combustível: posições discretas entre massas inteiras.
## Entre a massa m e m+1 há steps_per_tank[m-1] passos; um passo é o
## propelente de uma queima com consumo 1. A tabela vem do pacote de conteúdo.

var steps_per_tank: Array[int] = []
var cum: Array[int] = [0, 0]  # cum[m] = passos acumulados da massa 1 até a massa inteira m
var max_wet: int = 32
var max_dry: int = 23
var classes: Array[Dictionary] = []


func setup(rules: Dictionary) -> void:
	steps_per_tank.clear()
	for v in rules["steps_per_tank"]:
		steps_per_tank.append(int(v))
	max_wet = int(rules.get("max_wet_mass", steps_per_tank.size() + 1))
	max_dry = int(rules.get("max_dry_mass", max_wet))
	cum = [0, 0]
	for m in range(1, max_wet):
		cum.append(cum[m] + steps_per_tank[m - 1])
	classes.clear()
	for c: Dictionary in rules["weight_classes"]:
		classes.append(c)


## Posição da massa seca (sempre uma massa inteira).
func dry_pos(dry_mass: int) -> int:
	return cum[clampi(dry_mass, 1, max_wet)]


## Massa, em tanques, de uma posição da régua.
func mass_at(pos: float) -> float:
	if pos <= 0.0:
		return 1.0
	for m in range(1, max_wet):
		if pos < float(cum[m + 1]):
			return float(m) + (pos - float(cum[m])) / float(steps_per_tank[m - 1])
	return float(max_wet)


## Posição de uma massa, arredondada para baixo até um passo da régua.
func pos_of_mass(mass: float) -> int:
	var m: int = clampi(int(floor(mass + 0.000001)), 1, max_wet)
	if m >= max_wet:
		return cum[max_wet]
	var frac: float = clampf(mass - float(m), 0.0, 1.0)
	return cum[m] + int(floor(frac * float(steps_per_tank[m - 1]) + 0.000001))


## Classe de peso (nome e modificador de empuxo) de uma massa úmida.
func weight_class(wet_mass: float) -> Dictionary:
	for c in classes:
		if wet_mass <= float(c["max_wet"]) + 0.000001:
			return c
	return classes[classes.size() - 1]
