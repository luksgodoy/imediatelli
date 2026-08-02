# Órbita 294

Pinball de mesa única, feito para tocar num iPhone com os dois polegares.
Inspirado no gênero, não copiado de nenhuma mesa: a geometria, os nomes das
missões, a escada de patentes, a arte e o som são próprios.

<p>
<img src="../docs/pinball-jogo.png" width="250" alt="Partida em curso">
<img src="../docs/pinball-jogo2.png" width="250" alt="Missão e bola extra">
</p>

**Jogar agora:** abra [`docs/orbita294.html`](../docs/orbita294.html). É um
arquivo só, 78 kB, sem servidor, sem CDN, sem fonte externa, sem imagem — todo
o som é sintetizado na hora e todo o desenho é feito no canvas.

## Comandos

| | |
|---|---|
| **Celular** | metade esquerda da tela = flipper esquerdo, metade direita = flipper direito. Na hora do lançamento, segure para carregar e solte para atirar. Sacudir o aparelho dá um tranco na mesa. |
| **Teclado** | `←` `→` flippers · `espaço` lançar · `C` `X` `V` tranco · `M` som · `P` pausa |

Não há botão desenhado na tela de propósito: no celular o polegar não acha um
botão de 40 px sem olhar, e olhar para o botão é não olhar para a bola.

## A mesa

Quatro cogumelos num ninho, dois slingshots, banco de cinco alvos que sobe o
multiplicador ao ser limpo, três rolotes `2` `9` `4` que dão bola extra, e uma
doca com raio de tração que abre missão.

**Oito missões**, cada uma com contador e prazo; a cada três cumpridas entra
multibola. **Oito patentes**, de RECRUTA a COMANDANTE.

Toda bola sai do lançador já com missão. Sem isso, metade das partidas
terminava sem que o jogador visse missão nenhuma — a doca abre 1,2 por minuto e
a partida inteira dura 48 s.

## Por que a física está num `.js` sem DOM

Porque num pinball o que quebra não é a compilação. É a bola atravessar a
parede, morar num canto, ou a mesa simplesmente não dar jogo. Nada disso
aparece lendo o código, e uma imagem desenhada também não responde.

`fisica.js` e `mesa.js` não tocam em canvas, áudio ou `window`. Rodam no Node,
e `Tools/testar_pinball.js` joga partidas inteiras com um jogador simulado e
mede o resultado.

```
node Tools/testar_pinball.js
```

Oito grupos de teste. O que eles pegaram, e que nenhuma leitura pegaria:

- **A portinhola horizontal era uma prateleira.** Como ela só existe para a
  bola que desce, a bola que voltava do campo pousava em cima e ficava. 92% do
  tempo de jogo parado em (365, 227); quatro de seis partidas mortas antes dos
  21 s. Inclinada, virou o que a peça é numa mesa de verdade: a rampa de
  retorno.
- **O arco era um semiplano, não uma casca.** Bastava a bola estar do lado de
  fora, a qualquer distância. A bola parada na calha do lançador, a 194 px do
  centro de um arco de raio 114, era teleportada para (309, 598) no primeiro
  quadro — a calha nunca chegou a ser usada.
- **O flipper varria por cima da bola.** A conta de sub-passos olhava só a
  velocidade da bola; com a bola caindo devagar dava um sub-passo por quadro, e
  nesse passo a ponta do flipper pulava 13 px, mais que o raio da bola.
- **O funil com paredes retas tinha uma concha** no pivô do flipper: 16.588
  quadros parados no mesmo ponto. Virou arco, com curvatura escolhida para
  chegar ao flipper mais raso que ele.

E o teste que existe por causa disso tudo: a mesa inteira é varrida com a bola
largada de cada ponto de uma grade de 16 px, três empurrões por ponto. Os
limiares foram calibrados injetando de volta os defeitos conhecidos — ele acusa
os três, e não acusa a bola equilibrada no alto exato de um poste, que existe
na matemática e nunca numa mesa.

## Os números da mesa saíram de medição

Nada aqui foi escolhido por parecer certo.

**Comprimento do flipper** — o que regula a dificuldade, porque define o vão do
meio, único lugar por onde a bola drena. Varrido com jogador simulado de 90 ms
de reação e 15% de erro: 46 px → 26 s de partida, 54 px → 27 s, **58 px → 35 s**,
62 px → 38 s com cauda de 103 s.

**Perícia muda o resultado**, que é o teste que importa. Sem acionar flipper
nenhum a partida dura 11 s; jogador ruim 31 s, médio 35 s, bom 46 s.

**Posição do ninho de cogumelos** — um mapa de calor da faixa `y=180..380`
mostrou que a bola sobe e desce por um corredor diagonal entre (250, 330) e
(330, 230), e que o lado esquerdo do topo é campo morto. Centrado em x=200 por
simetria, o ninho apanhava 10 pancadas por minuto; movido para cima do
corredor, 22.

**Alvos das missões** — a primeira versão pedia 12 pancadas de cogumelo em 30 s,
com a taxa medida em 9,3 por minuto, e cancelava a missão a cada bola perdida.
Resultado: 9 missões cumpridas em 58 abertas, 33 de 40 partidas terminando
ainda como RECRUTA. Uma missão que quase ninguém cumpre não é desafio, é
decoração. Recalibradas a partir das taxas medidas, a rampa hoje é 98% na
primeira missão e 43% na última.

## Arquivos

| | |
|---|---|
| `fisica.js` | vetores, peças, colisão, sub-passos. Sem DOM. |
| `mesa.js` | geometria, missões, patentes, pontuação, `Jogo`. Sem DOM. |
| `desenho.js` | canvas |
| `som.js` | Web Audio, tudo sintetizado |
| `jogo.js` | laço de passo fixo, toque, teclado, acelerômetro |
| `index.html` | versão em arquivos separados, para desenvolver |

```
node Tools/testar_pinball.js       # física e regras, no Node
node Tools/render_pinball.js       # abre num Chromium, joga sozinho, tira foto
node Tools/empacotar_pinball.js    # gera docs/orbita294.html
```

`render_pinball.js` existe porque `desenho.js`, `som.js` e `jogo.js` não rodam
fora do navegador. Ele carrega a página num Chromium sem tela, joga 50 s com a
mesma política do jogador simulado do Node, e reprova se algum evento do jogo
nunca chegar — uma peça que aparece na tela mas nunca dispara evento não tem som
nem efeito, e nenhum teste de física acusaria isso.

## O que falta

- **Portar para iPhone.** O plano é este: acertar a mesa no navegador, onde dá
  para medir, e só depois levar as constantes já validadas para o app nativo.
- Recorde salvo entre partidas.
- Rampa de verdade — hoje toda peça é parede, círculo ou arco.
