# Contexto: "GrooveGary Mobile" (app iPhone autônomo, derivado do sampler GrooveGary)

> Cole este documento num chat novo para continuar de onde parou.
> Estilo: português, respostas diretas, passo a passo.

## O que é

App de iPhone autônomo (SwiftUI + AVAudioEngine, sem JUCE), versão mobile do
sampler GrooveGary de desktop. Versão atual: **1.0**, ainda não compilada.

A mudança de conceito pedida: **o usuário não carrega mais um arquivo por
faixa**. O kit vem embutido — 8 faixas × 5 sons, todos residentes em memória —
e escolher é tocar numa pílula.

## Como este projeto nasceu (importante)

O pedido original foi "procure no meu chat anterior do Mac o VST GrooveGary e
construa uma versão mobile". **Esse código nunca chegou aqui**: as sessões do
Claude Code ficam gravadas na máquina onde rodaram, e esta rodou num container
Linux separado. O repositório `luksgodoy/imediatelli` estava vazio (nenhum
commit, nenhuma branch) e não existe repositório `GrooveGary` na conta.

Então **nada aqui foi portado do GrooveGary de desktop** — o app foi escrito do
zero a partir da descrição do pedido e das convenções da 294 Records. As faixas,
o número de passos, os parâmetros e o layout são escolhas minhas, não do VST
original.

**Ao retomar com o código do GrooveGary em mãos**, a primeira coisa a fazer é
comparar: nomes e quantidade de faixas, parâmetros por faixa, comprimento do
padrão, e se o DSP do desktop tem algo que aqui não tem.

## Conceito visual

Paleta dos plugins de desktop: fundo `#14141f`, painel `#1c1c2b`, lime
`#e2ff6b`, mint `#00ffc3`. Tema escuro fixo (não segue o modo do sistema),
retrato apenas, UI toda em português.

Ícone: a própria grade do sequenciador, 4×4, gerado por script.

## Arquitetura

### `Audio/EstadoCompartilhado.swift`
Ponte entre a interface e a thread de áudio. Todo estado — vetores por faixa e
escalares — mora em memória crua alocada uma vez, com campos de 32 bits
alinhados. A UI escreve por propriedades calculadas; o motor guarda os
ponteiros e lê direto.

Os escalares (BPM, swing, volume geral, pico, tocando, passo atual) ficam em
memória crua **de propósito**: como propriedades armazenadas da classe, cada
leitura no render seria acesso a uma referência, que o compilador pode cercar
de retain/release.

Ressalva registrada no próprio arquivo: perante o modelo de memória formal do
Swift isto é uma corrida de dados, ainda que leitura rasgada seja impossível em
arm64 com 32 bits alinhados. A troca correta seria `Atomic` (módulo
Synchronization, iOS 18+) se o alvo mínimo subir.

### `Audio/BancoDeSamples.swift`
Carrega as 40 amostras do bundle na abertura, para `UnsafeMutablePointer<Float>`
mono. Falha de leitura não derruba o app: vira amostra de comprimento zero e
entra em `falhas`, que a tela mostra — senão um `.wav` fora do target viraria
uma faixa misteriosamente muda.

### `Audio/MotorDeAudio.swift`
Sequenciador e mixagem dentro do render de um `AVAudioSourceNode`. Sem
alocação, lock, ARC ou Objective-C no render — daí as cópias dos ponteiros e as
contagens como `let` de instância (uma `static let` custaria checagem de
inicialização preguiçosa a cada acesso).

24 vozes, interpolação linear, lei de potência constante no panorama, grupos de
corte (chimbal fechado mata o aberto) com rampa de 6 ms para não estalar.

Trata interrupção (ligação) e troca de rota, reabrindo a engine se a taxa mudar.

**Bugs corrigidos, com a causa raiz:**

1. *Andamento adiantava.* `avancarPasso` fazia `amostrasRestantes = duracao`.
   Como o bloco é cortado em números inteiros de quadros, cada passo sobrava uma
   fração de amostra que era jogada fora. Medido: 5,0 ms de adiantamento em
   5 min a 174 BPM. Corrigido com `+=`, que carrega a sobra para o passo
   seguinte — caiu para 0,019 ms.

2. *Barramento estourava.* As 8 faixas acentuadas no mesmo passo chegavam a
   +4,8 dBFS, cortando a faca. Corrigido com limitador de joelho suave
   (`limitar`, limiar 0,7): transparente abaixo de −3,1 dBFS, assintótico em
   1,0 acima. Pior caso passou a −0,01 dBFS, mexendo em <1% das amostras do
   material normal.

3. *Reabertura vazava nó.* Troca de rota chamava `iniciar()` de novo sem soltar
   o `AVAudioSourceNode` anterior, acumulando fontes mudas. Agora faz `detach`
   antes. E `registrarObservadores` ganhou guarda — sem ela, cada reabertura
   somava um observador e o handler de interrupção rodava várias vezes.

4. *Taxa da placa.* As amostras são 44,1 kHz e o iPhone roda a 48 kHz. Em vez de
   reamostrar na carga, a razão entra no incremento da voz e a interpolação
   resolve. Como o passo fica <1, é interpolação e não decimação: não gera
   aliasing.

### `Model/CatalogoDeSamples.swift` + `CatalogoGerado.swift`
Tipos do catálogo, e as entradas geradas por `Tools/gerar_samples.py` junto com
os `.wav` — mesma tabela, então nome de arquivo e catálogo não divergem.
`CatalogoGerado.swift` **não deve ser editado à mão**.

Volumes iniciais por faixa compensam a normalização em pico: o bumbo mede RMS
~0,34 e o chimbal ~0,08, então sem compensar o kit abriria desequilibrado.

### `Model/ModeloDoApp.swift`
Espelho publicado do estado, observado pela interface. Toda escrita passa por
aqui e vai para a memória crua. Cursor da grade lido a 60 Hz por `Timer` (o
`Timer` desenha onde o sequenciador está, não serve de relógio dele).
Persistência em `UserDefaults`, adiada meio segundo e reagendada a cada mudança.

`avisos` precisou ser `@Published`, não calculado: o erro do motor só aparece
depois de `iniciar()` e nada notificaria a interface a tempo.

### `UI/`
- `Tema.swift` — paleta e métricas.
- `GradeDePassos.swift` — 8×16. Toque percorre desligado→ligado→acentuado (o
  acento no mesmo alvo evita gesto escondido); arrastar pinta. A coluna de nomes
  fica **fora** da área do gesto: dentro dela o `DragGesture(minimumDistance: 0)`
  engolia os toques nos botões. A linha se ajusta à altura da tela em vez de
  rolar — uma `ScrollView` disputaria o toque com o gesto de pintar.
- `BarraDeTransporte.swift` — play/stop, BPM por arrasto, TAP, swing, volume,
  medidor, menu de padrões.
- `PainelDaFaixa.swift` — os 5 sons da faixa selecionada, volume, panorama,
  afinação em semitons, mudo/solo, limpar, botão KIT.
- `SeletorDeKit.swift` — as 40 amostras numa folha só.

### `Tools/`
- `gerar_samples.py` — sintetiza as 40 amostras e escreve o catálogo Swift.
- `gerar_icone.py` — desenha o ícone 1024² (PNG escrito na mão, sem PIL).
- `testar_sequenciador.py` — porta o relógio para Python e o executa.
- `testar_mixagem.py` — mede o pico do barramento com os WAVs reais.

## Estado atual

- Amostras conferidas por medição: 40 arquivos, picos em −1 dBFS, sem offset DC,
  sem estouro, centroide espectral coerente com cada família (bumbos 149–932 Hz,
  caixas 5–6,6 kHz, chimbais 11–13,6 kHz, toms 156–372 Hz).
- `testar_sequenciador.py`: todos passam.
- `testar_mixagem.py`: todos passam, maior pico −0,01 dBFS.
- Referências cruzadas do Swift auditadas por script (foi assim que apareceu um
  `PadroesPreset` que não existia — o tipo se chama `PadraoPreset`).
- **O projeto NÃO foi compilado.** Não há Xcode nem Swift neste ambiente. Os
  testes cobrem lógica, não compilação.

## Próximos passos

1. **Compilar no Mac** e me mandar os erros. É o passo que falta.
2. Comparar com o GrooveGary de desktop (ver "Como este projeto nasceu").
3. Ideias deferidas: mais de um padrão encadeado (song mode), gravação em modo
   pad, exportar o loop em `.wav`, comprimento de padrão variável (12, 24, 32
   passos), sincronia por Ableton Link.

## Como retomar

Diga o que quer mudar e mande, se tiver, o erro do Xcode em texto ou print. Se
for para aproximar do VST original, mande junto o `CONTEXTO-GrooveGary.md` ou o
`PluginProcessor.cpp/.h` do desktop.
