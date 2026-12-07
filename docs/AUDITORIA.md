# Auditoria dos 35 prompts × jogo atual

Legenda: ✅ feito · 🟡 parcial / fraco · ❌ não feito.
Engine: Godot 4.3 (os prompts pedem Unity/C#; tudo foi adaptado).

| # | Prompt | Estado | O que falta |
|---|---|---|---|
| 1–7 | Arte conceitual | ✅ referências em `art/reference` | Só referência |
| 8 | GameManager / estados | ✅ | Descartar assets entre cenas (revisar) |
| 9 | Câmera 1ª/3ª | ✅ | Jumpscare shake |
| 10 | Touch contextual | ✅ | Aceleração do olhar ajustável |
| 11 | Postura e stamina | ✅ | Golpe pesado gastar mais, pular cerca |
| 12 | Chunks | 🟡 3×3 chunks | Impostors (billboards) no horizonte, medir RAM no celular |
| 13 | Dia/noite e clima | ✅ | Roupa molhada dar frio (hoje só cansa) |
| 14 | Interior | 🟡 | Telhado detectado (chuva não cai dentro), ambiente mais escuro, olhos se adaptam ao entrar/sair, som abafado com eco, parede abafa barulho para zumbis; faltam occlusion culling e interiores mobiliados melhor |
| 15 | Corte de água/luz | 🟡 | Luz cai (dia 4–7) e água (dia 2–4), lâmpadas piscam, torneiras nas casas, coletor de chuva, lanterna com pilha; geladeira que estraga comida ✅, gerador ✅; falta ferver água de rio |
| 16 | Menu atmosférico | 🟡 | Cena 3D (cabana, poeira, zumbis na névoa), fonte stencil, som de clique |
| 17 | Configurações | ✅ | SSAO/reflexos indisponíveis no renderizador Compatibility |
| 18 | Servidores | ❌ | Tela de criar partida com regras sandbox (população, comportamento, loot, fome/sede) |
| 19 | 60+ itens | ✅ (90) | Comida estraga: na geladeira sem energia e com o tempo na mochila (ovo 4 dias, maçã 5, leite 2, cozidos 1–3; enlatados não) |
| 20 | Inventário/loot | ✅ | — |
| 21 | Saúde e moodles | ✅ | Moodles de fome, sede, cansaço, pânico, frio/calor, dor, infecção etc. Falta roupa que isola do frio |
| 22 | Crafting | 🟡 | Fogueira cozinha ✅; faltam estações, pregos no taco, rasgar roupa |
| 23 | IA sensorial | ✅ | Alarmes de carro ✅, janelas quebrando ✅ |
| 24 | Hordas | 🟡 | Instancing / IA a 2 Hz longe (otimização) |
| 25 | Combate | ✅ | Equilíbrio no celular |
| 26 | Barricadas/construção | 🟡 | Barricada, parede e fogueira com prévia, giro, vida e desmontar; portas das casas ✅ (abrir/fechar, trancadas, zumbis quebram); janelas ✅, coletor de chuva ✅; faltam portão e cercas |
| 27 | Veículos | ✅ | Carros/caminhonete dirigíveis: combustível (galão), motor com vida, ligação direta (chave de fenda), atropelar, batida, faróis, som, save. Falta: peças/mecânica, outros tipos |
| 28 | Skills | ✅ | 5 habilidades por prática (nv 0-10) + livros que dobram o XP; save; lista na mochila |
| 29 | Multiplayer | ❌ | Netcode |
| 30 | VOIP / rádio | ❌ | Chat, voz, walkie-talkie |
| 31 | Save/load | ✅ | Slot único criptografado, autosave 45 s; falta carros/construções (não existem ainda) |
| 32 | Áudio | 🟡 | Sons sintetizados por código (passos por superfície, tiros, golpes, zumbis, chuva, vento, trovão, música adaptativa); falta trocar por sons gravados e eco/abafamento em interiores |
| 33 | Meta-eventos | ✅ | Tiros distantes, alarmes, helicóptero |
| 34 | Otimização | 🟡 | Pooling (balas, sangue, zumbis), LOD |
| 35 | Build / anti-cheat | 🟡 | APK automático ✅; assinatura/anti-cheat ❌ |

## Fora dos prompts, mas pendente
- Zumbis com modelo e animações próprios (hoje usam o boneco de caixas) — esperando Mixamo
- Roupas do personagem oficial (esperando os GLBs)
- Mouse no Android (esperando print do diagnóstico)
- Trocar Spiffo / nome (ver `docs/ASSETS.md`)

## Ordem proposta (o que se sente primeiro no celular)
1. **Save/load** (31) — sem isso não dá para jogar por horas
2. **Áudio** (32) — passos, tiros, zumbis, chuva, música (precisa de sons CC0)
3. **Zumbis melhores** (Mixamo) e roupas do personagem
4. **Barricadas e construção** (26) + fogueira (22)
5. **Interior** (14) + **corte de água/luz** (15) — dá o clima de sobrevivência
6. **Menu 3D** (16) e **criar partida** (18)
7. **Veículos** (27), **skills** (28), **eventos/helicóptero** (33)
8. **Otimização** (34) em paralelo, medindo no celular
9. **Multiplayer, voz, anti-cheat** (29, 30, 35) por último

## Nova partida (prompt 18)
Tela `lobby_menu.gd`: presets (Fácil/Normal/Difícil/Pesadelo) + regras: população, hordas, velocidade dos zumbis, loot, fome/sede, queda de luz e de água. Regras ficam em `GameManager.rules` e são salvas no save (`rules`).

## Mapa e animações (revisão)
- Mapa: casas com varanda/cerca/chaminé/caixa de correio/arbusto e posição levemente torta; árvores (pinheiro, carvalho, seca); manchas de grama; postes; calçadas na Rua Principal; pedras; colinas no horizonte que acompanham o jogador.
- Zumbi agora usa o corpo do herói (`zombie_model.gd`): pele doentia, cabeça torta, corcunda, perna ruim, braços esticados, rastejar. Troca fácil por modelo Mixamo depois.
- Herói: golpe de arma branca com arco por IK, agachar com joelhos dobrados (IK de pernas), amortecimento no pouso.

## Janelas, gerador e geladeira
- Janelas reais nas casas (vidro / quebrada / barricada): quebrar, passar, barricar (martelo + 2 tábuas + 3 pregos), desmontar. Zumbis perseguindo atravessam janelas quebradas.
- Gerador no quintal (~14% das casas): liga com combustível (galão = 10 min), acende luzes próximas e faz barulho.
- Geladeira nas casas: comida fresca; sem energia (rede ou gerador) vira "Comida estragada".

## Áudio v2
- Sons novos (sintetizados): porta abrindo/fechando/arrombada, madeira quebrando, vidro, martelo, golpe em carne, rosnado de zumbi, mordida, comer, beber, curativo, pulo/aterrissagem, vasculhar caixas, batida e partida do carro.
- Ambiente: pássaros de dia, grilos + coruja + cachorro distante à noite (somem na chuva e dentro de casa).
- Gerador e fogueira têm som em loop posicional.
- Ainda sintético e não ouvido por mim: ajustar volumes conforme o feedback no celular.

## Animação de zumbi v2 (por código)
- Cada zumbi tem variações próprias: perna que manca (lado varia), braço murcho em 1/3, alcance e inclinação diferentes.
- Passada com arrancos, tremida seca de cabeça, balanço parado, gemido com cabeça para trás.
- Braços caídos quando distraído e esticados quando percebe o jogador (`alert`).
- Morte de costas ou de cara no chão.
- Falta: animações reais (Mixamo) para andar/correr/atacar do jogador e zumbis.

## Cozinhar e animação do jogador v2
- Fogueira acesa a menos de 3,5 m habilita receitas sem panela/isqueiro (batata, milho, maçã, feijão e sopa enlatados aquecidos).
- Jogador: comer/beber levam a mão à boca (beber inclina a cabeça), curativo no antebraço, recarga com mão esquerda indo ao cinto, coice nas mãos ao atirar, golpe corpo a corpo alterna entre de cima e lateral.
- Falta: animações reais (Mixamo) para andar/correr/atacar; mãos com dedos.

## Tipos de zumbi
- Comum (75%), Corredor (16%: 1,5x velocidade, 60 de vida) e Brutamontes (9%: 0,8x velocidade, 1,7x dano, 230 de vida, maior).

## Temperatura (prompt 21)
- `GameManager.ambient_temp`: 8 °C de madrugada a 26 °C à tarde, chuva/neblina esfriam, e a cada dia de jogo esfria 0,2 °C (até -8) — o outono avança.
- Jogador: temperatura sentida considera abrigo/interior, roupa molhada, correr, e fogueira acesa a até 5 m. O corpo esquenta/esfria devagar (`warmth` -1..+1).
- Frio: tremor do personagem, regeneração de stamina menor, fome maior; abaixo de -0,85 perde vida. Calor: mais sede; acima de 0,9 insolação.
- Moodles Frio/Congelando/Calor/Insolação/Nervoso/Pânico e temperatura no relógio.
- Roupas: moletom (+4 °C), jaqueta (+6), casaco (+10), gorro, luvas, botas, capa de chuva (molha 75% menos). Vestir/tirar no inventário (um item por espaço); salvas no save. Aparecem em quartos, garagens, fazendas.
- Falta: a roupa aparecer no corpo do personagem.

## Sono e energia
- `energy` (100 = descansado) cai em ~1,5 dia acordado; abaixo de 30 aparecem "Sonolento" e as pálpebras pesadas; abaixo de 12 "Exausto de sono"; em 0 o personagem desmaia.
- Dormir: cama nas casas (restaura 100%) ou saco de dormir no inventário (60%, ao relento faz frio). O relógio do jogo corre 20x; fome/sede caem pela metade.
- Acorda com: zumbi a menos de 9 m (ou perseguindo a menos de 30 m), dano, barulho alto perto, frio forte, ação/movimento, ou energia cheia.
- Café (+25) e energético (+40) devolvem energia (cozinha, posto, polícia).

## Comida estragando
- Cada pilha na mochila guarda a idade (`born`, horas de jogo); perecíveis viram "Comida estragada" (comer causa 7 de dano) ao passar da validade. Detalhe do item mostra Fresco / Começando a passar / Quase estragando.

## Mapa e bússola
- Item "Mapa da região" (quartos, garagens, postos, polícia): abre o mapa com estradas, comércio, fazendas e sua posição/direção; norte para cima, zoom 1x/2x/4x, arrastar para mover, botão EU centraliza.
- Áreas visitadas (raio ~60 m, células de 25 m) ficam mais claras e são salvas no save (`explored`).
- Bússola (N/NE/L/SE/S/SO/O/NO + graus) sempre visível sob o relógio, sem precisar do mapa.
