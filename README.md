<div align="center">

<img src="icon.svg" width="96" alt="Ícone do Ultracéu">

# Ultracéu

**Exploração e indústria no Sistema Solar, com física de verdade e as contas à mostra.**

[![testes e página](https://github.com/tassiolucas/ultraceu/actions/workflows/pagina.yml/badge.svg)](https://github.com/tassiolucas/ultraceu/actions/workflows/pagina.yml)
![Godot 4.8](https://img.shields.io/badge/Godot-4.8-478cbf?logo=godotengine&logoColor=white)
![versão 0.1](https://img.shields.io/badge/vers%C3%A3o-0.1-7df9c4)

### [▶ Jogar no navegador](https://tassiolucas.github.io/ultraceu/)

</div>

Esta é a versão 0.1, o protótipo de voo: uma nave, um mapa do sistema interno e as regras de movimento. A página funciona melhor no computador, com mouse e tela larga; ainda não há suporte a toque.

![Protótipo de voo](docs/captura.png)

## O que já funciona

- **Mapa próprio**, gerado de dados orbitais reais: 97 espaços, 25 sítios, de Mercúrio ao cinturão principal.
- **Regras de voo**: empuxo líquido, classe de peso, energia solar, limite de queimas por ano, pivô em cruzamento de Hohmann, queimas de pouso, aerofrenagem, sobrevoo com queimas-bônus, cinturão de radiação e voo por inércia.
- **Régua de combustível** discreta, derivada da equação do foguete.
- **Planejador de rota**: mostra tudo o que está ao alcance no ano, com a rota mais econômica e a mais segura.
- **Explicação de recusa**: clicar num destino fora de alcance diz o que falta (queimas, combustível ou empuxo).
- **Turno**: renda, lançamento de patentes à base, montagem da nave, abastecimento, passagem de ano.
- **Salvar e carregar**, com semente de dados gravada.
- **375 verificações automáticas** das regras, sem interface.

## Como abrir

1. Instale o [Godot 4.8](https://godotengine.org/download) (versão padrão, sem .NET).
2. Abra o Godot, clique em **Importar** e escolha o `project.godot` desta pasta.
3. Aperte F5.

## Como jogar o protótipo

1. A nave começa na órbita baixa da Terra, só com a cápsula tripulada e sem combustível.
2. Clique em **+1 tanque** algumas vezes: cada tanque custa 1 de água da base.
3. Os espaços com anel verde estão ao alcance neste ano. O número ao lado é o combustível gasto, em passos.
4. Clique num destino para ver as rotas e aperte **Voar**. Destinos fora de alcance mostram o motivo.
5. **Encerrar ano** libera a nave para voar de novo.
6. Para trocar de motor, passe módulos entre a base e a nave e escolha o propulsor na lista.

Arrastar move o mapa; a roda do mouse aproxima.

## Testes

```
godot --headless --path . --import
godot --headless --path . -s tests/run_tests.gd
```

O mesmo roda no GitHub Actions (`.github/workflows/pagina.yml`), que também publica a página a cada push na `main`.

## Mapa

`python3 tools/mapgen/mapgen.py` recalcula `content/packs/original/map.json` e imprime a tabela de conferência (delta-v físico contra queimas no mapa). Detalhes em `tools/mapgen/README.md`.

## Estrutura

```
core/      regras puras: estado, régua, mapa, voo, ações de turno (sem nós de cena)
content/   packs/original: constantes de regra, tecnologias, mapa e cenários
ui/        cena principal: mapa 2D, painel da nave, rota em prévia, diário
tools/     gerador de mapa
tests/     testes de regra
docs/      regras implementadas e estado do projeto
```

O motor só lê pacotes de conteúdo. Trocar `content/packs/original` por outro pacote muda mapa, tecnologias e números sem tocar em código.

## Conteúdo e direitos

O pacote `original` não traz nome, mapa, cartas, textos nem arte de jogos de terceiros. As mecânicas são regras de jogo; os números saem de fichas técnicas e de mecânica orbital (ver `docs/REGRAS.md`). Livros de regras usados como referência de estudo não ficam neste repositório.
