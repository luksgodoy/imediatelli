# Como compilar o Batutelli Mobile

O app foi escrito num ambiente Linux, sem Xcode. A primeira compilação no Mac
foi feita em **28/07/2026** e passou limpa: Xcode 26.6, macOS 26.5,
`BUILD SUCCEEDED` sem nenhum erro.

Este documento é o passo a passo para repetir, e o que mandar de volta se der
erro.

## Atalho: compilar sem simulador e sem assinatura

O Xcode 26 não vem com runtime de simulador — são vários GB de download
separado. Para só conferir se compila, dá para pular isso:

```bash
cd ~/Desktop/Batutelli
xcodebuild -scheme Batutelli -destination 'generic/platform=iOS' \
  -configuration Debug CODE_SIGNING_ALLOWED=NO build 2>&1 | tee /tmp/build.log | tail -30
grep -E "error:|warning:" /tmp/build.log | head -40
```

Isso compila para iPhone de verdade, sem runtime de simulador e sem conta
Apple. É o caminho mais curto para arrancar os erros do compilador.

## O que você precisa

- **Xcode 16 ou mais novo.** O projeto usa grupo sincronizado com o sistema de
  arquivos (`objectVersion = 77`), que o Xcode 15 não abre. Se o seu for mais
  antigo, veja "Se o Xcode não abrir o projeto" no fim.
- macOS compatível com esse Xcode.
- Para rodar no aparelho: um Apple ID (o gratuito serve para testar; a conta
  paga só é necessária para publicar).

## 1. Trazer o código

No Terminal:

```bash
cd ~/Desktop
git clone https://github.com/luksgodoy/imediatelli.git Batutelli
cd Batutelli
git checkout claude/iphone-app-creation-ugzyih
```

Se já tiver clonado antes, é só atualizar:

```bash
cd ~/Desktop/Batutelli
git fetch origin
git checkout claude/iphone-app-creation-ugzyih
git pull origin claude/iphone-app-creation-ugzyih
```

## 2. Abrir

```bash
open Batutelli.xcodeproj
```

Na primeira abertura o Xcode indexa o projeto — espere a barra de progresso
parar antes de compilar, senão ele reclama de coisa que já existe.

## 3. Compilar no simulador (mais rápido, sem assinatura)

No topo da janela, ao lado do nome **Batutelli**, escolha um simulador de
iPhone. Depois **⌘R**.

O simulador não precisa de conta nem de assinatura. É por onde começar.

## 4. Compilar no seu iPhone

1. Ligue o iPhone no Mac pelo cabo e confie no computador.
2. No Xcode: **Batutelli** (o alvo, na barra lateral) → aba **Signing &
   Capabilities**.
3. Marque **Automatically manage signing**.
4. Em **Team**, escolha o seu Apple ID. Se não aparecer nenhum:
   **Xcode → Settings → Accounts → +** e entre com o Apple ID.
5. O **Bundle Identifier** está como `com.lucas.batutelli`. Com conta gratuita
   o Xcode pode reclamar que já existe; troque para algo seu, por exemplo
   `com.seunome.batutelli`.
6. Escolha o iPhone no topo da janela e **⌘R**.
7. Na primeira vez o iPhone bloqueia o app. No aparelho:
   **Ajustes → Geral → VPN e Gerenciamento de Dispositivo** → seu Apple ID →
   **Confiar**.

Com conta gratuita o app expira em 7 dias e precisa ser reinstalado pelo Xcode.

## 5. Se der erro — como me mandar

O jeito mais útil é compilar pelo Terminal, porque a saída é texto que dá para
copiar inteiro:

```bash
cd ~/Desktop/Batutelli
xcodebuild -scheme Batutelli -sdk iphonesimulator -configuration Debug build 2>&1 | tail -80
```

Copie tudo o que aparecer e me mande. Se preferir pelo Xcode: **⌘9** (Report
Navigator) → o build mais recente → botão de expandir os logs.

**Me mande o texto do erro, não só "deu erro".** Uma mensagem do compilador diz
o arquivo, a linha e a razão; com isso eu corrijo na hora. Um print da tela
serve, mas texto é melhor porque posso buscar dentro dele.

Como é a primeira compilação, é esperado que apareça alguma coisa —
principalmente em SwiftUI e AVFoundation, que são justamente as partes que eu
não consegui verificar de nenhuma forma no ambiente Linux.

## Se o Xcode não abrir o projeto

Sintoma: mensagem dizendo que o projeto foi criado numa versão mais nova, ou o
projeto abre sem nenhum arquivo dentro.

Causa: `objectVersion = 77` e `PBXFileSystemSynchronizedRootGroup`, ambos do
Xcode 16.

Duas saídas:

1. Atualizar o Xcode (grátis, pela App Store).
2. Me avisar. Eu converto o projeto para o formato antigo, listando os 68
   arquivos um a um no `.pbxproj`. Funciona, só é mais verboso.

## Depois que compilar

Rode uma vez e me diga o que aconteceu no som, que é o que nenhum teste daqui
alcança:

- O **ALEATORIO** produz groove ou barulho?
- O andamento fica firme, sem oscilar?
- Tem estalo ao trocar de som ou ao apertar EVOLUIR tocando?
- O chimbal fechado corta o aberto?
- As sub-batidas (as listras na grade) soam como ornamento ou atropelam?
