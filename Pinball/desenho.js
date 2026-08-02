//  desenho.js — Órbita 294
//
//  Tudo o que aparece na tela. Separado da física e das regras de propósito:
//  `fisica.js` e `mesa.js` rodam no Node e são medidos, este arquivo não roda
//  fora do navegador e não precisa rodar — se ele estiver errado, dá para ver.
//
//  A mesa tem 400 × 780 em unidades próprias. O canvas recebe uma faixa de HUD
//  em cima e a mesa embaixo; quem estica para o tamanho da tela é o CSS, então
//  aqui dentro nada depende do aparelho.

'use strict';

const HUD_ALTURA = 96;
const MESA_LARGURA = 400;
const MESA_ALTURA = 780;
const TELA_LARGURA = MESA_LARGURA;
const TELA_ALTURA = HUD_ALTURA + MESA_ALTURA;

// Paleta. Azul de fundo, âmbar para o que pontua, ciano para o que é estrutura.
const COR = {
  fundo1: '#05070f',
  fundo2: '#0d1330',
  vidro: 'rgba(120,180,255,0.05)',
  moldura: '#2f4a7a',
  molduraLuz: '#7fb2ff',
  funil: '#24406e',
  cogumelo: '#ff9f2e',
  cogumeloLuz: '#ffe6b0',
  sling: '#ff4d6d',
  poste: '#9fb6d6',
  alvo: '#4de2c0',
  alvoApagado: '#1d3a45',
  rolote: '#6f7fa8',
  roloteAceso: '#ffe36e',
  buraco: '#120a20',
  buracoAro: '#a06bff',
  flipper: '#e8eef8',
  flipperBase: '#6f86b0',
  bola: '#f2f6ff',
  texto: '#cfe2ff',
  textoFraco: '#5d76a8',
  destaque: '#ffcf5c',
};

// ---------------------------------------------------------------------------
// Fundo: estrelas fixas, sorteadas uma vez com semente própria.
//
// Semente fixa porque estrela que muda de lugar a cada quadro vira chuvisco.
// ---------------------------------------------------------------------------

function gerarEstrelas() {
  let s = 294;
  const proximo = function () {
    s = (s * 1664525 + 1013904223) >>> 0;
    return s / 4294967296;
  };
  const estrelas = [];
  for (let i = 0; i < 90; i++) {
    estrelas.push({
      x: proximo() * MESA_LARGURA,
      y: proximo() * MESA_ALTURA,
      r: 0.4 + proximo() * 1.1,
      brilho: 0.15 + proximo() * 0.5,
      fase: proximo() * Math.PI * 2,
    });
  }
  return estrelas;
}

const ESTRELAS = gerarEstrelas();

// ---------------------------------------------------------------------------
// Efeitos: faíscas e números que sobem. Vivem aqui, não no jogo, porque não
// mudam nada da partida — é só o que o olho precisa para saber que acertou.
// ---------------------------------------------------------------------------

function Efeitos() {
  this.faiscas = [];
  this.numeros = [];
  this.tremor = 0;
}

Efeitos.prototype.faisca = function (x, y, cor, forca) {
  this.faiscas.push({ x: x, y: y, cor: cor, t: 0,
                      raio: 12 + Math.min(forca / 60, 22) });
};

Efeitos.prototype.numero = function (x, y, texto, cor) {
  this.numeros.push({ x: x, y: y, texto: texto, cor: cor, t: 0 });
};

Efeitos.prototype.sacudir = function (quanto) {
  this.tremor = Math.min(this.tremor + quanto, 9);
};

Efeitos.prototype.passo = function (dt) {
  for (let i = this.faiscas.length - 1; i >= 0; i--) {
    this.faiscas[i].t += dt;
    if (this.faiscas[i].t > 0.34) this.faiscas.splice(i, 1);
  }
  for (let i = this.numeros.length - 1; i >= 0; i--) {
    this.numeros[i].t += dt;
    if (this.numeros[i].t > 0.9) this.numeros.splice(i, 1);
  }
  this.tremor = Math.max(0, this.tremor - dt * 30);
};

// ---------------------------------------------------------------------------
// Desenho
// ---------------------------------------------------------------------------

function Desenho(canvas) {
  this.ctx = canvas.getContext('2d');
  this.canvas = canvas;
  canvas.width = TELA_LARGURA;
  canvas.height = TELA_ALTURA;
  this.tempo = 0;
  // Rastro da bola: as últimas posições. É o que dá leitura de velocidade
  // numa bola de 18 px que atravessa a tela em três quadros.
  this.rastros = new Map();
}

Desenho.prototype.quadro = function (jogo, efeitos, dt) {
  const ctx = this.ctx;
  this.tempo += dt;

  ctx.setTransform(1, 0, 0, 1, 0, 0);
  ctx.clearRect(0, 0, TELA_LARGURA, TELA_ALTURA);

  this.hud(jogo);

  ctx.save();
  const t = efeitos.tremor;
  ctx.translate(t ? (Math.random() - 0.5) * t : 0,
                HUD_ALTURA + (t ? (Math.random() - 0.5) * t : 0));
  this.fundo();
  this.mesa(jogo);
  this.bolas(jogo, dt);
  this.efeitos(efeitos);
  this.mensagem(jogo);
  ctx.restore();
};

/// Contorno do tabuleiro: cúpula em cima, retângulo embaixo. É o mesmo
/// caminho usado para preencher, para recortar e para contornar, para que
/// borda e piso nunca saiam de registro.
Desenho.prototype.contornoDaMesa = function () {
  const ctx = this.ctx;
  ctx.beginPath();
  ctx.moveTo(18, 190);
  ctx.arc(200, 190, 182, Math.PI, Math.PI * 2);
  ctx.lineTo(382, 740);
  ctx.lineTo(18, 740);
  ctx.closePath();
};

Desenho.prototype.fundo = function () {
  const ctx = this.ctx;
  ctx.fillStyle = '#03050b';
  ctx.fillRect(0, 0, MESA_LARGURA, MESA_ALTURA);

  ctx.save();
  this.contornoDaMesa();
  ctx.clip();

  const g = ctx.createLinearGradient(0, 0, 0, MESA_ALTURA);
  g.addColorStop(0, COR.fundo2);
  g.addColorStop(0.55, COR.fundo1);
  g.addColorStop(1, '#0a0d1c');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, MESA_LARGURA, MESA_ALTURA);

  for (const e of ESTRELAS) {
    const p = e.brilho * (0.72 + 0.28 * Math.sin(this.tempo * 1.4 + e.fase));
    ctx.fillStyle = 'rgba(200,225,255,' + p.toFixed(3) + ')';
    ctx.beginPath();
    ctx.arc(e.x, e.y, e.r, 0, Math.PI * 2);
    ctx.fill();
  }

  // Halo do ninho de cogumelos, para o olho achar o alvo principal.
  const halo = ctx.createRadialGradient(250, 272, 10, 250, 272, 130);
  halo.addColorStop(0, 'rgba(255,159,46,0.10)');
  halo.addColorStop(1, 'rgba(255,159,46,0)');
  ctx.fillStyle = halo;
  ctx.fillRect(100, 130, 300, 290);

  // Calha do lançador: um tom próprio, senão ela some no fundo e a barra de
  // força fica solta no vazio.
  ctx.fillStyle = 'rgba(80,120,190,0.07)';
  ctx.fillRect(348, 236, 34, 490);

  // O RALO. Sem isto o fundo da mesa é um retângulo preto e nada diz que a
  // bola ali está perdida — e é a única informação que o jogador precisa ter
  // sem pensar.
  const ralo = ctx.createLinearGradient(0, 640, 0, 740);
  ralo.addColorStop(0, 'rgba(255,60,80,0)');
  ralo.addColorStop(1, 'rgba(255,60,80,0.16)');
  ctx.fillStyle = ralo;
  ctx.fillRect(0, 640, MESA_LARGURA, 100);

  ctx.strokeStyle = 'rgba(255,90,110,0.35)';
  ctx.lineWidth = 1.5;
  ctx.setLineDash([8, 7]);
  ctx.lineDashOffset = this.tempo * 10;
  ctx.beginPath();
  ctx.moveTo(20, 726);
  ctx.lineTo(340, 726);
  ctx.stroke();
  ctx.setLineDash([]);

  ctx.restore();

  // Borda do tabuleiro.
  this.contornoDaMesa();
  ctx.strokeStyle = '#1b2c4e';
  ctx.lineWidth = 3;
  ctx.stroke();
};

Desenho.prototype.mesa = function (jogo) {
  const ctx = this.ctx;
  const mesa = jogo.mesa;

  // Miolo maciço das peças — os mesmos polígonos que o teste de varredura usa
  // para saber onde não há espaço jogável. Desenhar a partir dessa lista
  // garante que o que se vê cheio é exatamente o que a bola não atravessa.
  for (const poli of mesa.solidos) {
    ctx.beginPath();
    ctx.moveTo(poli[0][0], poli[0][1]);
    for (let i = 1; i < poli.length; i++) ctx.lineTo(poli[i][0], poli[i][1]);
    ctx.closePath();
    ctx.fillStyle = 'rgba(70,26,48,0.85)';
    ctx.fill();
  }

  // --- peças estruturais ---
  for (const peca of mesa.pecas) {
    if (peca.tipo === 'arco') {
      ctx.strokeStyle = peca.id === 'funil' ? COR.funil : COR.moldura;
      ctx.lineWidth = peca.id === 'funil' ? 5 : 6;
      ctx.lineCap = 'round';
      ctx.beginPath();
      ctx.arc(peca.centro.x, peca.centro.y, peca.raio,
              peca.anguloInicial, peca.anguloFinal);
      ctx.stroke();
      // Fio de luz por dentro do arco.
      ctx.strokeStyle = 'rgba(127,178,255,0.22)';
      ctx.lineWidth = 1.5;
      ctx.beginPath();
      ctx.arc(peca.centro.x, peca.centro.y, peca.raio - 4,
              peca.anguloInicial, peca.anguloFinal);
      ctx.stroke();
      continue;
    }

    if (peca.tipo === 'segmento') {
      if (peca.id && peca.id.startsWith('alvo')) continue;   // desenhados depois
      this.segmento(peca);
      continue;
    }

    if (peca.tipo === 'circulo') {
      if (peca.id === 'cogumelo') continue;                  // desenhados depois
      ctx.fillStyle = COR.poste;
      ctx.beginPath();
      ctx.arc(peca.centro.x, peca.centro.y, peca.raio, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = 'rgba(255,255,255,0.35)';
      ctx.beginPath();
      ctx.arc(peca.centro.x - peca.raio * 0.3, peca.centro.y - peca.raio * 0.3,
              peca.raio * 0.4, 0, Math.PI * 2);
      ctx.fill();
    }
  }

  this.rolotes(mesa);
  this.buraco(mesa);
  this.alvos(mesa);
  this.cogumelos(mesa);
  this.flippers(mesa);
  this.lancador(jogo);
};

Desenho.prototype.segmento = function (peca) {
  const ctx = this.ctx;
  let cor = COR.moldura, largura = 5;
  if (peca.id === 'sling_esq' || peca.id === 'sling_dir') { cor = COR.sling; largura = 7; }
  else if (peca.id === 'portinhola') { cor = '#3a5c96'; largura = 3; }
  else if (peca.id === 'calha') { cor = '#22345c'; largura = 5; }

  ctx.strokeStyle = cor;
  ctx.lineWidth = largura;
  ctx.lineCap = 'round';
  ctx.beginPath();
  ctx.moveTo(peca.a.x, peca.a.y);
  ctx.lineTo(peca.b.x, peca.b.y);
  ctx.stroke();

  if (peca.impulso) {
    ctx.strokeStyle = 'rgba(255,120,150,0.35)';
    ctx.lineWidth = largura + 6;
    ctx.stroke();
  }
};

Desenho.prototype.cogumelos = function (mesa) {
  const ctx = this.ctx;
  for (const peca of mesa.pecas) {
    if (peca.id !== 'cogumelo') continue;
    const c = peca.centro;
    const pulso = 0.5 + 0.5 * Math.sin(this.tempo * 3 + c.x * 0.05);

    const g = ctx.createRadialGradient(c.x, c.y, 2, c.x, c.y, peca.raio + 10);
    g.addColorStop(0, 'rgba(255,215,140,0.9)');
    g.addColorStop(0.55, 'rgba(255,159,46,0.35)');
    g.addColorStop(1, 'rgba(255,159,46,0)');
    ctx.fillStyle = g;
    ctx.beginPath();
    ctx.arc(c.x, c.y, peca.raio + 10, 0, Math.PI * 2);
    ctx.fill();

    ctx.fillStyle = COR.cogumelo;
    ctx.beginPath();
    ctx.arc(c.x, c.y, peca.raio, 0, Math.PI * 2);
    ctx.fill();

    ctx.strokeStyle = 'rgba(255,230,176,' + (0.4 + pulso * 0.5).toFixed(2) + ')';
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.arc(c.x, c.y, peca.raio - 4, 0, Math.PI * 2);
    ctx.stroke();

    ctx.fillStyle = COR.cogumeloLuz;
    ctx.beginPath();
    ctx.arc(c.x, c.y, peca.raio * 0.35, 0, Math.PI * 2);
    ctx.fill();
  }
};

Desenho.prototype.alvos = function (mesa) {
  const ctx = this.ctx;
  for (const alvo of mesa.alvos) {
    ctx.strokeStyle = alvo.ativo ? COR.alvo : COR.alvoApagado;
    ctx.lineWidth = alvo.ativo ? 8 : 4;
    ctx.lineCap = 'round';
    if (alvo.ativo) {
      ctx.shadowColor = COR.alvo;
      ctx.shadowBlur = 10;
    }
    ctx.beginPath();
    ctx.moveTo(alvo.a.x, alvo.a.y);
    ctx.lineTo(alvo.b.x, alvo.b.y);
    ctx.stroke();
    ctx.shadowBlur = 0;
  }
};

Desenho.prototype.rolotes = function (mesa) {
  const ctx = this.ctx;
  for (const r of mesa.rolotes) {
    ctx.strokeStyle = r.aceso ? COR.roloteAceso : COR.rolote;
    ctx.lineWidth = 2;
    if (r.aceso) { ctx.shadowColor = COR.roloteAceso; ctx.shadowBlur = 12; }
    ctx.beginPath();
    ctx.arc(r.x, r.y, r.raio, 0, Math.PI * 2);
    ctx.stroke();
    ctx.shadowBlur = 0;

    ctx.fillStyle = r.aceso ? COR.roloteAceso : COR.rolote;
    ctx.font = 'bold 16px ui-monospace, Menlo, Consolas, monospace';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(r.letra, r.x, r.y + 1);
  }
};

/// A doca. O círculo tracejado é o RAIO DE TRAÇÃO — a bola é capturada quando
/// o centro dela entra ali, mesmo sem tocar a parede em U. Desenhar o raio de
/// verdade importa: sem ele a bola some do nada, e o jogador não aprende onde
/// mirar.
Desenho.prototype.buraco = function (mesa) {
  const ctx = this.ctx;
  const b = mesa.buraco;

  const campo = ctx.createRadialGradient(b.x, b.y, b.raio * 0.4, b.x, b.y, b.raio);
  campo.addColorStop(0, 'rgba(160,107,255,0.05)');
  campo.addColorStop(1, 'rgba(160,107,255,0.20)');
  ctx.fillStyle = campo;
  ctx.beginPath();
  ctx.arc(b.x, b.y, b.raio, 0, Math.PI * 2);
  ctx.fill();

  ctx.strokeStyle = 'rgba(160,107,255,0.55)';
  ctx.lineWidth = 1.5;
  ctx.setLineDash([5, 5]);
  ctx.lineDashOffset = -this.tempo * 14;
  ctx.beginPath();
  ctx.arc(b.x, b.y, b.raio, 0, Math.PI * 2);
  ctx.stroke();
  ctx.setLineDash([]);

  // A boca em si, no meio do campo.
  const bocaR = 15;
  const g = ctx.createRadialGradient(b.x, b.y, 2, b.x, b.y, bocaR + 5);
  g.addColorStop(0, '#000');
  g.addColorStop(0.7, COR.buraco);
  g.addColorStop(1, 'rgba(160,107,255,0.30)');
  ctx.fillStyle = g;
  ctx.beginPath();
  ctx.arc(b.x, b.y, bocaR + 5, 0, Math.PI * 2);
  ctx.fill();

  ctx.strokeStyle = COR.buracoAro;
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.arc(b.x, b.y, bocaR, 0, Math.PI * 2);
  ctx.stroke();
};

Desenho.prototype.flippers = function (mesa) {
  const ctx = this.ctx;
  for (const f of mesa.flippers) {
    const ponta = Fisica.pontaDoFlipper(f);
    ctx.lineCap = 'round';

    ctx.strokeStyle = COR.flipperBase;
    ctx.lineWidth = f.raio * 2 + 4;
    ctx.beginPath();
    ctx.moveTo(f.pivo.x, f.pivo.y);
    ctx.lineTo(ponta.x, ponta.y);
    ctx.stroke();

    ctx.strokeStyle = COR.flipper;
    ctx.lineWidth = f.raio * 2 - 2;
    ctx.beginPath();
    ctx.moveTo(f.pivo.x, f.pivo.y);
    ctx.lineTo(ponta.x, ponta.y);
    ctx.stroke();

    ctx.fillStyle = COR.flipperBase;
    ctx.beginPath();
    ctx.arc(f.pivo.x, f.pivo.y, 4, 0, Math.PI * 2);
    ctx.fill();
  }
};

Desenho.prototype.lancador = function (jogo) {
  const ctx = this.ctx;
  const c = jogo.mesa.calha;
  // A haste do lançador AFUNDA conforme a força carrega. É a única indicação
  // de força que fica dentro da calha, onde o olho já está.
  const topo = 694 + 24 * jogo.forcaDoLancador;

  ctx.strokeStyle = '#3a5177';
  ctx.lineWidth = 12;
  ctx.lineCap = 'round';
  ctx.beginPath();
  ctx.moveTo(c.x, 716);
  ctx.lineTo(c.x, topo);
  ctx.stroke();
  ctx.strokeStyle = '#6d86b6';
  ctx.lineWidth = 4;
  ctx.beginPath();
  ctx.moveTo(c.x, 716);
  ctx.lineTo(c.x, topo);
  ctx.stroke();

  // Barra de força ao lado da calha.
  if (jogo.estado === 'lancamento') {
    const x = 392;
    ctx.fillStyle = 'rgba(255,255,255,0.10)';
    ctx.fillRect(x - 3, 560, 6, 120);
    const h = 120 * jogo.forcaDoLancador;
    const g = ctx.createLinearGradient(0, 680 - h, 0, 680);
    g.addColorStop(0, '#ff5d5d');
    g.addColorStop(1, '#ffd166');
    ctx.fillStyle = g;
    ctx.fillRect(x - 3, 680 - h, 6, h);
  }
};

Desenho.prototype.bolas = function (jogo, dt) {
  const ctx = this.ctx;
  const vistos = new Set();

  for (let i = 0; i < jogo.bolas.length; i++) {
    const b = jogo.bolas[i];
    if (!b.viva) continue;
    vistos.add(i);
    let rastro = this.rastros.get(i);
    if (!rastro) { rastro = []; this.rastros.set(i, rastro); }
    rastro.push({ x: b.p.x, y: b.p.y });
    if (rastro.length > 7) rastro.shift();

    for (let k = 0; k < rastro.length - 1; k++) {
      const a = (k + 1) / rastro.length * 0.30;
      ctx.fillStyle = 'rgba(180,210,255,' + a.toFixed(3) + ')';
      ctx.beginPath();
      ctx.arc(rastro[k].x, rastro[k].y, b.raio * (0.4 + 0.6 * k / rastro.length),
              0, Math.PI * 2);
      ctx.fill();
    }

    const g = ctx.createRadialGradient(b.p.x - 3, b.p.y - 4, 1,
                                       b.p.x, b.p.y, b.raio);
    g.addColorStop(0, '#ffffff');
    g.addColorStop(0.5, COR.bola);
    g.addColorStop(1, '#7f93bb');
    ctx.fillStyle = g;
    ctx.beginPath();
    ctx.arc(b.p.x, b.p.y, b.raio, 0, Math.PI * 2);
    ctx.fill();
  }

  for (const chave of Array.from(this.rastros.keys())) {
    if (!vistos.has(chave)) this.rastros.delete(chave);
  }
};

Desenho.prototype.efeitos = function (efeitos) {
  const ctx = this.ctx;

  for (const f of efeitos.faiscas) {
    const p = f.t / 0.34;
    ctx.strokeStyle = f.cor.replace('ALFA', (1 - p).toFixed(2));
    ctx.lineWidth = 3 * (1 - p) + 0.5;
    ctx.beginPath();
    ctx.arc(f.x, f.y, f.raio * (0.4 + p * 1.1), 0, Math.PI * 2);
    ctx.stroke();
  }

  ctx.font = 'bold 15px ui-monospace, Menlo, Consolas, monospace';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  for (const n of efeitos.numeros) {
    const p = n.t / 0.9;
    ctx.fillStyle = n.cor.replace('ALFA', (1 - p).toFixed(2));
    ctx.fillText(n.texto, n.x, n.y - p * 34);
  }
};

Desenho.prototype.mensagem = function (jogo) {
  if (!jogo.mensagem) return;
  const ctx = this.ctx;
  const y = 430;
  ctx.font = 'bold 20px ui-monospace, Menlo, Consolas, monospace';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  const largura = ctx.measureText(jogo.mensagem).width + 28;

  ctx.fillStyle = 'rgba(5,10,25,0.82)';
  ctx.fillRect(MESA_LARGURA / 2 - largura / 2, y - 20, largura, 40);
  ctx.strokeStyle = COR.destaque;
  ctx.lineWidth = 1.5;
  ctx.strokeRect(MESA_LARGURA / 2 - largura / 2, y - 20, largura, 40);

  ctx.fillStyle = COR.destaque;
  ctx.fillText(jogo.mensagem, MESA_LARGURA / 2, y + 1);
};

// ---------------------------------------------------------------------------

Desenho.prototype.hud = function (jogo) {
  const ctx = this.ctx;
  ctx.fillStyle = '#070b16';
  ctx.fillRect(0, 0, TELA_LARGURA, HUD_ALTURA);
  ctx.strokeStyle = '#1c2b4d';
  ctx.lineWidth = 1;
  ctx.beginPath();
  ctx.moveTo(0, HUD_ALTURA - 0.5);
  ctx.lineTo(TELA_LARGURA, HUD_ALTURA - 0.5);
  ctx.stroke();

  ctx.textBaseline = 'middle';

  // Pontuação
  ctx.textAlign = 'left';
  ctx.fillStyle = COR.textoFraco;
  ctx.font = '10px ui-monospace, Menlo, Consolas, monospace';
  ctx.fillText('PONTOS', 14, 18);
  ctx.fillStyle = COR.texto;
  ctx.font = 'bold 28px ui-monospace, Menlo, Consolas, monospace';
  ctx.fillText(String(jogo.pontos).padStart(6, '0'), 14, 40);

  // Patente e multiplicador
  ctx.textAlign = 'right';
  ctx.fillStyle = COR.textoFraco;
  ctx.font = '10px ui-monospace, Menlo, Consolas, monospace';
  ctx.fillText('PATENTE', TELA_LARGURA - 14, 18);
  ctx.fillStyle = COR.destaque;
  ctx.font = 'bold 15px ui-monospace, Menlo, Consolas, monospace';
  ctx.fillText(jogo.patente(), TELA_LARGURA - 14, 38);

  ctx.fillStyle = COR.textoFraco;
  ctx.font = '11px ui-monospace, Menlo, Consolas, monospace';
  ctx.fillText('x' + jogo.multiplicador + '   BOLA ' + Math.max(1, 4 - jogo.bolasRestantes) + '/3',
               TELA_LARGURA - 14, 57);

  // Missão em curso, com a barra de prazo. É a única informação da HUD que
  // muda o que o jogador faz agora, então fica embaixo, mais perto da mesa.
  const y = 76;
  if (jogo.missaoAtual) {
    const m = jogo.missaoAtual;
    ctx.textAlign = 'left';
    ctx.fillStyle = COR.alvo;
    ctx.font = 'bold 12px ui-monospace, Menlo, Consolas, monospace';
    ctx.fillText(m.nome + '  ' + jogo.contadorDaMissao + '/' + m.alvo, 14, y);

    const fracao = Math.max(0, jogo.tempoDaMissao / m.tempo);
    ctx.fillStyle = 'rgba(255,255,255,0.10)';
    ctx.fillRect(14, y + 10, TELA_LARGURA - 28, 4);
    ctx.fillStyle = fracao < 0.25 ? '#ff5d5d' : COR.alvo;
    ctx.fillRect(14, y + 10, (TELA_LARGURA - 28) * fracao, 4);
  } else {
    ctx.textAlign = 'left';
    ctx.fillStyle = COR.textoFraco;
    ctx.font = '12px ui-monospace, Menlo, Consolas, monospace';
    ctx.fillText('BURACO ROXO ABRE MISSAO', 14, y);
  }
};

// ---------------------------------------------------------------------------

const API_DESENHO = {
  Desenho, Efeitos, COR, HUD_ALTURA, TELA_LARGURA, TELA_ALTURA,
  MESA_LARGURA, MESA_ALTURA,
};

if (typeof module !== 'undefined' && module.exports) {
  module.exports = API_DESENHO;
} else if (typeof window !== 'undefined') {
  window.DesenhoPinball = API_DESENHO;
}
