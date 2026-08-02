//  jogo.js — Órbita 294
//
//  Amarra tudo: laço de tempo, toque, teclado, e a tradução de evento do jogo
//  em som e em efeito de tela.
//
//  Duas decisões que valem explicação:
//
//  1. O laço é de PASSO FIXO (120 Hz), com acumulador. Se a física andasse com
//     o dt do navegador, um quadro engasgado de 100 ms faria a bola pular
//     260 px — atravessando parede, flipper e o que mais estivesse na frente.
//     E o pior: o jogo se comportaria diferente em telas de 60 e de 120 Hz.
//     Passo fixo é o que faz a medição do Node valer para o navegador.
//
//  2. O toque é dividido pela METADE DA TELA, não por botões desenhados. No
//     celular o polegar não acha um botão de 40 px sem olhar, e olhar para o
//     botão é não olhar para a bola.

'use strict';

(function () {
  const F = window.Fisica;
  const M = window.MesaPinball;
  const D = window.DesenhoPinball;

  const PASSO = 1 / 120;
  const canvas = document.getElementById('mesa');
  const desenho = new D.Desenho(canvas);

  // O tamanho na tela é calculado aqui, não por aspect-ratio no CSS: iOS
  // anterior ao 15.4 não conhece aspect-ratio, e um jogo que abre preto num
  // aparelho antigo é pior que um jogo feio em todos.
  function redimensionar() {
    const w = window.innerWidth;
    const h = window.innerHeight;
    const escala = Math.min(w / D.TELA_LARGURA, h / D.TELA_ALTURA);
    canvas.style.width = Math.floor(D.TELA_LARGURA * escala) + 'px';
    canvas.style.height = Math.floor(D.TELA_ALTURA * escala) + 'px';
  }
  window.addEventListener('resize', redimensionar);
  window.addEventListener('orientationchange', redimensionar);
  redimensionar();
  const efeitos = new D.Efeitos();
  const som = new window.SomPinball.Som();

  let jogo = new M.Jogo({ aoEvento: aoEvento });
  let acumulado = 0;
  let ultimo = 0;
  let pausado = false;

  // -------------------------------------------------------------------------
  // Eventos do jogo -> som e tela
  // -------------------------------------------------------------------------

  // Quantos eventos de cada tipo já aconteceram. É por onde o render confere
  // que o navegador está jogando a mesma partida que o Node mediu — e o mesmo
  // contador diz, de graça, se algum evento parou de chegar ao som.
  const contagem = {};

  function aoEvento(e) {
    contagem[e.tipo] = (contagem[e.tipo] || 0) + 1;
    som.evento(e);
    switch (e.tipo) {
      case 'cogumelo':
        efeitos.faisca(e.x, e.y, 'rgba(255,43,214,ALFA)', e.forca);
        efeitos.numero(e.x, e.y - 20, '+' + (M.PONTOS.cogumelo * jogo.multiplicador),
                       'rgba(255,230,0,ALFA)');
        efeitos.sacudir(1.2);
        break;
      case 'sling':
        efeitos.sacudir(1.6);
        break;
      case 'alvo':
        efeitos.faisca(68, 362 + e.indice * 30, 'rgba(57,255,20,ALFA)', 200);
        break;
      case 'banco_completo':
      case 'rolote_completo':
      case 'multibola':
        efeitos.sacudir(6);
        break;
      case 'buraco':
        efeitos.faisca(jogo.mesa.buraco.x, jogo.mesa.buraco.y,
                       'rgba(178,107,255,ALFA)', 300);
        break;
      case 'dreno':
        efeitos.sacudir(3);
        break;
      case 'parede':
        if (e.forca > 900) efeitos.sacudir(1);
        break;
    }
  }

  // -------------------------------------------------------------------------
  // Laço
  // -------------------------------------------------------------------------

  function laco(agora) {
    requestAnimationFrame(laco);
    if (!ultimo) { ultimo = agora; return; }
    let dt = (agora - ultimo) / 1000;
    ultimo = agora;
    // Teto no dt: voltar de uma aba em segundo plano traz "dt" de minutos, e
    // sem o teto o jogo simularia todos eles de uma vez.
    if (dt > 0.25) dt = 0.25;

    if (!pausado) {
      acumulado += dt;
      let voltas = 0;
      while (acumulado >= PASSO && voltas < 40) {
        jogo.passo(PASSO);
        acumulado -= PASSO;
        voltas++;
      }
      efeitos.passo(dt);
    }
    desenho.quadro(jogo, efeitos, dt);
  }

  // -------------------------------------------------------------------------
  // Comandos
  // -------------------------------------------------------------------------

  function flipper(lado, acionado) {
    jogo.acionarFlipper(lado, acionado);
  }

  function lancar(segurando) {
    if (jogo.estado !== 'lancamento') return;
    if (segurando) jogo.carregarLancador();
    else jogo.soltarLancador();
  }

  function reiniciarSePrecisa() {
    if (jogo.estado === 'fim') {
      jogo = new M.Jogo({ aoEvento: aoEvento });
      return true;
    }
    return false;
  }

  // -------------------------------------------------------------------------
  // Toque
  //
  // Cada dedo é rastreado pelo identificador, porque os dois flippers podem
  // estar apertados ao mesmo tempo e soltar um não pode soltar o outro. Foi o
  // primeiro erro óbvio da versão de teste: com `touchend` genérico, tirar a
  // mão direita derrubava o flipper esquerdo no meio da jogada.
  // -------------------------------------------------------------------------

  const dedos = new Map();      // identificador -> 'esq' | 'dir'

  function ladoDoToque(t) {
    const r = canvas.getBoundingClientRect();
    return (t.clientX - r.left) < r.width / 2 ? 'esq' : 'dir';
  }

  function aoTocar(ev) {
    ev.preventDefault();
    som.acordar();
    if (reiniciarSePrecisa()) return;

    for (const t of ev.changedTouches) {
      const lado = ladoDoToque(t);
      dedos.set(t.identifier, lado);
      if (jogo.estado === 'lancamento') lancar(true);
      else flipper(lado, true);
    }
  }

  function aoSoltar(ev) {
    ev.preventDefault();
    for (const t of ev.changedTouches) {
      const lado = dedos.get(t.identifier);
      dedos.delete(t.identifier);
      if (jogo.estado === 'lancamento') { lancar(false); continue; }
      if (!lado) continue;
      // Só solta o flipper se NENHUM outro dedo ainda o segura.
      let aindaSegura = false;
      for (const l of dedos.values()) if (l === lado) aindaSegura = true;
      if (!aindaSegura) flipper(lado, false);
    }
  }

  canvas.addEventListener('touchstart', aoTocar, { passive: false });
  canvas.addEventListener('touchend', aoSoltar, { passive: false });
  canvas.addEventListener('touchcancel', aoSoltar, { passive: false });

  // Mouse, para quem estiver no computador sem teclado.
  canvas.addEventListener('mousedown', function (ev) {
    som.acordar();
    if (reiniciarSePrecisa()) return;
    const r = canvas.getBoundingClientRect();
    const lado = (ev.clientX - r.left) < r.width / 2 ? 'esq' : 'dir';
    if (jogo.estado === 'lancamento') lancar(true); else flipper(lado, true);
  });
  window.addEventListener('mouseup', function () {
    if (jogo.estado === 'lancamento') lancar(false);
    flipper('esq', false);
    flipper('dir', false);
  });

  // -------------------------------------------------------------------------
  // Teclado
  // -------------------------------------------------------------------------

  const TECLAS = {
    ArrowLeft: 'esq', KeyZ: 'esq', KeyA: 'esq',
    ArrowRight: 'dir', Slash: 'dir', KeyL: 'dir',
  };

  window.addEventListener('keydown', function (ev) {
    som.acordar();
    if (ev.repeat) return;
    if (ev.code === 'Space' || ev.code === 'ArrowDown') {
      ev.preventDefault();
      if (reiniciarSePrecisa()) return;
      lancar(true);
      return;
    }
    if (ev.code === 'KeyP') { pausado = !pausado; return; }
    if (ev.code === 'KeyM') { som.alternar(); return; }
    if (ev.code === 'KeyX') { jogo.empurrar(0); efeitos.sacudir(7); return; }
    if (ev.code === 'KeyC') { jogo.empurrar(-1); efeitos.sacudir(7); return; }
    if (ev.code === 'KeyV') { jogo.empurrar(1); efeitos.sacudir(7); return; }
    const lado = TECLAS[ev.code];
    if (lado) { ev.preventDefault(); flipper(lado, true); }
  });

  window.addEventListener('keyup', function (ev) {
    if (ev.code === 'Space' || ev.code === 'ArrowDown') { lancar(false); return; }
    const lado = TECLAS[ev.code];
    if (lado) flipper(lado, false);
  });

  // Sacudir o aparelho empurra a mesa, como dar um tranco na máquina.
  if (window.DeviceMotionEvent) {
    let ultimoTranco = 0;
    window.addEventListener('devicemotion', function (ev) {
      const a = ev.accelerationIncludingGravity;
      if (!a) return;
      const forca = Math.abs(a.x || 0) + Math.abs(a.y || 0);
      const agora = performance.now();
      if (forca > 28 && agora - ultimoTranco > 700) {
        ultimoTranco = agora;
        jogo.empurrar((a.x || 0) > 0 ? -1 : 1);
        efeitos.sacudir(7);
      }
    });
  }

  // Impede o "puxar para atualizar" e o zoom por duplo toque na área do jogo.
  document.body.addEventListener('touchmove', function (ev) {
    ev.preventDefault();
  }, { passive: false });

  // Alça para o mundo de fora. Não é depuração esquecida: é por aqui que
  // Tools/render_pinball.js confere que a partida no navegador se comporta
  // como a partida medida no Node — pontuação subindo, bola trocando, estado
  // andando. Sem isto o render só saberia dizer que a tela desenhou.
  window.Orbita294 = {
    get jogo() { return jogo; },
    contagem: contagem,
    som: som,
    desenho: desenho,
    efeitos: efeitos,
    flipper: flipper,
    lancar: lancar,
  };

  requestAnimationFrame(laco);
})();
