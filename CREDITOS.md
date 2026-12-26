# Créditos dos mundos em 3D

- **Texturas de Vênus, Marte, Fobos, Deimos e Júpiter, e formas de Vesta, Eros, Itokawa e Bennu:** [NASA 3D Resources](https://github.com/nasa/NASA-3D-Resources).
- **Terra:** Blue Marble Next Generation, NASA Earth Observatory.
- **Lua:** CGI Moon Kit, NASA Scientific Visualization Studio (dados da LRO).
- **Mercúrio e Ceres:** aparência provisória, feita com o relevo da Lua recolorido. Não são mapas reais.
- **Ryugu e os demais asteroides:** formas ilustrativas; Ryugu usa a forma de Bennu.
- **Peças da nave e imagens dos cartões:** desenho próprio, modelado em formas simples no Blender (`tools/kit_blender.py`), detalhado com [FLUX.2 klein 4B](https://huggingface.co/black-forest-labs/FLUX.2-klein-4B) (Apache-2.0) e convertido em 3D com [TRELLIS](https://github.com/microsoft/TRELLIS) (MIT). O caminho está em `tools/gera3d/`. A cápsula e o tanque são modelados só no Blender (`tools/pecas_torneadas.py`).
- **Paisagens e céu das cenas de voo** (`assets/cenas/`): imagens geradas para o projeto com FLUX.2 klein 4B (Apache-2.0). São ilustrações, não fotos dos lugares.
- **Fonte:** [Exo 2](https://github.com/googlefonts/Exo-2.0), licença SIL OFL (`assets/fontes/OFL.txt`).

O uso deste material não significa endosso da NASA. As imagens são preparadas por `tools/mundos.py`.

## Conexão entre aparelhos

- [PeerJS](https://peerjs.com) 1.5.5, licença MIT (`web/peerjs-LICENSE.txt`).
