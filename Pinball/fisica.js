//  fisica.js — Órbita 294
//
//  Física da bola. Sem DOM, sem canvas, sem áudio: só matemática, para poder
//  rodar no Node e ser medida (Tools/testar_pinball.js).
//
//  O problema central de um pinball não é a colisão, é a VELOCIDADE. A bola
//  chega a atravessar meia mesa num quadro de 60 Hz, e uma parede tem alguns
//  pixels de espessura — testar colisão só na posição final faz a bola
//  simplesmente passar através da parede.
//
//  A saída aqui é subdividir o passo: antes de integrar, o motor calcula
//  quantos sub-passos são necessários para que a bola nunca ande mais que uma
//  fração do próprio raio de cada vez. Com isso, nenhuma parede é pulada, sem
//  precisar de detecção contínua (que é bem mais complicada de acertar).

'use strict';

// ---------------------------------------------------------------------------
// Vetores
// ---------------------------------------------------------------------------

function vec(x, y) { return { x: x, y: y }; }
function soma(a, b) { return vec(a.x + b.x, a.y + b.y); }
function sub(a, b) { return vec(a.x - b.x, a.y - b.y); }
function escala(a, k) { return vec(a.x * k, a.y * k); }
function ponto(a, b) { return a.x * b.x + a.y * b.y; }
function comprimento(a) { return Math.hypot(a.x, a.y); }
function normaliza(a) {
  const c = Math.hypot(a.x, a.y);
  return c > 1e-9 ? vec(a.x / c, a.y / c) : vec(0, 0);
}
/// Perpendicular no sentido anti-horário.
function perp(a) { return vec(-a.y, a.x); }
function limita(v, minimo, maximo) { return Math.min(Math.max(v, minimo), maximo); }

/// Ponto do segmento AB mais próximo de P.
function pontoMaisProximoNoSegmento(p, a, b) {
  const ab = sub(b, a);
  const tamanho2 = ponto(ab, ab);
  if (tamanho2 < 1e-12) return a;
  const t = limita(ponto(sub(p, a), ab) / tamanho2, 0, 1);
  return soma(a, escala(ab, t));
}

// ---------------------------------------------------------------------------
// Peças da mesa
// ---------------------------------------------------------------------------
//
// Toda peça tem um `tipo` e devolve, quando há contato, o ponto de contato e a
// normal apontando para fora da peça (na direção onde a bola deve ficar).

/// Parede reta. `restituicao` 0 = absorve tudo, 1 = devolve tudo.
function Segmento(ax, ay, bx, by, opcoes) {
  opcoes = opcoes || {};
  return {
    tipo: 'segmento',
    a: vec(ax, ay),
    b: vec(bx, by),
    restituicao: opcoes.restituicao !== undefined ? opcoes.restituicao : 0.35,
    // Empurrão próprio da peça, para o slingshot: sem ele a bola só quicaria
    // na diagonal em vez de ser cuspida de volta para cima.
    impulso: opcoes.impulso || 0,
    ativo: opcoes.ativo !== false,
    id: opcoes.id || null,
    // Portinhola: só existe para a bola que vem num sentido. É como a mesa
    // impede a bola de voltar para a calha do lançador.
    somenteDescendo: !!opcoes.somenteDescendo,
    somenteSubindo: !!opcoes.somenteSubindo,
  };
}

/// Arco de circunferência. `paraDentro` = a bola fica do lado de dentro
/// (é o caso da curva do topo da mesa).
function Arco(cx, cy, raio, anguloInicial, anguloFinal, opcoes) {
  opcoes = opcoes || {};
  return {
    tipo: 'arco',
    centro: vec(cx, cy),
    raio: raio,
    anguloInicial: anguloInicial,
    anguloFinal: anguloFinal,
    paraDentro: opcoes.paraDentro !== false,
    restituicao: opcoes.restituicao !== undefined ? opcoes.restituicao : 0.35,
    id: opcoes.id || null,
  };
}

/// Pino ou cogumelo. `impulso` > 0 empurra a bola ativamente (bumper).
function Circulo(cx, cy, raio, opcoes) {
  opcoes = opcoes || {};
  return {
    tipo: 'circulo',
    centro: vec(cx, cy),
    raio: raio,
    restituicao: opcoes.restituicao !== undefined ? opcoes.restituicao : 0.5,
    impulso: opcoes.impulso || 0,
    id: opcoes.id || null,
  };
}

/// Flipper: uma cápsula que gira em torno do pivô.
///
/// O que faz a bola sair rápido não é a restituição, é a velocidade da
/// SUPERFÍCIE no ponto de contato: a ponta do flipper anda muito mais que a
/// base, e é isso que manda a bola para o topo da mesa.
function Flipper(pivoX, pivoY, comprimentoBraco, raio, anguloRepouso, anguloAtivo, lado) {
  return {
    tipo: 'flipper',
    pivo: vec(pivoX, pivoY),
    comprimento: comprimentoBraco,
    raio: raio,
    anguloRepouso: anguloRepouso,
    anguloAtivo: anguloAtivo,
    lado: lado,                  // 'esq' ou 'dir'
    angulo: anguloRepouso,
    velocidadeAngular: 0,
    acionado: false,
    // rad/s. Um flipper real leva ~50 ms para fechar; com 62 px de braço,
    // isso dá velocidade de ponta na casa dos 1500 px/s.
    velocidadeMaxima: 26,
    restituicao: 0.35,
  };
}

// ---------------------------------------------------------------------------
// Bola
// ---------------------------------------------------------------------------

function Bola(x, y, raio) {
  return {
    p: vec(x, y),
    v: vec(0, 0),
    raio: raio,
    presa: false,          // capturada por um saucer
    viva: true,
  };
}

// ---------------------------------------------------------------------------
// Motor
// ---------------------------------------------------------------------------

const MotorFisica = {
  gravidade: 1350,          // px/s². Mesa inclinada, não queda livre.
  atrito: 0.16,             // por segundo, atrito de rolagem do vidro/madeira
  velocidadeMaxima: 2600,   // teto de segurança: acima disso o passo explode

  /// Quantos sub-passos para que nada ande mais que 40% do raio da bola por vez.
  ///
  /// É esta conta que impede a bola de atravessar parede. Sem ela, uma bola a
  /// 2000 px/s anda 33 px num quadro de 60 Hz — três vezes o próprio raio, e
  /// passa direto por qualquer parede fina.
  ///
  /// O FLIPPER conta junto, e essa parte custou caro: a conta original olhava
  /// só a velocidade da bola. Com a bola caindo devagar dava um sub-passo por
  /// quadro, e nesse passo o flipper girava 0,22 rad — a ponta pulava 13 px,
  /// mais que o raio da bola. Resultado: o flipper varria POR CIMA da bola
  /// sem nunca encostar, e ela mal subia. O teste mostrou a bola parando em
  /// y=595, a dois palmos do próprio flipper.
  subPassos: function (mesa, bolas, dt) {
    let maiorVelocidade = 0;
    for (const b of bolas) {
      if (!b.viva || b.presa) continue;
      maiorVelocidade = Math.max(maiorVelocidade, comprimento(b.v));
    }
    if (mesa && mesa.flippers) {
      for (const f of mesa.flippers) {
        const alvo = f.acionado ? f.anguloAtivo : f.anguloRepouso;
        if (Math.abs(alvo - f.angulo) > 1e-6) {
          maiorVelocidade = Math.max(maiorVelocidade,
                                     f.velocidadeMaxima * (f.comprimento + f.raio));
        }
      }
    }
    if (maiorVelocidade < 1e-6) return 1;
    const menorRaio = bolas.length ? bolas[0].raio : 9;
    const passos = Math.ceil((maiorVelocidade * dt) / (menorRaio * 0.4));
    return limita(passos, 1, 64);
  },

  /// Avança a simulação em `dt` segundos.
  /// `aoColidir(peca, bola, forca)` é chamado a cada contato, para o jogo
  /// pontuar e tocar som — a física não sabe nada de pontuação.
  passo: function (mesa, bolas, dt, aoColidir) {
    const n = this.subPassos(mesa, bolas, dt);
    const h = dt / n;
    for (let i = 0; i < n; i++) {
      this.atualizarFlippers(mesa, h);
      for (const bola of bolas) {
        if (!bola.viva || bola.presa) continue;
        this.moverBola(mesa, bola, h, aoColidir);
      }
    }
  },

  atualizarFlippers: function (mesa, dt) {
    for (const f of mesa.flippers) {
      const alvo = f.acionado ? f.anguloAtivo : f.anguloRepouso;
      const diferenca = alvo - f.angulo;
      const passoMaximo = f.velocidadeMaxima * dt;
      if (Math.abs(diferenca) <= passoMaximo) {
        f.velocidadeAngular = diferenca / dt;
        f.angulo = alvo;
      } else {
        const sentido = Math.sign(diferenca);
        f.velocidadeAngular = sentido * f.velocidadeMaxima;
        f.angulo += sentido * passoMaximo;
      }
    }
  },

  moverBola: function (mesa, bola, dt, aoColidir) {
    // Integração: gravidade, atrito, deslocamento.
    bola.v.y += this.gravidade * dt;
    const perda = Math.max(0, 1 - this.atrito * dt);
    bola.v.x *= perda;
    bola.v.y *= perda;

    const rapidez = comprimento(bola.v);
    if (rapidez > this.velocidadeMaxima) {
      bola.v = escala(bola.v, this.velocidadeMaxima / rapidez);
    }

    bola.p.x += bola.v.x * dt;
    bola.p.y += bola.v.y * dt;

    // Resolve contra tudo. Duas passadas: uma peça pode empurrar a bola para
    // dentro de outra (canto entre parede e slingshot, por exemplo).
    for (let passada = 0; passada < 2; passada++) {
      let houveContato = false;
      for (const peca of mesa.pecas) {
        if (this.resolver(peca, bola, aoColidir)) houveContato = true;
      }
      for (const f of mesa.flippers) {
        if (this.resolverFlipper(f, bola, aoColidir)) houveContato = true;
      }
      if (!houveContato) break;
    }
  },

  /// Devolve true se houve contato.
  resolver: function (peca, bola, aoColidir) {
    let contato = null;
    let normal = null;

    if (peca.tipo === 'segmento') {
      if (!peca.ativo) return false;
      if (peca.somenteDescendo || peca.somenteSubindo) {
        // Portinhola. A primeira versão olhava só o sinal de `v.y`, e isso
        // vaza: a bola que passa raspando na horizontal com v.y = −2 acha a
        // peça inexistente e atravessa. Foi assim que 1 em 30 bolas do teste 5
        // entrou na calha por baixo.
        //
        // O critério certo é o LADO, não o eixo: `n` aponta para o lado de
        // onde a bola não pode vir. Se ela está do outro lado, a peça não
        // existe para ela; se está do lado bloqueado mas já se afasta (é o
        // lançamento, subindo pela calha), também não — senão a portinhola
        // devolveria a própria bola que acabou de passar.
        const p = normaliza(perp(sub(peca.b, peca.a)));
        const n = (peca.somenteDescendo ? p.y < 0 : p.y > 0) ? p : escala(p, -1);
        if (ponto(sub(bola.p, peca.a), n) < 0) return false;
        if (ponto(bola.v, n) > 0) return false;
      }
      contato = pontoMaisProximoNoSegmento(bola.p, peca.a, peca.b);
      const d = sub(bola.p, contato);
      const dist = comprimento(d);
      if (dist > bola.raio || dist < 1e-9) {
        // Bola exatamente sobre a linha: usa a perpendicular do segmento.
        if (dist >= 1e-9) return false;
        normal = normaliza(perp(sub(peca.b, peca.a)));
      } else {
        normal = escala(d, 1 / dist);
      }
      this.empurrar(bola, contato, normal, peca.restituicao, peca.impulso,
                    peca, aoColidir);
      return true;
    }

    if (peca.tipo === 'circulo') {
      const d = sub(bola.p, peca.centro);
      const dist = comprimento(d);
      const minimo = peca.raio + bola.raio;
      if (dist > minimo) return false;
      normal = dist > 1e-9 ? escala(d, 1 / dist) : vec(0, -1);
      contato = soma(peca.centro, escala(normal, peca.raio));
      this.empurrar(bola, contato, normal, peca.restituicao, peca.impulso,
                    peca, aoColidir);
      return true;
    }

    if (peca.tipo === 'arco') {
      const d = sub(bola.p, peca.centro);
      const dist = comprimento(d);
      if (dist < 1e-9) return false;
      const ang = Math.atan2(d.y, d.x);
      if (!anguloDentro(ang, peca.anguloInicial, peca.anguloFinal)) return false;

      // O arco é uma CASCA, não um semiplano. A distinção custou caro: com
      // `paraDentro` bastava `dist > raio - bola.raio` para haver contato, e
      // isso vale para todo ponto do lado de fora, por mais longe que esteja.
      // O arco do funil da direita tem centro em (241,510) e raio 114; a bola
      // parada na calha do lançador, em (365,660), cai dentro da fatia angular
      // dele e ficava a 194 px do centro — contato. Toda bola carregada era
      // teleportada para (309,598) no primeiro quadro, antes mesmo do
      // lançamento. A calha nunca chegou a ser usada.
      //
      // Agora só há contato se a bola encosta na casca de fato.
      if (Math.abs(dist - peca.raio) > bola.raio) return false;
      normal = peca.paraDentro ? escala(d, -1 / dist)   // aponta para o centro
                               : escala(d, 1 / dist);
      contato = soma(peca.centro, escala(normaliza(d), peca.raio));
      this.empurrar(bola, contato, normal, peca.restituicao, 0, peca, aoColidir);
      return true;
    }

    return false;
  },

  resolverFlipper: function (f, bola, aoColidir) {
    const ponta = pontaDoFlipper(f);
    const maisProximo = pontoMaisProximoNoSegmento(bola.p, f.pivo, ponta);
    const d = sub(bola.p, maisProximo);
    const dist = comprimento(d);
    const minimo = f.raio + bola.raio;
    if (dist > minimo) return false;

    const normal = dist > 1e-9 ? escala(d, 1 / dist) : vec(0, -1);
    const contato = soma(maisProximo, escala(normal, f.raio));

    // Velocidade da superfície no ponto de contato: ω × r. É o que arremessa
    // a bola — sem isto o flipper viraria só uma parede inclinada.
    const braco = sub(contato, f.pivo);
    const velocidadeSuperficie = escala(perp(braco), f.velocidadeAngular);

    this.empurrar(bola, contato, normal, f.restituicao, 0, f, aoColidir,
                  velocidadeSuperficie);
    return true;
  },

  /// Tira a bola de dentro da peça e reflete a velocidade.
  empurrar: function (bola, contato, normal, restituicao, impulso, peca,
                      aoColidir, velocidadeSuperficie) {
    // 1. separação: põe a bola encostada, nunca dentro
    bola.p = soma(contato, escala(normal, bola.raio + 0.01));

    // 2. reflexão, medida em relação à superfície (que pode estar se movendo)
    const vs = velocidadeSuperficie || vec(0, 0);
    const relativa = sub(bola.v, vs);
    const componenteNormal = ponto(relativa, normal);

    // Já indo embora: nada a fazer além da separação.
    if (componenteNormal > 0) {
      if (aoColidir) aoColidir(peca, bola, 0);
      return;
    }

    const refletida = sub(relativa, escala(normal, (1 + restituicao) * componenteNormal));
    bola.v = soma(refletida, vs);

    // 3. impulso próprio da peça (cogumelo)
    if (impulso > 0) bola.v = soma(bola.v, escala(normal, impulso));

    if (aoColidir) aoColidir(peca, bola, Math.abs(componenteNormal));
  },
};

/// Ponta do flipper, dado o ângulo atual.
function pontaDoFlipper(f) {
  return vec(f.pivo.x + Math.cos(f.angulo) * f.comprimento,
             f.pivo.y + Math.sin(f.angulo) * f.comprimento);
}

/// Um ângulo está dentro do arco? Normaliza tudo para [0, 2π).
function anguloDentro(ang, inicio, fim) {
  const dois = Math.PI * 2;
  const a = ((ang - inicio) % dois + dois) % dois;
  const largura = ((fim - inicio) % dois + dois) % dois;
  return a <= largura;
}

// ---------------------------------------------------------------------------
// Exportação
// ---------------------------------------------------------------------------

const API = {
  vec, soma, sub, escala, ponto, comprimento, normaliza, perp, limita,
  pontoMaisProximoNoSegmento, anguloDentro,
  Segmento, Arco, Circulo, Flipper, Bola,
  MotorFisica, pontaDoFlipper,
};

if (typeof module !== 'undefined' && module.exports) {
  module.exports = API;                       // Node, para os testes
} else if (typeof window !== 'undefined') {
  window.Fisica = API;                        // navegador
}
