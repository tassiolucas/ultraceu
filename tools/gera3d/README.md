# Peças da nave geradas com modelos abertos

1. `tools/kit_blender.py` modela cada peça em formas simples e tira uma foto (`build/refs/`).
2. FLUX.2 klein 4B (Apache-2.0) redesenha a foto com mais detalhe, sem mudar a peça.
3. TRELLIS `image-large` (MIT) transforma a imagem em malha com cor por vértice: `trellis.py`, em GPU de 16 GB ou mais.
4. `normaliza.py` põe a proa em +X, acerta o tamanho, corrige a cor e reduz as faces para a web.

Os passos 2 e 3 rodaram no Google Colab (L4).
