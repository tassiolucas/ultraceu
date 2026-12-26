# Regras implementadas (v0.1)

Texto próprio, escrito a partir do código em `core/`. Cada item cita a função que o implementa.

## Escala

| Grandeza | Valor |
| --- | --- |
| Turno | 1 ano |
| Unidade de massa | 1 tanque = 40 t |
| Queima | 2,5 km/s de delta-v |
| Empuxo | nível 1 = 0,75 kN; cada nível dobra |
| Consumo | 40 ÷ velocidade de exaustão em km/s, em passos por queima |
| Gravidade do sítio | nível 1 = 0,75 mili-g; cada nível dobra |
| Energia solar | −2 × log2(distância ao Sol em UA), arredondado |

## Massa e combustível (`FuelStrip`, `Flight.dry_mass`)

- Massa seca = soma dos módulos + tanques de carga, nunca menos que 1.
- A massa úmida anda numa régua de posições discretas. Entre a massa m e m+1 há `round(ln((m+1)/m) ÷ ln(1,0645))` passos, no mínimo 1: 11, 6, 5, 4, 3, 2, 2, 2, 2, 2 e depois 1 por tanque.
- Combustível = passos entre a posição úmida e a posição da massa seca.
- Massa úmida máxima 32; acima de massa seca 23 a nave não se move.
- Classe de peso pela massa úmida: Pluma até 2 (+2), Sonda até 4 (+1), Batedor até 8 (0), Cargueiro até 16 (−1), Rebocador até 32 (−2).

## Empuxo líquido (`Flight.thrust_report`)

Calculado antes do voo e válido para o voo inteiro, nesta ordem:

1. empuxo de base do propulsor escolhido;
2. pós-combustão, se houver: +1 por um custo em passos, pago antes de voar;
3. modificador da classe de peso, já com o combustível da pós-combustão gasto;
4. energia solar da zona onde a nave está, se o propulsor ou seu gerador depende do Sol;
5. modificadores dos suportes.

Propulsor que exige suporte (gerador) só funciona com um na mesma nave. Havendo mais de um, usa o que rende mais.

## Movimento (`Flight.plan`, `Flight.fly`)

- Cada nave voa uma vez por ano, com um propulsor para o voo todo.
- A nave anda quanto quiser pelas rotas. O limite é o número de queimas do ano, igual ao empuxo líquido, e o combustível.
- Entrar num espaço de queima custa uma queima: gasta "consumo" passos.
- Num cruzamento de Hohmann, seguir na mesma linha é grátis; trocar de linha sem parar é um pivô de 2 queimas. Quem para no cruzamento e segue no ano seguinte vira de graça.
- Entroncamentos, pontos de Lagrange, queimas e perigos permitem virar de graça.
- Não se volta pelo trecho por onde se acabou de entrar, nem se repete espaço no mesmo voo.
- Com empuxo líquido abaixo de 1 a nave só segue por inércia: nada de queima nem pivô.
- O gasto fracionário é somado e arredondado para cima no fim do voo.
- Pode-se parar em qualquer espaço, menos numa queima de pouso.

## Pouso e decolagem

- Entrar num sítio encerra o voo.
- Com motor: empuxo líquido maior que a gravidade do sítio, sem gasto além das queimas de pouso do caminho.
- Queima de pouso: sempre paga com combustível, nunca com bônus. A meia queima conta como uma queima no limite e gasta metade.
- Por seta de aerofrenagem: sem exigência de empuxo, só no sentido da seta.

## Dados no caminho

- **Perigo** (aerofrenagem): rola 1d6; com 1 a nave se perde e as patentes voltam para a mão. Pagar a margem de segurança (4 de água) dispensa a rolagem.
- **Atmosfera**: módulos marcados como frágeis (a vela) são destruídos ao entrar numa aerofrenagem.
- **Radiação**: 1d6 menos o empuxo líquido; todo módulo com resistência menor que o resultado se perde. Se o propulsor ativo ou seu gerador se perder, a nave para ali.
- **Sobrevoo**: rende queimas-bônus, que pagam queimas comuns e pivôs.

## Turno (`GameRules`)

- Uma operação por ano: **renda** (+1 de água) ou **lançamento** (uma patente da mão vira hardware na base; custa a massa em água) ou **extração** (`GameRules.extract`): pousada num sítio, a nave ganha 1 + água do sítio − índice de extração da melhor peça a bordo, em tanques de combustível.
- Ações livres, com a nave junto da base: passar módulos entre base e nave, abastecer (1 de água = 1 tanque), devolver tanques, alijar passos.
- Encerrar o ano libera nave e operação.

## Corrida (`Race`)

- Vale a amostra extraída no mundo pedido e trazida até a órbita baixa da Terra. Perder a nave perde as amostras a bordo.
- A partida acaba no fim do ano em que alguém completa, ou no ano limite. Ordem: quem completou, amostras entregues, amostras a bordo, água.

## Ainda fora

Leilão e mercado de patentes, prospecção, reivindicação, fábricas, produção fora da Terra, postos, carga, reatores, radiadores e calor, graus de combustível, ciclo solar e eventos, pontuação, política, mais de um jogador.
