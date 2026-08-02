//  render_pinball.js — Órbita 294
//
//  Abre o jogo num Chromium sem tela, joga sozinho por alguns segundos e salva
//  imagens. É o único jeito de verificar `desenho.js`, `som.js` e `jogo.js`
//  neste ambiente: o motor de física roda no Node, mas canvas, toque e Web
//  Audio só existem dentro de um navegador.
//
//  O que este script pega, e que nenhum teste de física pegaria: erro de
//  JavaScript no carregamento, peça desenhada fora do lugar, HUD cobrindo a
//  mesa, contraste ilegível.
//
//  Uso:
//      node Tools/render_pinball.js [saida.png]

'use strict';

const path = require('path');
const fs = require('fs');
const { chromium } = require('/opt/node22/lib/node_modules/playwright');

const RAIZ = path.join(__dirname, '..');
const SAIDA = path.join(RAIZ, 'docs');

async function principal() {
  if (!fs.existsSync(SAIDA)) fs.mkdirSync(SAIDA, { recursive: true });

  const navegador = await chromium.launch({
    executablePath: '/opt/pw-browsers/chromium-1194/chrome-linux/chrome',
    args: ['--no-sandbox', '--autoplay-policy=no-user-gesture-required'],
  });
  const pagina = await navegador.newPage({ viewport: { width: 440, height: 940 } });

  const erros = [];
  pagina.on('pageerror', function (e) { erros.push('pageerror: ' + e.message); });
  pagina.on('console', function (m) {
    if (m.type() === 'error') erros.push('console: ' + m.text());
  });

  await pagina.goto('file://' + path.join(RAIZ, 'Pinball', 'index.html'));
  await pagina.waitForTimeout(400);

  // Confere que os módulos carregaram de verdade.
  const modulos = await pagina.evaluate(function () {
    return {
      fisica: !!window.Fisica,
      mesa: !!window.MesaPinball,
      desenho: !!window.DesenhoPinball,
      som: !!window.SomPinball,
      pecas: window.MesaPinball ? window.MesaPinball.criarMesa().pecas.length : 0,
    };
  });
  console.log('modulos:', JSON.stringify(modulos));

  const quadros = [];

  // 1. Tela de lançamento, com a barra de força carregando.
  await pagina.keyboard.down('Space');
  await pagina.waitForTimeout(400);
  quadros.push(['pinball-lancamento.png', 'lancamento com forca carregada']);
  await pagina.screenshot({ path: path.join(SAIDA, quadros[0][0]) });
  await pagina.keyboard.up('Space');

  // 2. Um jogador dentro da própria página, com a mesma política do teste do
  //    Node: reage quando a bola chega embaixo, com atraso e erro. Vale mais
  //    que apertar flipper a esmo, porque produz uma partida de verdade — e é
  //    a partida que precisa aparecer na imagem.
  await pagina.evaluate(function () {
    window.__parar = false;
    const O = window.Orbita294;
    let fila = [];
    let n = 0;
    const laco = function () {
      if (window.__parar) return;
      n++;
      const g = O.jogo;
      if (g.estado === 'fim') {
        // Recomeça pelo mesmo caminho do jogador: um toque na mesa.
        window.dispatchEvent(new KeyboardEvent('keydown', { code: 'Space' }));
        window.dispatchEvent(new KeyboardEvent('keyup', { code: 'Space' }));
        requestAnimationFrame(laco);
        return;
      }
      if (g.estado === 'lancamento') {
        g.carregarLancador();
        g.forcaDoLancador = 0.65 + Math.random() * 0.35;
        g.soltarLancador();
      }
      const b = g.bolas.find(function (x) { return x.viva && !x.presa; });
      if (b && b.p.y > 600 && b.p.y < 676 && b.v.y > 0 && Math.random() < 0.5) {
        fila.push({ em: n + 6 + Math.round(Math.random() * 5),
                    lado: b.p.x < 200 ? 'esq' : 'dir',
                    acerta: Math.random() > 0.12 });
      }
      let esq = false, dir = false;
      fila = fila.filter(function (a) {
        if (n >= a.em && n < a.em + 8 && a.acerta) {
          if (a.lado === 'esq') esq = true; else dir = true;
        }
        return n < a.em + 8;
      });
      O.flipper('esq', esq);
      O.flipper('dir', dir);
      requestAnimationFrame(laco);
    };
    laco();
  });

  const estados = [];
  for (let i = 0; i < 50; i++) {
    await pagina.waitForTimeout(1000);
    estados.push(await pagina.evaluate(function () {
      const g = window.Orbita294.jogo;
      return { pontos: g.pontos, estado: g.estado, bolas: g.bolasRestantes,
               missao: g.missaoAtual ? g.missaoAtual.nome : null,
               patente: g.patente() };
    }));
    if (i === 6) {
      await pagina.screenshot({ path: path.join(SAIDA, 'pinball-jogo.png') });
      quadros.push(['pinball-jogo.png', 'partida em curso']);
    }
    if (i === 17) {
      await pagina.screenshot({ path: path.join(SAIDA, 'pinball-jogo2.png') });
      quadros.push(['pinball-jogo2.png', 'mais adiante']);
    }
  }

  const fim = estados[estados.length - 1];
  const contagem = await pagina.evaluate(function () {
    return Object.assign({}, window.Orbita294.contagem);
  });
  console.log('depois de 50 s de jogo no navegador: ' +
              fim.pontos + ' pontos, ' + fim.patente +
              ', estado ' + fim.estado + ', ' + fim.bolas + ' bolas');
  console.log('eventos:', JSON.stringify(contagem));

  await pagina.evaluate(function () { window.__parar = true; });
  await navegador.close();

  // O navegador tem que jogar a MESMA partida que o Node mede. Se a peça
  // aparece na tela mas nunca dispara evento, o som e o efeito dela não
  // existem — e nenhum teste de física acusaria isso.
  const exigidos = ['lancamento', 'cogumelo', 'sling', 'alvo', 'dreno'];
  for (const tipo of exigidos) {
    if (!contagem[tipo]) erros.push('evento "' + tipo + '" nunca chegou em 50 s de jogo');
  }
  // Olha o MAIOR placar visto, não o último: se a partida acabou de recomeçar
  // no instante da última amostra, o placar dela é zero e o teste reprovaria
  // um jogo que funcionou.
  const maiorPlacar = Math.max.apply(null, estados.map(function (e) { return e.pontos; }));
  console.log('maior placar visto: ' + maiorPlacar);
  if (!maiorPlacar) erros.push('a partida no navegador nao pontuou nada em 50 s');

  for (const [arquivo] of quadros) {
    const tamanho = fs.statSync(path.join(SAIDA, arquivo)).size;
    console.log('  ' + arquivo + '  ' + (tamanho / 1024).toFixed(0) + ' kB');
  }

  if (erros.length) {
    console.log('\nERROS NO NAVEGADOR:');
    for (const e of erros) console.log('  ' + e);
    process.exit(1);
  }
  console.log('\nsem erro de JavaScript');
}

principal().catch(function (e) { console.error(e); process.exit(1); });
