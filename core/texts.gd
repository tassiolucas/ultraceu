class_name Texts extends RefCounted
## Frases em português para motivos de recusa e para o diário de bordo.

const REASONS := {
	"sem_propulsor": "A nave não tem um propulsor selecionado.",
	"falta_suporte": "Este propulsor precisa de {tipo} na mesma nave.",
	"ja_moveu": "Esta nave já voou neste ano.",
	"sem_rota": "Não há rota até lá: as setas de aerofrenagem só valem num sentido.",
	"so_inercia": "Com empuxo líquido {net} a nave só segue por inércia, e essa rota pede queimas: {precisa}.",
	"queimas_demais": "A rota pede {precisa} queimas e o empuxo líquido permite {limite} por ano. Pare num ponto do caminho e continue no ano seguinte.",
	"combustivel_insuficiente": "Falta combustível: a rota pede {precisa} passos e a nave tem {tem}.",
	"empuxo_abaixo_da_gravidade": "Pouso e decolagem com motor exigem empuxo líquido maior que a gravidade {tamanho} do sítio; o seu é {net}.",
	"rota_indisponivel": "Nenhuma combinação de queimas e combustível fecha essa rota neste ano.",
	"operacao_feita": "A operação deste ano já foi usada.",
	"agua_insuficiente": "Falta água: custa {custo} e a base tem {tem}.",
	"fora_da_base": "Isso só pode ser feito com a nave junto da base.",
	"massa_umida_maxima": "A massa úmida não pode passar de {max}.",
	"massa_seca_maxima": "Pesada demais para voar: massa seca {tem}, e o máximo é {max}.",
	"sem_combustivel": "A nave não tem esse tanto de combustível.",
	"nao_esta_na_mao": "Essa tecnologia não está entre as suas patentes.",
	"fora_de_sitio": "Só dá para extrair água pousado num sítio.",
	"sem_extracao": "A nave não tem como tirar água deste sítio.",
	"nave_vazia": "Monte a nave no hangar antes de abastecer.",
	"modulo_invalido": "Módulo não encontrado.",
}

const SUPPORTS := {"gerador": "um gerador"}

const KINDS := {
	"orbita": "Órbita: pode parar aqui sem custo.",
	"queima": "Queima: entrar custa o consumo do propulsor e conta no limite do ano.",
	"polo": "Entroncamento livre: muda de rota sem custo.",
	"lagrange": "Ponto de Lagrange: muda de rota sem custo.",
	"hohmann": "Cruzamento de Hohmann: seguir reto é grátis; virar sem parar custa 2 queimas.",
	"pouso": "Queima de pouso: não aceita queima-bônus e não dá para parar nela.",
	"sitio": "Sítio: pousar encerra o movimento.",
	"aerofreio": "Aerofrenagem: sem custo, mas rola um dado; com 1 a nave se perde.",
	"cinturao": "Cinturão de radiação: dado menos empuxo líquido; módulos menos resistentes que o resultado se perdem.",
	"sobrevoo": "Sobrevoo: o estilingue gravitacional rende queimas-bônus.",
	"limite": "Borda do mapa atual.",
}


static func reason(code: String, params: Dictionary) -> String:
	return str(REASONS.get(code, code)).format(params)


static func support_name(type: String) -> String:
	return str(SUPPORTS.get(type, type))


static func kind(kind_id: String) -> String:
	return str(KINDS.get(kind_id, ""))


## Linha de prévia ou de diário para um acontecimento do voo.
static func plural(n: Variant, one: String, many: String) -> String:
	return "%d %s" % [int(n), one if int(n) == 1 else many]


static func event(ev: Dictionary) -> String:
	match str(ev.get("t", "")):
		"decolagem":
			return "Decola de %s." % ev["sitio"]
		"pivo":
			return "Pivô em %s: %d queimas." % [ev["em"], ev["queimas"]]
		"queima":
			return "Queima em %s." % ev["em"]
		"bonus_usado":
			return "Usa %s do sobrevoo." % plural(ev["queimas"], "queima-bônus", "queimas-bônus")
		"queima_pouso":
			return "Meia queima de pouso." if ev["meia"] else "Queima de pouso."
		"pouso":
			return "Pouso com motor em %s." % ev["sitio"]
		"pouso_aerofreio":
			return "Desce de paraquedas em %s." % ev["sitio"]
		"sobrevoo":
			return "%s: ganha %s." % [ev["em"], plural(ev["queimas"], "queima-bônus", "queimas-bônus")]
		"pos_combustao":
			return "Pós-combustão: %d passos de combustível por +1 de empuxo." % ev["passos"]
		"seguro":
			return "%s: paga %d de água pela margem de segurança e passa sem rolar." % [ev["em"], ev["custo"]]
		"perigo":
			if not ev.has("dado"):
				return "%s: rola um dado; com 1 a nave se perde." % ev["em"]
			if ev["falhou"]:
				return "%s: tirou %d. A nave se perde; as patentes voltam para a mão." % [ev["em"], ev["dado"]]
			return "%s: tirou %d e passou." % [ev["em"], ev["dado"]]
		"radiacao":
			if not ev.has("dado"):
				return "%s: rolagem de radiação." % ev["em"]
			var lost: Array = ev["perdidos"]
			if lost.is_empty():
				return "%s: dado %d, radiação %d. Nada se perde." % [ev["em"], ev["dado"], ev["nivel"]]
			return "%s: dado %d, radiação %d. Perdeu: %s." % [ev["em"], ev["dado"], ev["nivel"], ", ".join(lost)]
		"vela_queimada":
			return "A atmosfera destrói: %s." % ", ".join(ev["perdidos"])
		"parada_forcada":
			return "Sem propulsão, a nave para em %s." % ev["em"]
		"nave_perdida":
			return "A nave deixou de existir."
		"chegada":
			return "Chegou: %s. Gastou %s; no tanque, %d." % [ev["em"], plural(ev["gasto"], "passo", "passos"), ev["resta"]]
		"renda":
			return "Renda: +%d de água na base." % ev["agua"]
		"lancamento":
			return "Lança %s à base por %d de água." % [ev["nome"], ev["custo"]]
		"abastece":
			return "Abastece %s: %d passos de combustível a bordo." % [plural(ev["tanques"], "tanque", "tanques"), ev["passos"]]
		"vez":
			return "Vez de %s." % ev["quem"]
		"fim":
			return "Fim da corrida."
		"amostra":
			return "%s recolheu uma amostra: %s." % [ev["quem"], ev["mundo"]]
		"entrega":
			return "%s entregou a amostra: %s." % [ev["quem"], ev["mundo"]]
		"completou":
			return "%s completou a corrida no ano %d!" % [ev["quem"], ev["ano"]]
		"extrai":
			return "Tira %s de água de %s: %d passos a bordo." % [plural(ev["tanques"], "tanque", "tanques"), ev["em"], ev["passos"]]
		"devolve":
			return "Devolve %s à base." % plural(ev["tanques"], "tanque", "tanques")
		"alija":
			return "Joga fora %s de combustível." % plural(ev["passos"], "passo", "passos")
		"transfere":
			return "%s vai para %s." % [ev["nome"], ev["destino"]]
		"ano":
			return "Começa o ano %d." % ev["ano"]
	return str(ev)
