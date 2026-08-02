//  desenho.js — Órbita 294
//
//  Tudo o que aparece na tela. Separado da física e das regras de propósito:
//  `fisica.js` e `mesa.js` rodam no Node e são medidos, este arquivo não roda
//  fora do navegador e não precisa rodar — se ele estiver errado, dá para ver.
//
//  A mesa tem 400 × 780 em unidades próprias. O canvas recebe uma faixa de HUD
//  em cima e a mesa embaixo; quem estica para o tamanho da tela é o CSS, então
//  aqui dentro nada depende do aparelho.
//
//  ESTÉTICA: fliperama cyberpunk em pixel art. O truque que faz o "pixel" é
//  um só: o canvas interno tem METADE da resolução lógica (PIX = 0.5) e o CSS
//  estica com `image-rendering: pixelated`. Tudo o que se desenha — curvas,
//  brilhos, texto — rasteriza em 200×438 e vira bloco ao ser ampliado 4–6×
//  no celular. Não há sprite nenhum: é geometria desenhada grossa.
//
//  Por cima disso, scanlines de CRT (um padrão de 3 px repetido) e neon feito
//  com shadowBlur. O blur do canvas ignora a transformação de escala, então
//  os valores de brilho aqui estão em pixels do raster, não da mesa.

'use strict';

const HUD_ALTURA = 96;
const MESA_LARGURA = 400;
const MESA_ALTURA = 780;
const TELA_LARGURA = MESA_LARGURA;
const TELA_ALTURA = HUD_ALTURA + MESA_ALTURA;

// Metade da resolução: o pixel de propósito.
const PIX = 0.5;

// Paleta neon sobre roxo quase preto. Poucas cores, cada uma com um papel:
// ciano é estrutura, magenta é o que rebate, verde ácido é objetivo, amarelo
// é prêmio, roxo é a doca.
const COR = {
  fundo0: '#030008',
  ciano: '#00e5ff',
  magenta: '#ff2bd6',
  roxo: '#b26bff',
  verde: '#39ff14',
  amarelo: '#ffe600',
  moldura: '#00e5ff',
  funil: '#00b3cc',
  sling: '#ff2bd6',
  poste: '#7a6bd9',
  alvo: '#39ff14',
  alvoApagado: '#0f3517',
  rolote: '#2b7d8f',
  roloteAceso: '#ffe600',
  buraco: '#120a20',
  buracoAro: '#b26bff',
  flipper: '#eafcff',
  flipperBase: '#00e5ff',
  bola: '#ffffff',
  texto: '#d8f4ff',
  textoFraco: '#44578c',
  destaque: '#ffe600',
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
  const tons = ['200,225,255', '0,229,255', '255,43,214'];
  const estrelas = [];
  for (let i = 0; i < 80; i++) {
    estrelas.push({
      x: proximo() * MESA_LARGURA,
      y: proximo() * MESA_ALTURA,
      r: 0.6 + proximo() * 1.4,
      tom: tons[i % 3],
      brilho: 0.15 + proximo() * 0.5,
      fase: proximo() * Math.PI * 2,
    });
  }
  return estrelas;
}

const ESTRELAS = gerarEstrelas();

// Faixas do céu, de cima para baixo. Degradê em BANDAS discretas, não
// contínuo: a banda é o que lê como era 16/32 bits.
const BANDAS = ['#150433', '#100327', '#0b021d', '#070114', '#04010c'];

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
  canvas.width = Math.round(TELA_LARGURA * PIX);
  canvas.height = Math.round(TELA_ALTURA * PIX);
  this.tempo = 0;
  // Rastro da bola: as últimas posições. É o que dá leitura de velocidade
  // numa bola de 18 px que atravessa a tela em três quadros.
  this.rastros = new Map();

  // Scanlines: um padrão de 1×3 com a terceira linha escura. Construído uma
  // vez; aplicá-lo é um fillRect só por quadro.
  const p = document.createElement('canvas');
  p.width = 1; p.height = 3;
  const pc = p.getContext('2d');
  pc.fillStyle = 'rgba(0,0,0,0.30)';
  pc.fillRect(0, 2, 1, 1);
  this.scan = this.ctx.createPattern(p, 'repeat');
}

/// Fonte única do jogo. Monoespaçada e GRANDE de propósito: no raster de
/// meia resolução uma fonte de 10 px viraria 5 px de verdade, e texto de
/// 5 px não é pixel art, é mingau. O menor tamanho usado aqui é 14.
function fonte(px) {
  return 'bold ' + px + 'px ui-monospace, Menlo, Consolas, monospace';
}

Desenho.prototype.quadro = function (jogo, efeitos, dt) {
  const ctx = this.ctx;
  this.tempo += dt;

  ctx.setTransform(PIX, 0, 0, PIX, 0, 0);
  ctx.imageSmoothingEnabled = false;
  ctx.fillStyle = COR.fundo0;
  ctx.fillRect(0, 0, TELA_LARGURA, TELA_ALTURA);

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

  // CRT por cima de tudo, inclusive da HUD, em espaço do raster.
  ctx.setTransform(1, 0, 0, 1, 0, 0);
  ctx.fillStyle = this.scan;
  ctx.fillRect(0, 0, this.canvas.width, this.canvas.height);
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

  ctx.save();
  this.contornoDaMesa();
  ctx.clip();

  // Céu em bandas.
  const altura = MESA_ALTURA / BANDAS.length;
  for (let i = 0; i < BANDAS.length; i++) {
    ctx.fillStyle = BANDAS[i];
    ctx.fillRect(0, i * altura, MESA_LARGURA, altura + 1);
  }

  // Grade de chão tron, bem apagada: estrutura sem disputar com a bola.
  ctx.strokeStyle = 'rgba(0,229,255,0.06)';
  ctx.lineWidth = 1;
  ctx.beginPath();
  for (let x = 40; x < MESA_LARGURA; x += 40) {
    ctx.moveTo(x, 0); ctx.lineTo(x, MESA_ALTURA);
  }
  for (let y = 40; y < MESA_ALTURA; y += 40) {
    ctx.moveTo(0, y); ctx.lineTo(MESA_LARGURA, y);
  }
  ctx.stroke();

  for (const e of ESTRELAS) {
    const p = e.brilho * (0.72 + 0.28 * Math.sin(this.tempo * 1.4 + e.fase));
    ctx.fillStyle = 'rgba(' + e.tom + ',' + p.toFixed(3) + ')';
    ctx.fillRect(e.x, e.y, e.r * 2, e.r * 2);   // estrela QUADRADA: pixel
  }

  // Halo do ninho de cogumelos, para o olho achar o alvo principal.
  const halo = ctx.createRadialGradient(250, 272, 10, 250, 272, 130);
  halo.addColorStop(0, 'rgba(255,43,214,0.10)');
  halo.addColorStop(1, 'rgba(255,43,214,0)');
  ctx.fillStyle = halo;
  ctx.fillRect(100, 130, 300, 290);

  // Calha do lançador: um tom próprio, senão ela some no fundo e a barra de
  // força fica solta no vazio.
  ctx.fillStyle = 'rgba(0,229,255,0.05)';
  ctx.fillRect(348, 236, 34, 490);

  // O RALO. Sem isto o fundo da mesa é um retângulo preto e nada diz que a
  // bola ali está perdida — e é a única informação que o jogador precisa ter
  // sem pensar.
  const ralo = ctx.createLinearGradient(0, 640, 0, 740);
  ralo.addColorStop(0, 'rgba(255,43,214,0)');
  ralo.addColorStop(1, 'rgba(255,43,214,0.18)');
  ctx.fillStyle = ralo;
  ctx.fillRect(0, 640, MESA_LARGURA, 100);

  ctx.strokeStyle = 'rgba(255,43,214,0.5)';
  ctx.lineWidth = 2;
  ctx.setLineDash([8, 7]);
  ctx.lineDashOffset = this.tempo * 10;
  ctx.beginPath();
  ctx.moveTo(20, 726);
  ctx.lineTo(340, 726);
  ctx.stroke();
  ctx.setLineDash([]);

  ctx.restore();

  // Borda do tabuleiro em neon ciano.
  this.contornoDaMesa();
  ctx.strokeStyle = COR.ciano;
  ctx.lineWidth = 3;
  ctx.shadowColor = COR.ciano;
  ctx.shadowBlur = 7;
  ctx.stroke();
  ctx.shadowBlur = 0;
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
    ctx.fillStyle = '#1b0524';
    ctx.fill();
  }

  // --- peças estruturais ---
  for (const peca of mesa.pecas) {
    if (peca.tipo === 'arco') {
      const cor = peca.id === 'funil' ? COR.funil : COR.moldura;
      ctx.strokeStyle = cor;
      ctx.lineWidth = peca.id === 'funil' ? 5 : 6;
      ctx.lineCap = 'round';
      ctx.shadowColor = cor;
      ctx.shadowBlur = 6;
      ctx.beginPath();
      ctx.arc(peca.centro.x, peca.centro.y, peca.raio,
              peca.anguloInicial, peca.anguloFinal);
      ctx.stroke();
      ctx.shadowBlur = 0;
      continue;
    }

    if (peca.tipo === 'segmento') {
      if (peca.id && peca.id.startsWith('alvo')) continue;   // desenhados depois
      this.segmento(peca);
      continue;
    }

    if (peca.tipo === 'circulo') {
      if (peca.id === 'cogumelo') continue;                  // desenhados depois
      const cor = peca.id === 'poste' ? COR.poste : '#ff9adf';
      ctx.fillStyle = cor;
      ctx.shadowColor = cor;
      ctx.shadowBlur = 4;
      ctx.beginPath();
      ctx.arc(peca.centro.x, peca.centro.y, peca.raio, 0, Math.PI * 2);
      ctx.fill();
      ctx.shadowBlur = 0;
      ctx.fillStyle = 'rgba(255,255,255,0.6)';
      ctx.fillRect(peca.centro.x - 2, peca.centro.y - 2, 2, 2);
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
  let cor = '#144a5e', largura = 5, brilho = 0;
  if (peca.impulso) { cor = COR.sling; largura = 7; brilho = 8; }
  else if (peca.id === 'portinhola') { cor = '#1f6f8f'; largura = 3; }
  else if (peca.id === 'calha') { cor = '#0e2f4f'; largura = 5; }
  else if (peca.id === 'moldura') { cor = '#155e77'; largura = 5; }

  ctx.strokeStyle = cor;
  ctx.lineWidth = largura;
  ctx.lineCap = 'round';
  if (brilho) { ctx.shadowColor = cor; ctx.shadowBlur = brilho; }
  ctx.beginPath();
  ctx.moveTo(peca.a.x, peca.a.y);
  ctx.lineTo(peca.b.x, peca.b.y);
  ctx.stroke();
  ctx.shadowBlur = 0;

  // Filete branco no meio da face que chuta: lê como corda esticada.
  if (peca.impulso) {
    ctx.strokeStyle = 'rgba(255,255,255,0.55)';
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.moveTo(peca.a.x, peca.a.y);
    ctx.lineTo(peca.b.x, peca.b.y);
    ctx.stroke();
  }
};

Desenho.prototype.cogumelos = function (mesa) {
  const ctx = this.ctx;
  for (const peca of mesa.pecas) {
    if (peca.id !== 'cogumelo') continue;
    const c = peca.centro;
    const pulso = 0.5 + 0.5 * Math.sin(this.tempo * 3 + c.x * 0.05);

    // Corpo escuro com dois anéis de neon: magenta fora, ciano dentro.
    ctx.fillStyle = '#22042b';
    ctx.beginPath();
    ctx.arc(c.x, c.y, peca.raio, 0, Math.PI * 2);
    ctx.fill();

    ctx.strokeStyle = COR.magenta;
    ctx.lineWidth = 3;
    ctx.shadowColor = COR.magenta;
    ctx.shadowBlur = 9;
    ctx.beginPath();
    ctx.arc(c.x, c.y, peca.raio, 0, Math.PI * 2);
    ctx.stroke();
    ctx.shadowBlur = 0;

    ctx.strokeStyle = 'rgba(0,229,255,' + (0.35 + pulso * 0.6).toFixed(2) + ')';
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.arc(c.x, c.y, peca.raio - 6, 0, Math.PI * 2);
    ctx.stroke();

    ctx.fillStyle = '#ffffff';
    ctx.fillRect(c.x - 3, c.y - 3, 6, 6);        // núcleo QUADRADO: pixel
  }
};

Desenho.prototype.alvos = function (mesa) {
  const ctx = this.ctx;
  for (const alvo of mesa.alvos) {
    ctx.strokeStyle = alvo.ativo ? COR.alvo : COR.alvoApagado;
    ctx.lineWidth = alvo.ativo ? 8 : 4;
    ctx.lineCap = 'butt';                        // ponta reta: tijolo, não bastão
    if (alvo.ativo) {
      ctx.shadowColor = COR.alvo;
      ctx.shadowBlur = 8;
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
    const cor = r.aceso ? COR.roloteAceso : COR.rolote;
    ctx.strokeStyle = cor;
    ctx.lineWidth = 2;
    if (r.aceso) { ctx.shadowColor = cor; ctx.shadowBlur = 10; }
    ctx.beginPath();
    ctx.arc(r.x, r.y, r.raio, 0, Math.PI * 2);
    ctx.stroke();
    ctx.shadowBlur = 0;

    ctx.fillStyle = cor;
    ctx.font = fonte(16);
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
  campo.addColorStop(0, 'rgba(178,107,255,0.06)');
  campo.addColorStop(1, 'rgba(178,107,255,0.22)');
  ctx.fillStyle = campo;
  ctx.beginPath();
  ctx.arc(b.x, b.y, b.raio, 0, Math.PI * 2);
  ctx.fill();

  ctx.strokeStyle = 'rgba(178,107,255,0.7)';
  ctx.lineWidth = 1.5;
  ctx.setLineDash([5, 5]);
  ctx.lineDashOffset = -this.tempo * 14;
  ctx.beginPath();
  ctx.arc(b.x, b.y, b.raio, 0, Math.PI * 2);
  ctx.stroke();
  ctx.setLineDash([]);

  // A boca em si, no meio do campo.
  const bocaR = 15;
  ctx.fillStyle = '#000';
  ctx.beginPath();
  ctx.arc(b.x, b.y, bocaR + 4, 0, Math.PI * 2);
  ctx.fill();

  ctx.strokeStyle = COR.buracoAro;
  ctx.lineWidth = 2;
  ctx.shadowColor = COR.buracoAro;
  ctx.shadowBlur = 8;
  ctx.beginPath();
  ctx.arc(b.x, b.y, bocaR, 0, Math.PI * 2);
  ctx.stroke();
  ctx.shadowBlur = 0;
};

Desenho.prototype.flippers = function (mesa) {
  const ctx = this.ctx;
  for (const f of mesa.flippers) {
    const ponta = Fisica.pontaDoFlipper(f);
    ctx.lineCap = 'round';

    ctx.strokeStyle = COR.flipperBase;
    ctx.lineWidth = f.raio * 2 + 4;
    ctx.shadowColor = COR.ciano;
    ctx.shadowBlur = 8;
    ctx.beginPath();
    ctx.moveTo(f.pivo.x, f.pivo.y);
    ctx.lineTo(ponta.x, ponta.y);
    ctx.stroke();
    ctx.shadowBlur = 0;

    ctx.strokeStyle = COR.flipper;
    ctx.lineWidth = f.raio * 2 - 3;
    ctx.beginPath();
    ctx.moveTo(f.pivo.x, f.pivo.y);
    ctx.lineTo(ponta.x, ponta.y);
    ctx.stroke();

    ctx.fillStyle = COR.magenta;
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

  ctx.strokeStyle = '#5a1060';
  ctx.lineWidth = 12;
  ctx.lineCap = 'round';
  ctx.beginPath();
  ctx.moveTo(c.x, 716);
  ctx.lineTo(c.x, topo);
  ctx.stroke();
  ctx.strokeStyle = COR.magenta;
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
    g.addColorStop(0, COR.magenta);
    g.addColorStop(1, COR.amarelo);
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
      const a = (k + 1) / rastro.length * 0.35;
      ctx.fillStyle = 'rgba(0,229,255,' + a.toFixed(3) + ')';
      ctx.beginPath();
      ctx.arc(rastro[k].x, rastro[k].y, b.raio * (0.4 + 0.6 * k / rastro.length),
              0, Math.PI * 2);
      ctx.fill();
    }

    ctx.fillStyle = COR.bola;
    ctx.shadowColor = COR.ciano;
    ctx.shadowBlur = 9;
    ctx.beginPath();
    ctx.arc(b.p.x, b.p.y, b.raio, 0, Math.PI * 2);
    ctx.fill();
    ctx.shadowBlur = 0;
    // Reflexo quadrado, deslocado: a "luz do teto" do fliperama.
    ctx.fillStyle = 'rgba(0,229,255,0.8)';
    ctx.fillRect(b.p.x - 4, b.p.y - 5, 3, 3);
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

  ctx.font = fonte(16);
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
  ctx.font = fonte(20);
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  const largura = ctx.measureText(jogo.mensagem).width + 28;

  ctx.fillStyle = 'rgba(3,0,10,0.88)';
  ctx.fillRect(MESA_LARGURA / 2 - largura / 2, y - 20, largura, 40);
  ctx.strokeStyle = COR.magenta;
  ctx.lineWidth = 2;
  ctx.shadowColor = COR.magenta;
  ctx.shadowBlur = 8;
  ctx.strokeRect(MESA_LARGURA / 2 - largura / 2, y - 20, largura, 40);
  ctx.shadowBlur = 0;

  ctx.fillStyle = COR.destaque;
  ctx.fillText(jogo.mensagem, MESA_LARGURA / 2, y + 1);
};

// ---------------------------------------------------------------------------

Desenho.prototype.hud = function (jogo) {
  const ctx = this.ctx;
  ctx.fillStyle = '#050010';
  ctx.fillRect(0, 0, TELA_LARGURA, HUD_ALTURA);

  // Dupla linha de neon separando HUD e mesa, como o teto do fliperama.
  ctx.fillStyle = COR.magenta;
  ctx.shadowColor = COR.magenta;
  ctx.shadowBlur = 6;
  ctx.fillRect(0, HUD_ALTURA - 4, TELA_LARGURA, 2);
  ctx.shadowBlur = 0;
  ctx.fillStyle = 'rgba(0,229,255,0.5)';
  ctx.fillRect(0, HUD_ALTURA - 1, TELA_LARGURA, 1);

  ctx.textBaseline = 'middle';

  // Título no centro, apagado: identidade, não informação.
  ctx.textAlign = 'center';
  ctx.fillStyle = '#4b1d7a';
  ctx.font = fonte(14);
  ctx.fillText('ORBITA 294', TELA_LARGURA / 2, 16);

  // Pontuação
  ctx.textAlign = 'left';
  ctx.fillStyle = COR.textoFraco;
  ctx.font = fonte(14);
  ctx.fillText('PONTOS', 14, 16);
  ctx.fillStyle = COR.texto;
  ctx.font = fonte(28);
  ctx.shadowColor = COR.ciano;
  ctx.shadowBlur = 6;
  ctx.fillText(String(jogo.pontos).padStart(6, '0'), 14, 40);
  ctx.shadowBlur = 0;

  // Patente e multiplicador
  ctx.textAlign = 'right';
  ctx.fillStyle = COR.textoFraco;
  ctx.font = fonte(14);
  ctx.fillText('PATENTE', TELA_LARGURA - 14, 16);
  ctx.fillStyle = COR.magenta;
  ctx.font = fonte(18);
  ctx.shadowColor = COR.magenta;
  ctx.shadowBlur = 6;
  ctx.fillText(jogo.patente(), TELA_LARGURA - 14, 38);
  ctx.shadowBlur = 0;

  ctx.fillStyle = COR.textoFraco;
  ctx.font = fonte(14);
  ctx.fillText('x' + jogo.multiplicador + '  BOLA ' + Math.max(1, 4 - jogo.bolasRestantes) + '/3',
               TELA_LARGURA - 14, 58);

  // Missão em curso, com a barra de prazo. É a única informação da HUD que
  // muda o que o jogador faz agora, então fica embaixo, mais perto da mesa.
  const y = 74;
  if (jogo.missaoAtual) {
    const m = jogo.missaoAtual;
    ctx.textAlign = 'left';
    ctx.fillStyle = COR.verde;
    ctx.font = fonte(16);
    ctx.fillText(m.nome + '  ' + jogo.contadorDaMissao + '/' + m.alvo, 14, y);

    const fracao = Math.max(0, jogo.tempoDaMissao / m.tempo);
    ctx.fillStyle = 'rgba(255,255,255,0.10)';
    ctx.fillRect(14, y + 11, TELA_LARGURA - 28, 4);
    ctx.fillStyle = fracao < 0.25 ? COR.magenta : COR.verde;
    ctx.fillRect(14, y + 11, (TELA_LARGURA - 28) * fracao, 4);
  } else {
    ctx.textAlign = 'left';
    ctx.fillStyle = COR.textoFraco;
    ctx.font = fonte(16);
    ctx.fillText('DOCA ROXA ABRE MISSAO', 14, y);
  }
};

// ---------------------------------------------------------------------------

const API_DESENHO = {
  Desenho, Efeitos, COR, HUD_ALTURA, TELA_LARGURA, TELA_ALTURA,
  MESA_LARGURA, MESA_ALTURA, PIX,
};

if (typeof module !== 'undefined' && module.exports) {
  module.exports = API_DESENHO;
} else if (typeof window !== 'undefined') {
  window.DesenhoPinball = API_DESENHO;
}
