# Origem dos assets (para checar direitos antes de publicar)

Preencha/atualize sempre que entrar arquivo novo. "Ação" = o que falta resolver antes de lançar.

| Pasta / item | O que é | Origem | Licença / risco | Ação |
|---|---|---|---|---|
| `scripts/**` (código GDScript) | Todo o código do jogo | Escrito com o Claude para este projeto | Seu | Nenhuma |
| `scripts/world/item_models.gd` (modelos procedurais) | Modelos de itens feitos por código | Claude | Seu | Nenhuma |
| `assets/items/*.glb` (9 armas + 5 extras) | Revólver, Victory, escopeta, rifles, Enfield, M3, Reising, M42 | Gerados por IA 3D (você usou "Manus"/IA 3D) com base em armas reais da era WWII | Verifique os termos da ferramenta que gerou (uso comercial?). Armas reais são de domínio público; marcas gravadas, não | Confirmar termos de uso comercial da ferramenta |
| `assets/items/props/*.glb` (89 props) | Itens, comida, ferramentas | Gerados pelo ChatGPT (código/geometria) | Termos da OpenAI: normalmente você é dono do resultado | Confirmar; reveja se algum parece marca real |
| `assets/models/apocalypse_survivor.glb` + texturas | Sobrevivente antigo (hoje não é o principal) | IA 3D (com texturas Color/Normal/ORM) | Termos da ferramenta | Confirmar ou remover se não usar mais |
| `assets/hero/hero.glb` + texturas | Personagem oficial low-poly | IA 3D ("tripo_node" no arquivo → Tripo) | Termos do Tripo: o plano gratuito costuma exigir atribuição / ser não-comercial | **Verificar plano usado** antes de lançar |
| `assets/hero/anims/*.glb` (14 clipes) | Animações do personagem | Manus | Termos do Manus | Confirmar uso comercial |
| `art/reference/*` | Imagens de referência de estilo | IA / internet | Só referência, não entra no jogo | Não distribuir no APK |
| Mascote "Spiffo", nome "Project Zomboid" estilo | Referência visual | Project Zomboid (The Indie Stone) | **Marca registrada de terceiros** | Trocar por marca própria (ex.: "Last Stop Diner") |
| Mixamo (se for usado) | Animações/zumbis | mixamo.com (Adobe) | Grátis, uso comercial permitido; **não redistribuir os arquivos soltos** | Não commitar FBX/GLB crus em repositório público |
| Fontes, sons, músicas | (ainda não há) | — | — | Usar só CC0 / compradas / próprias |

## Resumo de risco
1. **Alto:** Spiffo/nome de Project Zomboid (marca de terceiros).
2. **Médio:** modelos de IA 3D (Tripo, Manus, ChatGPT). Cada ferramenta tem termos próprios, especialmente no plano grátis.
3. **Baixo:** código, itens procedurais, mixamo (se não redistribuir).

*Isto é um inventário, não aconselhamento jurídico.*
