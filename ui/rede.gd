class_name Rede extends Node
## Ponte com web/rede.js: abre ou entra numa sala por código e troca mensagens.
## Quem abre a sala é a mesa: guarda a partida, move os robôs e repassa as jogadas.

signal sala_aberta(codigo: String)
signal entrou(id: String)
signal saiu(id: String)
signal mensagem(id: String, dados: Dictionary)
signal falhou(motivo: String)

const LETRAS := "ABCDEFGHJKMNPQRSTUVWXYZ"   # sem I, L e O, que confundem

var codigo := ""
var mesa := false                # este aparelho abriu a sala
var ativa := false

var _js: JavaScriptObject
var _ouvinte: JavaScriptObject
var _tentativas := 0


func _ready() -> void:
	if OS.has_feature("web"):
		_js = JavaScriptBridge.get_interface("UltraRede")
		if _js != null:
			_ouvinte = JavaScriptBridge.create_callback(_ao_ouvir)
			_js.ouvir(_ouvinte)


func disponivel() -> bool:
	return _js != null


func codigo_do_link() -> String:
	return str(_js.codigoDoLink()) if _js != null else ""


func chave() -> String:
	return str(_js.chave()) if disponivel() else ""


func link() -> String:
	return str(_js.link(codigo)) if _js != null else ""


func copiar(texto: String) -> bool:
	if _js != null:
		return bool(_js.copiar(texto))
	DisplayServer.clipboard_set(texto)
	return true


func criar() -> void:
	mesa = true
	ativa = true
	_tentativas = 0
	_sorteia()


func _sorteia() -> void:
	codigo = ""
	for i in 5:
		codigo += LETRAS[randi() % LETRAS.length()]
	_js.criar(codigo)


func entrar(p_codigo: String) -> void:
	mesa = false
	ativa = true
	codigo = p_codigo
	_js.entrar(codigo)


func enviar(dados: Dictionary, id: String = "") -> void:
	if ativa and _js != null:
		_js.enviar(id, JSON.stringify(dados))


func soltar(id: String) -> void:
	if _js != null:
		_js.soltar(id)


func fechar() -> void:
	ativa = false
	mesa = false
	codigo = ""
	if _js != null:
		_js.fechar()


func _ao_ouvir(args: Array) -> void:
	# Sai da pilha do JavaScript antes de mexer no jogo.
	_trata.call_deferred(str(args[0]), str(args[1]), str(args[2]))


func _trata(tipo: String, id: String, dado: String) -> void:
	if not ativa:
		return
	match tipo:
		"sala":
			sala_aberta.emit(codigo)
		"entrou":
			entrou.emit(id)
		"saiu":
			saiu.emit(id)
		"dados":
			var v: Variant = JSON.parse_string(dado)
			if v is Dictionary:
				mensagem.emit(id, v)
		"erro":
			if dado == "unavailable-id" and mesa and _tentativas < 4:
				_tentativas += 1
				_sorteia()
				return
			falhou.emit({"peer-unavailable": "Não achei essa sala. Confira o código.",
				"sem-rede": "A conexão não carregou. Recarregue a página.",
				"browser-incompatible": "Este navegador não permite jogar em rede.",
				"network": "Sem internet para ligar os aparelhos.",
				"server-error": "O serviço que liga os aparelhos não respondeu."}.get(dado, "Não consegui ligar os aparelhos (%s)." % dado))
