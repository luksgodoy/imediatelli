# Contexto: "Batutelli Mobile" (app iPhone autônomo, derivado do Batutelli VST3/AU)

> Cole este documento num chat novo para continuar de onde parou.
> Estilo: português, respostas diretas, passo a passo.

## O que é

App de iPhone autônomo (SwiftUI + AVAudioEngine, sem JUCE), versão mobile da
caixa de ritmo Batutelli. Versão atual: **1.0**, compilando limpo, ainda não
executada.

## De onde vieram as informações

A primeira versão deste app foi escrita **sem** o código do plugin — o pedido
mencionava um chat anterior no Mac, que não é acessível de outro ambiente, e o
repositório estava vazio. Depois o usuário anexou o `GrooveGary1.0.0.dmg` e uma
captura de tela do plugin, e o app foi realinhado a partir deles.

O que saiu de cada fonte:

- **Da captura**: as 10 tracks, a paleta (amostrada pixel a pixel), a
  disposição da tela, os nomes dos parâmetros e os botões do painel.
- **Do DMG**: o leia-me com a semântica dos três botões de sorteio, e as
  strings do binário VST3, com os identificadores internos dos parâmetros.

O DMG é UDIF/zlib → APFS → xar (`.pkg`) → cpio ODC → Mach-O. Nada disso tem
ferramenta no ambiente; os decodificadores foram escritos na hora, em Python.
Se precisar repetir, o caminho é esse.

**Ambiguidade de nome, ainda não resolvida:** o instalador se chama
`GrooveGary 1.0.0` e instala `GrooveGary.vst3`, mas a janela do plugin e toda a
UI dizem **BATUTELLI**. Parece renomeação em andamento. O app mobile adotou
**Batutelli** (bundle `com.lucas.batutelli`). Se o nome oficial for outro,
trocar é um `sed` mais o `PRODUCT_NAME`/`PRODUCT_BUNDLE_IDENTIFIER`.

## Especificação vinda do plugin

**10 tracks** (código → nome): BD1 BUMBO 1 · BD2 BUMBO 2 · SD CAIXA ·
CP PALMA · CH CHIMBAL FECH · OH CHIMBAL ABER · TT TOM · RS ARO ·
PC PERCUSSAO · LP LOOP.

**Parâmetros de sorteio** (id interno → rótulo): `densidade` · `caos` ·
`randvel` RND VEL · `ratchets` SUB-BATIDA · `evolucao` · `acento` · `swing` ·
`drift` · `master`. Modelos de groove: RETO, SUAVE, FIRME, MINIMAL.
Tempos de delay: 1/16, 1/8T, 1/8, 1/4., 1/4.

**Por track no plugin**: TUNE, TONE, ATAQUE, DECAI, PAN, NIVEL, > RVB, > DLY,
COMPR, ROTACAO, MUDO. O app mobile implementa **nível, pan e afinação**; tom,
ataque, decaimento, compressor, rotação, reverb e delay **não existem aqui**.

**Semântica dos três botões** (texto literal do leia-me do instalador):
- ALEATORIO = caracter novo (sorteia os parametros)
- GERAR = mesmo caracter, outro padrao
- EVOLUIR = o groove anda, o esqueleto fica

**Outras funções do plugin ausentes no mobile**: AUTO-EVO com os seis knobs de
reverb/delay, ENCADEAR de padrões arbitrários (aqui é A→B→C→D fixo), entrada
MIDI (36..45 tocam as tracks, 60..63 trocam a variação).

## Arquitetura

### `Audio/EstadoCompartilhado.swift`
Ponte com a thread de áudio. Todo estado — as **quatro variações inteiras** e os
escalares — em memória crua alocada uma vez, campos de 32 bits alinhados.

As quatro variações ficam residentes de propósito: encadeando, a troca acontece
na virada do compasso, e se a UI tivesse que reescrever a grade nesse instante o
primeiro passo sairia com o conteúdo da variação anterior.

Ressalva registrada no arquivo: perante o modelo de memória formal do Swift isto
é corrida de dados, ainda que leitura rasgada seja impossível em arm64 com 32
bits alinhados. A troca correta seria `Atomic` (iOS 18+).

### `Audio/MotorDeAudio.swift`
Sequenciador e mixagem no render de um `AVAudioSourceNode`. Sem alocação, lock,
ARC ou Objective-C no render. 64 vozes (10 tracks × 4 sub-batidas cabem num
passo só, mais as caudas).

Micro-timing: a voz tem um campo `atraso` em quadros. Como um deslocamento
negativo exigiria disparar antes da fronteira do passo, existe um
`deslocamentoDeReferencia` de 0,15 passo aplicado a **toda** batida — assim o
deslocamento gravado (−0,15 a +0,15) sempre resulta em atraso. Um atraso igual
em tudo é inaudível porque o app não sincroniza com nada externo.

Sub-batidas: `k` disparos espaçados de `duracao/k`, com as repetições em 68% do
ganho da primeira.

**Bugs corrigidos, com a causa raiz:**

1. *Andamento adiantava.* `avancarPasso` atribuía `amostrasRestantes` em vez de
   somar, jogando fora a fração de amostra. 5,0 ms em 5 min a 174 BPM → 0,019 ms.
2. *Barramento estourava.* 10 tracks no mesmo passo chegam a +7,8 dBFS.
   Limitador de joelho suave (`limitar`, limiar 0,7): pior caso −0,00 dBFS,
   mexendo em 0,3% das amostras do material normal.
3. *Reabertura vazava nó.* Troca de rota chamava `iniciar()` sem soltar o
   `AVAudioSourceNode` anterior; e `registrarObservadores` somava um observador
   a cada reabertura. Agora tem `detach` e guarda.
4. *Taxa da placa.* Amostras a 44,1 kHz, iPhone a 48 kHz: a razão entra no
   incremento da voz e a interpolação resolve. Passo < 1, então é interpolação,
   não decimação — sem aliasing.

### `Model/GeradorDePadroes.swift`
O coração do pedido. `Caracter` (os parâmetros), `PapelDaFaixa` (peso por passo,
batidas base, afinidade com sub-batida, humanização, limiar de esqueleto), e as
três operações.

Sorteio proporcional ao peso **sem reposição**, por Efraimidis–Spirakis
(`chave = u^(1/peso)`, pega as maiores). CAOS entra como expoente:
`peso^(nitidez · (1 − caos))`.

**Bugs corrigidos, com a causa raiz:**

1. *Caixa fora do contratempo em 1/3 dos sorteios.* Com os pesos crus, a razão
   1,00 : 0,12 do papel diluída entre quinze concorrentes era fraca demais para
   um sorteio proporcional. `nitidez = 2.6` no expoente resolveu: 1,33 → 1,99
   batidas nos passos 5 e 13 (de 2). O mesmo conserto ampliou a faixa útil do
   CAOS (entropia do bumbo de 0,84–0,97 para 0,67–0,97).
2. *EVOLUIR comia o esqueleto* (18 em 400). `evitarChoquesDeChimbal` desligava
   sempre o fechado; como o esqueleto do fechado (colcheias, limiar 0,6) coincidia
   com o do aberto (contratempos), o fechado perdia esqueleto todo cruzamento.
   Resolvido com **limiar de esqueleto por papel** — CH 0,82 fica em 1/5/9/13 e
   OH 0,70 em 3/7/11/15, disjuntos — e o choque passou a derrubar quem *não* é
   esqueleto. Ficou 400/400.
3. *Evolução inflava sem parar* — 26 → 80 batidas em 200 evoluções, porque
   acrescentar (22%) superava tirar (16%). Agora a chance sai da comparação com
   o alvo da DENSIDADE (74% / 26% / 50%): 200 evoluções terminam em 25 → 25.
4. *EVOLUIR às vezes não fazia nada* (3 em 400, padrões travados). Rede de
   segurança: se o padrão saiu idêntico, muda o peso de uma batida existente,
   com o sinal escolhido para fugir do limite de corte.

### `Model/Padrao.swift`
Valor com `velocidade` (0 = calado), `subBatidas` (1..4) e `deslocamento`
(±0,15 passo) por célula. O deslocamento é **gravado**, não calculado na hora de
tocar, para que uma frase sorteada soe igual toda volta.

### `Model/ModeloDoApp.swift`
Espelho publicado. Quatro variações; com ENCADEAR ligado quem troca é o motor e a
UI acompanha pelo relógio de 60 Hz. ALEATORIO preenche as **quatro** variações (A
base, B/C/D evoluções sucessivas) para o encadeamento já valer alguma coisa.

`avisos` precisou ser `@Published`, não calculado: o erro do motor só aparece
depois de `iniciar()`. `pronto` guarda o salvamento durante o `init`, senão
`restaurar()` capturaria `self` fraco num objeto em construção.

### `UI/`
Paleta amostrada da tela do plugin. **TOM e TEXTURA são estimativas** —
aparecem na captura só no quadradinho de 25% de opacidade, nunca numa célula
acesa. Fonte monoespaçada do sistema no lugar da fonte de pixel do plugin (não
redistribuível).

`GradeDePassos` — 10×16, altura da linha adaptativa (14 a 32 pt). Coluna de
nomes fora da área do gesto (o `DragGesture` de distância zero engolia os
botões). Sem `ScrollView` (disputaria o toque com o gesto de pintar). Toque
longo medido por tempo dentro do próprio `DragGesture`, porque um
`LongPressGesture` no mesmo alvo não convive com ele.

## Estado atual

- 50 amostras conferidas por medição: picos em −1 dBFS, sem DC, sem estouro,
  centroides coerentes (BD1 473 Hz médio, BD2 717, SD 5,7 k, CH/OH 12,6 k,
  TT 268, PC de 809 Hz a 13,5 k).
- `testar_sequenciador.py`, `testar_gerador.py`, `testar_mixagem.py`: todos passam.
- `conferir_chamadas.py`: 296 chamadas a tipos próprios conferidas contra as
  declarações, sem divergência. O conferidor foi validado ao contrário —
  injetando um rótulo trocado e um argumento obrigatório omitido, ele acusa
  os dois.
- **Compilação confirmada** em 28/07/2026, no Mac do usuário: Xcode 26.6
  (build 17F113), macOS 26.5, MacBook Air. `BUILD SUCCEEDED` na primeira
  tentativa, sem erro, com:

  ```
  xcodebuild -scheme Batutelli -destination 'generic/platform=iOS' \
    -configuration Debug CODE_SIGNING_ALLOWED=NO build
  ```

  Esse destino compila para iPhone real sem exigir runtime de simulador nem
  conta Apple — é o caminho mais curto para arrancar os erros do compilador.

  Nada disso foi compilado no ambiente Linux onde o app foi escrito: lá não há
  Xcode, e o toolchain do Swift para Linux não é alcançável (`download.swift.org`
  barrado pelo proxy, ausente nos repositórios do Ubuntu, sem binário Linux nas
  releases do GitHub). Mesmo com toolchain, SwiftUI e AVFoundation não existem
  fora do SDK da Apple.

- **O app ainda NÃO foi executado.** Compilar responde por tipos, não por som:
  o comportamento do sequenciador, do sorteio e do áudio segue sem confirmação.

## Próximos passos / ideias deferidas

1. **Compilar no Mac** e mandar os erros. É o passo que falta.
2. Decidir o nome oficial (Batutelli ou GrooveGary).
3. Trazer do plugin, se fizer falta: reverb e delay com o AUTO-EVO, TONE/
   ATAQUE/DECAI/COMPR por track, entrada MIDI, ENCADEAR com ordem livre.
4. Ideias próprias do mobile: exportar o loop em `.wav`, gravação em modo pad,
   comprimento de padrão variável, sincronia por Ableton Link.

## Como retomar

Diga o que quer mudar e mande, se tiver, o erro do Xcode em texto ou print.
Para aproximar mais do plugin, o mais útil agora seria o código-fonte JUCE — as
strings do binário dão os nomes dos parâmetros, mas não as faixas de valor, os
padrões de fábrica nem o DSP.
