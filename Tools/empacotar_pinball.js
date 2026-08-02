//  empacotar_pinball.js — Órbita 294
//
//  Junta os cinco arquivos num HTML só, sem dependência externa nenhuma.
//  É o que permite mandar o jogo por mensagem, abrir de um pen drive ou
//  guardar na tela de início do iPhone: um arquivo, clique duplo, jogou.
//
//  O desenvolvimento continua em arquivos separados — misturar tudo num
//  arquivo para poder testar cada parte no Node seria o pior dos dois mundos.
//  Este script existe para o resultado, não para o trabalho.
//
//  Uso:
//      node Tools/empacotar_pinball.js

'use strict';

const fs = require('fs');
const path = require('path');

const RAIZ = path.join(__dirname, '..');
const ORIGEM = path.join(RAIZ, 'Pinball');
const DESTINO = path.join(RAIZ, 'docs', 'orbita294.html');

// Segunda saída: a mesma página sem o esqueleto <html>/<head>/<body>, para
// publicar como Artifact. O publicador embrulha o conteúdo no esqueleto dele,
// então mandar o documento inteiro produziria HTML aninhado.
//
// Esta saída é o que resolve, de verdade, o "abre preto e não joga" no
// iPhone: o pré-visualizador de anexos do iOS não executa JavaScript, e um
// jogo que é só JavaScript não tem como aparecer ali. Com URL, abre no Safari
// e roda.
const DESTINO_ARTIFACT = path.join(RAIZ, 'docs', 'orbita294-artifact.html');

const ARQUIVOS = ['fisica.js', 'mesa.js', 'desenho.js', 'som.js', 'jogo.js'];

function principal() {
  let html = fs.readFileSync(path.join(ORIGEM, 'index.html'), 'utf8');

  const partes = ARQUIVOS.map(function (nome) {
    const codigo = fs.readFileSync(path.join(ORIGEM, nome), 'utf8');
    // Cada arquivo entra no seu próprio <script>, na mesma ordem das tags
    // originais. Concatenar tudo dentro de um só quebraria: os arquivos usam
    // 'use strict' e declaram const no topo do escopo global.
    return '<script>\n// ===== ' + nome + ' =====\n' + codigo + '\n</script>';
  }).join('\n');

  // Troca o bloco inteiro de tags <script src="..."> pelo código embutido.
  const alvo = ARQUIVOS.map(function (n) {
    return '<script src="' + n + '"></script>';
  }).join('\n');

  if (html.indexOf(alvo) < 0) {
    console.error('ERRO: nao achei o bloco de <script src> esperado em index.html.');
    console.error('      As tags precisam estar em linhas seguidas, nesta ordem:');
    console.error('      ' + ARQUIVOS.join(', '));
    process.exit(1);
  }
  html = html.replace(alvo, partes);

  // Nenhuma referência externa pode sobrar, senão o arquivo só funciona ao
  // lado dos originais — que é exatamente o que este script existe para evitar.
  const sobrou = html.match(/(src|href)\s*=\s*"(?!data:)[^"]+"/g);
  if (sobrou) {
    console.error('ERRO: sobrou referencia externa: ' + sobrou.join(', '));
    process.exit(1);
  }

  fs.mkdirSync(path.dirname(DESTINO), { recursive: true });
  fs.writeFileSync(DESTINO, html);

  // Versão para Artifact: só <title>, <style> e o conteúdo do <body>.
  const titulo = html.match(/<title>[\s\S]*?<\/title>/);
  const estilo = html.match(/<style>[\s\S]*?<\/style>/);
  const corpo = html.match(/<body>([\s\S]*)<\/body>/);
  if (!titulo || !estilo || !corpo) {
    console.error('ERRO: index.html mudou de forma; nao achei title/style/body.');
    process.exit(1);
  }
  fs.writeFileSync(DESTINO_ARTIFACT,
                   titulo[0] + '\n' + estilo[0] + '\n' + corpo[1].trim() + '\n');

  const kb = (fs.statSync(DESTINO).size / 1024).toFixed(0);
  const kbA = (fs.statSync(DESTINO_ARTIFACT).size / 1024).toFixed(0);
  console.log('docs/orbita294.html           ' + kb + ' kB, autossuficiente');
  console.log('docs/orbita294-artifact.html  ' + kbA + ' kB, para publicar por URL');
}

principal();
