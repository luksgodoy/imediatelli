# GrooveGary Mobile

Sampler e caixa de ritmo autônomo para iPhone, no padrão 294 Records.
SwiftUI + AVAudioEngine, sem nenhuma dependência externa.

<img src="GrooveGaryMobile/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" width="120" align="right" alt="Ícone do GrooveGary Mobile">

**A diferença em relação ao GrooveGary de desktop está na origem dos sons.**
No VST, cada faixa aponta para um arquivo que o usuário abre. Aqui o kit já
vem embutido: são 8 faixas com 5 sons cada, todos carregados na memória
quando o app abre. Escolher um som é tocar numa pílula — não existe seletor
de arquivo, e a troca é instantânea porque já está tudo em RAM.

## Como compilar

```
open GrooveGaryMobile.xcodeproj
```

Selecione um simulador ou o seu iPhone e rode (⌘R). Não há pacote a resolver,
nem CocoaPods, nem Swift Package Manager.

Para rodar no aparelho, defina o seu time em **Signing & Capabilities** — o
projeto vem com assinatura automática e sem time preenchido.

- Alvo mínimo: **iOS 17.0**
- Bundle ID: `com.lucas.groovegarymobile`
- Orientação: retrato, tema escuro fixo

## O que o app faz

| | |
|---|---|
| **Sequenciador** | 8 faixas × 16 passos, 40–240 BPM, swing até 60% |
| **Sons** | 5 por faixa, pré-carregados; toque para escolher e ouvir |
| **Por faixa** | volume, panorama, afinação (±12 semitons), mudo, solo |
| **Passos** | toque percorre desligado → ligado → acentuado; arrastar pinta vários |
| **Padrões** | Casa, Hip-Hop, Trap, Rock, Quebrado e Vazio |
| **Extras** | andamento por arrasto ou batida (TAP), medidor de pico, corte de chimbal |

O estado é salvo sozinho: fechar e reabrir devolve o padrão, o kit e os
ajustes exatamente como estavam.

## As amostras

As 40 amostras **não vêm de biblioteca de terceiros** — são sintetizadas por
DSP em `Tools/gerar_samples.py`, a partir de osciladores, ruído e filtros. Não
há questão de licença em nada do que o app toca.

| Faixa | Sons |
|---|---|
| Bumbo | Redondo, Seco, Sub, Estalado, Vintage |
| Caixa | Clássica, Aguda, Gorda, Rimshot, Lo-Fi |
| Chimbal Fechado | Curto, Apertado, Metálico, Suave, Sujo |
| Chimbal Aberto | Longo, Médio, Brilhante, Escuro, Meio Aberto |
| Palma | Simples, Dupla, Larga, Seca, Ambiente |
| Tom | Grave, Médio, Agudo, Surdo, Sintético |
| Percussão | Cowbell, Clave, Rim, Shaker, Bloco |
| Prato | Crash, Ride, Splash, China, Reverso |

Para mexer no som de alguma delas, edite a tabela `FAIXAS` no script e rode:

```
python3 Tools/gerar_samples.py     # regrava os .wav e o CatalogoGerado.swift
python3 Tools/gerar_icone.py       # regrava o ícone
```

O catálogo Swift é gerado pela mesma tabela que grava os arquivos, então nome
de arquivo e entrada de catálogo não têm como divergir.

## Estrutura

```
GrooveGaryMobile/
├── App/        ponto de entrada
├── Audio/      EstadoCompartilhado, BancoDeSamples, MotorDeAudio
├── Model/      catálogo, presets e o modelo observado pela interface
├── UI/         tema, grade de passos, transporte, painel da faixa, kit
└── Samples/    as 40 amostras (.wav, 16 bits, 44,1 kHz, mono)
Tools/          geradores e testes que rodam fora do Xcode
```

O projeto usa **grupo sincronizado com o sistema de arquivos** (Xcode 16+):
adicionar um arquivo à pasta já o coloca no target, sem editar o `.pbxproj`.

## Arquitetura de áudio

O sequenciador é contado em amostras dentro do callback de render de um
`AVAudioSourceNode`, não por `Timer` — é o que dá precisão de amostra ao
andamento. Dentro do render não há alocação de memória, lock, ARC nem chamada
Objective-C: todas as amostras estão residentes em RAM, as vozes vivem num
bloco fixo e o estado da interface chega por memória crua. Os detalhes e as
ressalvas honestas dessa escolha estão comentados em
`Audio/EstadoCompartilhado.swift`.

## Testes

Como o ambiente em que o app foi escrito não tem macOS nem Xcode, a lógica
sensível foi portada para Python e **executada de verdade**:

```
python3 Tools/testar_sequenciador.py   # relógio, swing, desvio, terminação
python3 Tools/testar_mixagem.py        # pico do barramento com os WAVs reais
```

O que eles já pegaram:

- O passo sobrescrevia a sobra fracionária em vez de acumulá-la, o que dava
  **5,0 ms de adiantamento** em 5 minutos a 174 BPM. Com o acúmulo, caiu para
  0,019 ms — 258× melhor.
- As 8 faixas acentuadas no mesmo passo chegavam a **+4,8 dBFS**, ou seja,
  corte a faca. Daí o limitador de joelho suave na saída, que segura o pior
  caso em −0,01 dBFS mexendo em menos de 1% das amostras do material normal.

Estes testes cobrem a lógica, não o build: **o projeto ainda não foi compilado
no Xcode.** É o primeiro passo ao abrir no Mac.
