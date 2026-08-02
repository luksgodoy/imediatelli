//  som.js — Órbita 294
//
//  Todo o som é sintetizado na hora, com Web Audio. Nenhum arquivo: o jogo
//  inteiro tem que caber num HTML só, e um pacote de amostras de pinball
//  pesaria mais que o resto somado.
//
//  Um pinball é percussão: o que se ouve é metal sendo golpeado. Isso se faz
//  com ruído filtrado (a batida) mais um pedaço de tom que cai rápido (o
//  corpo). Osciladores puros soam a videogame de 1980, ruído puro soa a
//  estática; a mistura é que soa a mesa.
//
//  Regra que vale para tudo aqui: nada de nó guardado entre eventos. Cada
//  pancada cria seus nós, agenda o envelope e some. O navegador coleta.

'use strict';

function Som() {
  this.ctx = null;
  this.mestre = null;
  this.ligado = true;
  this.ultimoParede = 0;
  this.bufferRuido = null;
}

/// Só pode ser chamado de dentro de um gesto do usuário — é a regra dos
/// navegadores para autoplay, e no iPhone ela é levada a sério.
Som.prototype.acordar = function () {
  if (this.ctx) {
    if (this.ctx.state === 'suspended') this.ctx.resume();
    return;
  }
  const AC = window.AudioContext || window.webkitAudioContext;
  if (!AC) { this.ligado = false; return; }
  this.ctx = new AC();
  this.mestre = this.ctx.createGain();
  this.mestre.gain.value = 0.5;

  // Um compressor no fim da cadeia. Em multibola três eventos caem no mesmo
  // milissegundo e a soma estoura; sem ele o estouro vira estalo.
  const comp = this.ctx.createDynamicsCompressor();
  comp.threshold.value = -14;
  comp.ratio.value = 6;
  comp.attack.value = 0.003;
  comp.release.value = 0.12;
  this.mestre.connect(comp);
  comp.connect(this.ctx.destination);

  // Um segundo de ruído branco, gerado uma vez e reaproveitado em todas as
  // pancadas. Gerar ruído a cada evento seria alocar 44 mil floats por batida.
  const n = this.ctx.sampleRate;
  this.bufferRuido = this.ctx.createBuffer(1, n, n);
  const dados = this.bufferRuido.getChannelData(0);
  let s = 1234567;
  for (let i = 0; i < n; i++) {
    s = (s * 1664525 + 1013904223) >>> 0;
    dados[i] = (s / 2147483648) - 1;
  }
};

Som.prototype.alternar = function () {
  this.ligado = !this.ligado;
  if (this.mestre) {
    this.mestre.gain.value = this.ligado ? 0.5 : 0;
  }
  return this.ligado;
};

/// Batida: ruído filtrado com envelope curto.
Som.prototype.pancada = function (freq, duracao, ganho, q) {
  if (!this.ctx || !this.ligado) return;
  const t = this.ctx.currentTime;
  const fonte = this.ctx.createBufferSource();
  fonte.buffer = this.bufferRuido;
  fonte.loop = true;
  fonte.playbackRate.value = 0.8 + Math.random() * 0.4;

  const filtro = this.ctx.createBiquadFilter();
  filtro.type = 'bandpass';
  filtro.frequency.value = freq;
  filtro.Q.value = q === undefined ? 3 : q;

  const g = this.ctx.createGain();
  g.gain.setValueAtTime(0, t);
  g.gain.linearRampToValueAtTime(ganho, t + 0.004);
  g.gain.exponentialRampToValueAtTime(0.0008, t + duracao);

  fonte.connect(filtro); filtro.connect(g); g.connect(this.mestre);
  fonte.start(t);
  fonte.stop(t + duracao + 0.02);
};

/// Corpo: tom que cai. `de` e `para` em Hz.
Som.prototype.tom = function (de, para, duracao, ganho, forma) {
  if (!this.ctx || !this.ligado) return;
  const t = this.ctx.currentTime;
  const o = this.ctx.createOscillator();
  o.type = forma || 'triangle';
  o.frequency.setValueAtTime(de, t);
  o.frequency.exponentialRampToValueAtTime(Math.max(20, para), t + duracao);

  const g = this.ctx.createGain();
  g.gain.setValueAtTime(0, t);
  g.gain.linearRampToValueAtTime(ganho, t + 0.006);
  g.gain.exponentialRampToValueAtTime(0.0008, t + duracao);

  o.connect(g); g.connect(this.mestre);
  o.start(t);
  o.stop(t + duracao + 0.02);
};

/// Sequência de notas, para as fanfarras.
Som.prototype.arpejo = function (notas, passo, duracao, ganho, forma) {
  if (!this.ctx || !this.ligado) return;
  const t0 = this.ctx.currentTime;
  for (let i = 0; i < notas.length; i++) {
    const o = this.ctx.createOscillator();
    o.type = forma || 'square';
    o.frequency.value = notas[i];
    const g = this.ctx.createGain();
    const t = t0 + i * passo;
    g.gain.setValueAtTime(0, t);
    g.gain.linearRampToValueAtTime(ganho, t + 0.01);
    g.gain.exponentialRampToValueAtTime(0.0008, t + duracao);
    o.connect(g); g.connect(this.mestre);
    o.start(t);
    o.stop(t + duracao + 0.02);
  }
};

/// Traduz um evento do jogo em som. O jogo não sabe nada de áudio: manda o
/// evento e este arquivo decide o que isso soa.
Som.prototype.evento = function (e) {
  if (!this.ctx || !this.ligado) return;
  const forca = e.forca || 0;

  switch (e.tipo) {
    case 'lancamento':
      this.tom(160, 70, 0.22, 0.16, 'sawtooth');
      this.pancada(900, 0.14, 0.12);
      break;

    case 'cogumelo':
      // O "pop". Tom agudo caindo rápido, com a batida por cima.
      this.tom(720 + Math.random() * 180, 190, 0.13, 0.20, 'square');
      this.pancada(2400, 0.07, 0.16, 5);
      break;

    case 'sling':
      this.tom(430, 150, 0.09, 0.16, 'sawtooth');
      this.pancada(1700, 0.06, 0.13, 4);
      break;

    case 'alvo':
      this.tom(880 + e.indice * 110, 620, 0.10, 0.15, 'triangle');
      this.pancada(3200, 0.05, 0.10, 6);
      break;

    case 'banco_completo':
      this.arpejo([523, 659, 784, 1047], 0.06, 0.20, 0.13);
      break;

    case 'rolote':
      this.tom(1320, 1320, 0.07, 0.10, 'sine');
      break;

    case 'rolote_completo':
      this.arpejo([659, 784, 988, 1319, 1568], 0.07, 0.26, 0.13);
      break;

    case 'buraco':
      this.tom(300, 900, 0.26, 0.13, 'sine');
      break;

    case 'missao_inicio':
      this.arpejo([392, 523, 659], 0.10, 0.30, 0.12, 'triangle');
      break;

    case 'missao_fim':
      if (e.sucesso) this.arpejo([523, 659, 784, 1047, 1319], 0.08, 0.32, 0.14);
      else this.arpejo([392, 349, 294], 0.11, 0.28, 0.10, 'sawtooth');
      break;

    case 'multibola':
      this.arpejo([262, 330, 392, 523, 659, 784], 0.05, 0.35, 0.13);
      break;

    case 'dreno':
      this.tom(220, 55, 0.5, 0.14, 'sawtooth');
      break;

    case 'fim':
      this.arpejo([392, 330, 262, 196], 0.16, 0.5, 0.14, 'triangle');
      break;

    case 'empurrao':
      this.pancada(140, 0.16, 0.16, 1.2);
      break;

    case 'parede': {
      // A bola bate em parede o tempo todo. Sem um limite de taxa isto vira
      // um zumbido contínuo, e o som deixa de informar qualquer coisa.
      const agora = this.ctx.currentTime;
      if (agora - this.ultimoParede < 0.045) return;
      this.ultimoParede = agora;
      const g = Math.min(0.10, forca / 14000);
      this.pancada(300 + Math.random() * 500, 0.05, g, 1.6);
      break;
    }
  }
};

if (typeof window !== 'undefined') window.SomPinball = { Som: Som };
