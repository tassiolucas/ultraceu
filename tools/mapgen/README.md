# Gerador de mapa

`mapgen.py` transforma uma tabela de corpos reais num grafo de espaços e rotas e grava `content/packs/original/map.json`.

## Como os custos são calculados

- **Entre planetas:** transferência de Hohmann entre órbitas circulares; a queima sai da órbita baixa e aproveita o efeito Oberth.
- **Asteroides:** partida tangente até o afélio do corpo, com a mudança de plano dividida entre as duas pontas, mais 0,5 km/s de correções.
- **Cinturão desde a Terra:** a rota mais barata passa por Marte, onde uma queima no periastro troca o excesso de chegada pelo de partida.
- **Pouso:** 1,1 × a velocidade circular na órbita baixa (1,15 em Vênus, pela atmosfera).
- **Arredondamento:** o total desde a órbita baixa da Terra é dividido por 2,5 km/s e arredondado; as queimas de pouso usam meias unidades. Só corpos de gravidade 6 ou mais recebem queimas de pouso.

A tabela impressa no fim compara o delta-v físico com as queimas contadas no mapa. Os testes do jogo recusam qualquer linha com erro acima de 0,75 queima.

## Conferência com o JPL

Os elementos orbitais em `PEQUENOS` foram digitados de referência. Antes de um lançamento, confira cada corpo:

```
curl "https://ssd-api.jpl.nasa.gov/sbdb.api?sstr=Ceres&phys-par=1"
```

Compare `a`, `e`, `i`, diâmetro e GM com a linha do corpo e rode o gerador de novo.

## Como acrescentar um corpo

1. Acrescente a linha em `PEQUENOS` (ou o bloco do planeta em `construir`).
2. Dê a posição no leque do grupo (`LEQUE`) ou no leque dos asteroides próximos.
3. Rode `python3 tools/mapgen/mapgen.py` e olhe a tabela.
4. Rode os testes do jogo.
