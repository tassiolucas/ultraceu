# Estado do projeto

Atualizado em 25/12/2026.

## Decisões em vigor

- **Nome de trabalho: Ultracéu.** Falta busca de marca no INPI e nas lojas antes de publicar.
- **Versão própria.** Nome, mapa, tecnologias, facções, textos e arte são nossos.
- **Mecânicas fiéis ao jogo de mesa de referência**, com números próprios derivados de física e de fichas técnicas. Melhorias de regra ficam para depois.
- **Motor por pacotes de conteúdo.** O pacote `original` é o nosso; outros pacotes podem entrar depois sem mudar o motor.
- **Godot 4.8, GDScript tipado, renderizador Compatibility.**

## Feito (v0.1, 24/12)

- Gerador de mapa em Python: 97 espaços, 106 trechos, 25 sítios; pior erro contra a física 0,65 queima.
- Núcleo de regras de voo e de turno em `core/`, sem dependência de cena.
- 386 verificações em `tests/run_tests.gd`, todas passando no Godot 4.8 headless.
- Cena jogável: mapa, painel da nave, prévia de rota, explicação de recusa, diário, salvar e carregar.
- Fluxo conferido na cena real: abastecer, voar com dados, perder a nave, salvar, carregar.

## Feito (v0.2, 24/12)

- Corrida a Marte: missão guiada de cinco passos, com destaque do que clicar, vitória e aviso de nave perdida.
- Interface refeita: barra de cima, cartão de missão, cartão da nave com barra de combustível, destino só quando há seleção.
- Hangar: montagem da nave e lançamento de patentes em cartões.
- Pano de fundo do mapa: Sol, órbitas, estrelas e discos dos mundos.
- Publicação automática em https://tassiolucas.github.io/ultraceu/.
- O que falta em relação ao jogo de mesa está nas issues do repositório.

## Feito (v0.3, 24/12)

- Mapa heliocêntrico em 3D: Sol no centro, mundos no raio da sua órbita (comprimido: 24 × a^0,7), zonas solares em faixas e rotas em espiral. Custos e ligações não mudaram.
- Mundos com texturas e formas públicas da NASA (ver CREDITOS.md).
- Câmera que move, gira e aproxima, com vistas prontas.
- Nave 3D feita por script no Blender; ainda não muda com os módulos montados.

## Feito (v0.4, 25/12)

- Dez peças de nave em 3D geradas com modelos abertos (FLUX.2 klein e TRELLIS), a partir de formas nossas do Blender. Caminho em `tools/gera3d/`.
- `ui/ship_model.gd` monta a nave a partir dos módulos e da água: tripulação, carga sobre treliça, tanques, geradores e propulsores.
- Hangar com a nave girando, resumo de empuxo por motor e imagem em cada cartão.
- No mapa, a nave aparece num balão próprio, que procura o lugar mais livre.

## Feito (v0.4.1, 25/12): desempenho

- Símbolos e nomes do mapa em `ui/map_symbols.gd`, redesenhados só quando algo muda; rotas comuns numa malha única.
- Medido no Chrome com o mapa parado: de 27 para 7 ms de processador por quadro e de 862 para 117 chamadas de desenho.
- A cena 3D baixa de qualidade sozinha, em até dois degraus, se ficar abaixo de 45 quadros por segundo.

## Feito (v0.5, 25/12): interface para toque

- `ui/main.gd` só controla; `ui/hud.gd` cuida do mapa, `ui/hangar.gd` da montagem e `ui/style.gd` das cores, ícones e fonte.
- Medidas em pontos, com alvo de toque de 48. Mesma interface em pé, deitada e no computador.
- Pinça aproxima no ponto dos dedos e gira; um dedo arrasta; tocar no vazio fecha o painel.
- Um painel deslizante só: destino, nave, atalhos do mapa, menu e diário. Medidor de combustível em queimas.
- A nave percorre a rota voada e a câmera acompanha.
- Hangar em tela cheia, nave que gira no dedo e cartões que viram para explicar a peça.

## Feito (v0.5.1, 25/12): conferência geral

- `tests/auditoria.gd` joga 400 partidas ao acaso a cada publicação e confere: água, peças, régua, missão e salvamento.
- Corrigido: nave desmontada escondia a água; margem de segurança podia ser ligada sem água; missão dava a nave por perdida ao desmontá-la; "1 tanque" jogava fora 1 passo; radiação não aparecia no botão da rota.
- O hangar mostra o rendimento de cada motor e explica por que as queimas mudam com o peso.
- Cápsula e tanque refeitos; tanques em volta do casco, com o bocal sempre livre.
- Conhecido: com água fracionária a bordo, trocar peças arredonda para baixo até um passo, como manda a régua.

## Feito (v0.6, 25/12): ida e volta

- Extração de água nos sítios, como operação do ano (issue 14). Cápsula, robô minerador e refinaria extraem.
- Corrida a Marte com oito passos: pousar no polo, fazer combustível e voltar à órbita da Terra (parte da issue 1).

## Feito (v0.7, 25/12): a nave voa

- A nave fica na cena 3D do mapa, sem balão, e percorre a rota acelerando, virando de popa e freando, com o jato do motor em uso.
- `ui/flight_scene.gd`: cenas de partida, aerofrenagem, pouso (motor ou paraquedas), decolagem e perda. Tocar pula; dá para desligar no menu.
- Nave pesada demais: o jogo calcula e oferece quanto de água soltar.

## Feito (v0.8, 26/12): corrida, robôs, salas e menu

- `core/race.gd`: trazer à órbita da Terra a amostra de cada mundo do objetivo; todos jogam o mesmo número de anos. Vários jogadores, um ano cada, sem interferência direta entre eles.
- `core/bot.gd` e `core/turn.gd`: robôs em três níveis, com as mesmas regras e a mesma informação das pessoas.
- `ui/menu.gd`: abertura, partidas, opções, sala, troca de mãos e resultado. `ui/partidas.gd`: salvamento automático no aparelho.
- `web/rede.js` e `ui/rede.gd`: sala com código de 5 letras. Os aparelhos falam direto entre si (WebRTC); o serviço público do PeerJS só os apresenta. Quem cria a sala guarda a partida e move os robôs.
- Cada jogada manda o estado inteiro e os acontecimentos; o outro lado confere e anima. Quem cai é notado em até 20 s, um robô joga por ele e o lugar volta quando ele retorna.
- Teste local da sala: servidor `peer` em 127.0.0.1:9000 e a página com `?sinal=localhost:9000`.
- Limite: sem servidor de retransmissão próprio, redes muito fechadas (VPN, empresa) podem impedir a ligação. O jogo confia nos participantes; não há proteção contra trapaça.

## Limites conhecidos

- Ângulos dos mundos são de composição, não de uma data real; asteroides do cinturão ficam um pouco afastados do seu raio para dar leitura.

- Elementos orbitais dos asteroides digitados de referência; falta conferir com o JPL SBDB.
- Planetas tratados como órbitas circulares e coplanares; Mercúrio é o mais afetado.
- Bônus do sobrevoo de Vênus (+2) é valor de projeto, sem conta por trás.
- Valores de água e classe dos sítios são de projeto, informados pela literatura.
- Interface pensada para desktop 1600×900; ainda sem toque nem layout de celular.
- Sem legenda de símbolos na tela (o texto sob o cursor explica cada espaço).
- Uma nave por jogador; sem postos nem carga.

## Ordem de ataque até 31/12

1. **Sítios vivos:** postos, carga e tanques, reabastecimento com água local, prospecção e reivindicação.
2. **Mapa:** Júpiter e luas galileanas com cinturão de radiação; conferência com o SBDB.
3. **Patentes:** baralhos, leilão e mercado com adversários simples; 20 tecnologias; reatores, geradores, radiadores e calor.
4. **Indústria:** fábrica, produção fora da Terra, mercado, pontuação; ciclo solar e eventos.
5. **Naves 3D:** kit modular em Blender, hangar e animação de voo.
6. **Ensino:** campanha em degraus, planejador de vários anos, legenda e códex.
7. **Mesa:** vários jogadores no mesmo aparelho e IA básica; primeiro APK Android.
8. **Demo:** polimento e roteiro de demonstração.
