# Batutelli Mobile

Caixa de ritmo autônoma para iPhone, derivada do **Batutelli** VST3/AU da 294
Records. SwiftUI + AVAudioEngine, sem nenhuma dependência externa.

<img src="Batutelli/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" width="110" align="right" alt="Ícone do Batutelli Mobile">

As mesmas 10 tracks do plugin — `BD1` `BD2` `SD` `CP` `CH` `OH` `TT` `RS` `PC`
`LP` —, a mesma paleta, e o mesmo painel de sorteio: **ALEATORIO**, **GERAR**,
**EVOLUIR**.

**Duas diferenças de conceito em relação ao plugin**, ambas por causa do
celular:

- **A origem dos sons.** No VST cada linha recebe um arquivo arrastado do
  Finder. Aqui o kit já vem embutido: 5 sons por track, todos carregados na
  memória quando o app abre. Escolher é tocar numa pílula.
- **A track LP.** No plugin ela toca um loop. Aqui o kit é todo de disparo
  único, então ela virou a track de **textura** — vinil, reverso, subida,
  ruído, impacto. Não é um loop sincronizado ao andamento.

## Como ela é

<p>
<img src="docs/previa.png" width="270" alt="Aba TRACK">
<img src="docs/previa-sorteio.png" width="270" alt="Aba SORTEIO">
</p>

**As duas imagens são simulação, não screenshot do app compilado.** São
desenhadas por `Tools/render_previa.py`, que lê a paleta de `UI/Tema.swift`, as
tracks e os sons de `Model/CatalogoGerado.swift`, as medidas das views, e
alimenta a grade com um padrão saído do gerador de verdade. Servem para
conferir composição e legibilidade — não provam nada sobre compilar.

```
python3 Tools/render_previa.py [semente] [track|sorteio]
```

Sai um `.png` e o `.html` que o gerou, lado a lado em `docs/`. O HTML é
autocontido — sem script, sem fonte externa, sem imagem — então abre direto no
navegador e dá para inspecionar elemento por elemento.

## Como compilar

```
git clone https://github.com/luksgodoy/imediatelli.git Batutelli
cd Batutelli && git checkout claude/iphone-app-creation-ugzyih
open Batutelli.xcodeproj
```

Selecione um simulador ou o seu iPhone e rode (⌘R). Não há pacote a resolver,
nem CocoaPods, nem Swift Package Manager. Para rodar no aparelho, defina o seu
time em **Signing & Capabilities**.

**Requer Xcode 16 ou mais novo** — o projeto usa grupo sincronizado com o
sistema de arquivos, que versões anteriores não abrem.

Passo a passo completo, incluindo assinatura e como mandar o erro de volta:
[`docs/COMO-COMPILAR.md`](docs/COMO-COMPILAR.md).

- Alvo mínimo: **iOS 17.0** · Bundle ID: `com.lucas.batutelli`
- Retrato, tema escuro fixo

## O sorteio

É a parte central. Os três botões têm a mesma semântica do VST:

| | |
|---|---|
| **ALEATORIO** | Caracter novo. Sorteia os parâmetros, o kit e as **quatro** variações — A é o padrão base, B, C e D são evoluções sucessivas dele, então ENCADEAR já sai valendo como uma frase de quatro compassos. |
| **GERAR** | Mesmo caracter, outro padrão. Muda a frase, mantém o clima. |
| **EVOLUIR** | O groove anda, o esqueleto fica. É o botão de ficar apertando enquanto toca. |

Sortear é fácil; sortear e sair groove é que não é. Três decisões fazem a
diferença, e estão comentadas em `Model/GeradorDePadroes.swift`:

1. **Cada track tem um papel** — um peso por passo dizendo onde aquele
   instrumento cai naturalmente. Bumbo pesa no 1 e no 9, caixa no 5 e no 13,
   chimbal nas colcheias.
2. **O sorteio é sem reposição, com quantidade alvo.** Em vez de jogar uma
   moeda por passo, cada track recebe um número de batidas distribuídas
   proporcionalmente ao peso. É o que faz DENSIDADE querer dizer alguma coisa.
3. **CAOS achata os pesos** em vez de somar ruído, levando o perfil do papel
   até o uniforme de forma contínua — e todo o meio do caminho é utilizável.

Parâmetros do caracter (aba SORTEIO): DENSIDADE, CAOS, RND VEL, SUB-BATIDA,
ACENTO, EVOLUÇÃO, SWING, DRIFT e o modelo de groove (RETO, SUAVE, FIRME,
MINIMAL). **Só o SWING muda o que já está tocando** — os outros ficam gravados
no padrão e valem no próximo sorteio.

## O resto

| | |
|---|---|
| **Sequenciador** | 10 tracks × 16 passos, 4 variações (A/B/C/D), ENCADEAR, 40–240 BPM |
| **Passo** | velocidade em quatro níveis e sub-batidas de 1 a 4 (o *ratchet*) |
| **Grade** | toque percorre a velocidade · toque longo percorre as sub-batidas · arrastar pinta |
| **Por track** | 5 sons, nível, panorama, afinação (±12 st), mudo, solo |
| **Extras** | andamento por arrasto ou batida (TAP), medidor de pico, corte de chimbal, micro-timing |

O estado é salvo sozinho: fechar e reabrir devolve as quatro variações, o kit e
os ajustes exatamente como estavam.

## As amostras

As 50 amostras **não vêm de biblioteca de terceiros** — são sintetizadas por
DSP em `Tools/gerar_samples.py`, a partir de osciladores, ruído e filtros. Não
há questão de licença em nada do que o app toca.

| Track | | Sons |
|---|---|---|
| `BD1` | BUMBO 1 | Redondo, Seco, Sub, Estalado, Vintage |
| `BD2` | BUMBO 2 | Curto, Fantasma, Distorcido, Alto, Clique |
| `SD` | CAIXA | Clássica, Aguda, Gorda, Rimshot, Lo-Fi |
| `CP` | PALMA | Simples, Dupla, Larga, Seca, Ambiente |
| `CH` | CHIMBAL FECH | Curto, Apertado, Metálico, Suave, Sujo |
| `OH` | CHIMBAL ABER | Longo, Médio, Brilhante, Escuro, Meio |
| `TT` | TOM | Grave, Médio, Agudo, Surdo, Sintético |
| `RS` | ARO | Rimshot, Clave, Bloco, Cruzado, Metal |
| `PC` | PERCUSSAO | Cowbell, Agogô, Chocalho, Conga, Tamborim |
| `LP` | TEXTURA | Vinil, Reverso, Subida, Ruído, Impacto |

Para mexer no som de alguma, edite a tabela `FAIXAS` no script e rode:

```
python3 Tools/gerar_samples.py     # regrava os .wav e o CatalogoGerado.swift
python3 Tools/gerar_icone.py       # regrava o ícone
```

O catálogo Swift sai da mesma tabela que grava os arquivos, então nome de
arquivo e entrada de catálogo não têm como divergir.

## Estrutura

```
Batutelli/
├── App/        ponto de entrada
├── Audio/      EstadoCompartilhado, BancoDeSamples, MotorDeAudio
├── Model/      catálogo, Padrao, GeradorDePadroes, ModeloDoApp
├── UI/         tema, grade, transporte, painel aleatório, sorteio, kit
└── Samples/    as 50 amostras (.wav, 16 bits, 44,1 kHz, mono)
Tools/          geradores e testes que rodam fora do Xcode
```

O projeto usa **grupo sincronizado com o sistema de arquivos** (Xcode 16+):
adicionar um arquivo à pasta já o coloca no target, sem editar o `.pbxproj`.

## Arquitetura de áudio

O sequenciador é contado em amostras dentro do callback de render de um
`AVAudioSourceNode`, não por `Timer` — é o que dá precisão de amostra ao
andamento. Dentro do render não há alocação de memória, lock, ARC nem chamada
Objective-C: as amostras estão residentes em RAM, as vozes vivem num bloco
fixo, e as quatro variações inteiras ficam em memória crua para que ENCADEAR
troque de variação na virada do compasso sem a interface participar.

As ressalvas honestas dessa escolha estão comentadas em
`Audio/EstadoCompartilhado.swift`.

## Testes

O ambiente em que o app foi escrito não tem macOS nem Xcode, então a lógica
sensível foi portada para Python e **executada de verdade**:

```
python3 Tools/testar_sequenciador.py   # relógio, swing, desvio, terminação
python3 Tools/testar_gerador.py        # estatística de 400 sorteios por caso
python3 Tools/testar_mixagem.py        # pico do barramento com os WAVs reais
python3 Tools/conferir_chamadas.py     # rótulos e aridade das chamadas Swift
```

`conferir_chamadas.py` não é um compilador e não tenta ser. Ele confere as 296
chamadas a tipos do próprio projeto contra as declarações — rótulo, ordem e
obrigatoriedade dos argumentos, que é onde Swift escrito à mão costuma quebrar.
Tipo de argumento, SwiftUI, AVFoundation, inferência e result builders ficam de
fora: só o Xcode responde por eles.

O que eles já pegaram:

- **Andamento adiantava.** O passo sobrescrevia a sobra fracionária de amostra
  em vez de acumulá-la: 5,0 ms em 5 min a 174 BPM. Somando, caiu para 0,019 ms.
- **A caixa saía do contratempo em um terço dos sorteios.** O sorteio
  proporcional ao peso diluía a razão 1,00 : 0,12 do papel entre quinze
  concorrentes. Um expoente de nitidez resolveu — de 1,33 para 1,99 batidas
  nos passos 5 e 13, de 2 possíveis.
- **EVOLUIR comia o esqueleto** em 18 de 400 evoluções: o resolvedor de choque
  de chimbal desligava sempre o fechado, mesmo quando ele era esqueleto e o
  aberto não. Com limiar de esqueleto por papel, ficou 400 de 400.
- **A evolução inflava sem parar** — 26 → 80 batidas em 200 evoluções, porque
  acrescentar tinha mais chance que tirar. Comparando com o alvo da DENSIDADE,
  200 evoluções agora terminam com a mesma quantidade de batidas.
- **O barramento estourava.** As 10 tracks no mesmo passo chegam a +7,8 dBFS.
  Daí o limitador de joelho suave, que segura o pior caso em −0,00 dBFS
  mexendo em 0,3% das amostras do material normal.

Estes testes cobrem a lógica, não o build.

**Compilação confirmada** em 28/07/2026: Xcode 26.6 (build 17F113), macOS 26.5,
MacBook Air. `BUILD SUCCEEDED` na primeira tentativa, sem nenhum erro:

```
xcodebuild -scheme Batutelli -destination 'generic/platform=iOS' \
  -configuration Debug CODE_SIGNING_ALLOWED=NO build
```

O que ainda **não** foi verificado é o comportamento em execução — se o áudio
sai como pretendido, se o andamento se mantém, se há estalo. Compilar responde
por tipos, não por som.

---

## Também neste repositório: Órbita 294

<img src="docs/pinball-jogo.png" width="200" align="right" alt="Órbita 294">

Um pinball de mesa única, para tocar no celular com os dois polegares. HTML
puro, arquivo único, sem dependência nenhuma —
[`docs/orbita294.html`](docs/orbita294.html) abre e joga.

A física fica num `.js` sem DOM justamente para poder rodar no Node e ser
medida: num pinball o que quebra não é a compilação, é a bola atravessar a
parede ou morar num canto. `Tools/testar_pinball.js` joga partidas inteiras com
um jogador simulado e mede o resultado — foi ele quem achou a portinhola que
virava prateleira (92% do tempo de jogo parado no mesmo ponto) e o arco que
teleportava a bola para fora da calha do lançador.

O passo a passo, os números e o que cada medição achou estão em
[`Pinball/LEIAME.md`](Pinball/LEIAME.md).
