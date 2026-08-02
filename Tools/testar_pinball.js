//  testar_pinball.js — Órbita 294
//
//  Roda a mesa no Node e mede. É a razão de a física estar num .js sem DOM:
//  num pinball, o que quebra não é a compilação, é a bola atravessar a parede,
//  ficar presa num canto ou a mesa ser injogável. Nada disso aparece lendo o
//  código, e uma prévia desenhada também não responde.
//
//  Uso:
//      node Tools/testar_pinball.js

'use strict';

const path = require('path');
const F = require(path.join(__dirname, '..', 'Pinball', 'fisica.js'));
const M = require(path.join(__dirname, '..', 'Pinball', 'mesa.js'));

const DT = 1 / 120;          // o jogo roda em passo fixo de 120 Hz

let falhas = 0;

function ok(condicao, mensagem) {
  console.log((condicao ? '  ok     ' : '  FALHA  ') + mensagem);
  if (!condicao) falhas++;
  return condicao;
}

/// Gerador reproduzível, para uma falha poder ser repetida.
function rnd(semente) {
  let s = semente >>> 0;
  return function () {
    s = (s * 1664525 + 1013904223) >>> 0;
    return s / 4294967296;
  };
}

/// A bola está dentro da mesa?
///
/// Esta é a verificação central: se alguma vez sair, a física deixou a bola
/// atravessar uma parede.
function dentroDaMesa(bola) {
  const folga = 6;
  if (!isFinite(bola.p.x) || !isFinite(bola.p.y)) return false;
  if (bola.p.x < 18 - folga || bola.p.x > 382 + folga) return false;
  if (bola.p.y < 8 - folga || bola.p.y > M.ALTURA) return false;
  // Na metade de cima, o limite é o arco, não a caixa.
  if (bola.p.y < 190) {
    const d = Math.hypot(bola.p.x - 200, bola.p.y - 190);
    if (d > 182 + folga) return false;
  }
  return true;
}

// ---------------------------------------------------------------------------

function teste1_lancamento() {
  console.log('\n1. O lancamento leva a bola da calha ao campo');
  let chegaram = 0;
  const total = 40;
  for (let k = 0; k < total; k++) {
    const jogo = new M.Jogo({});
    jogo.carregarLancador();
    jogo.forcaDoLancador = 0.55 + (k / total) * 0.45;   // metade a cheio
    jogo.soltarLancador();

    let entrouNoCampo = false;
    for (let i = 0; i < 120 * 6; i++) {
      jogo.passo(DT);
      const b = jogo.bolas[0];
      if (!b) break;
      if (b.x < 0) break;
      if (b.p.x < 340) entrouNoCampo = true;
      if (!dentroDaMesa(b)) {
        return ok(false, `bola saiu da mesa no lancamento (forca ${jogo.forcaDoLancador.toFixed(2)})`);
      }
    }
    if (entrouNoCampo) chegaram++;
  }
  ok(chegaram === total,
     `${chegaram}/${total} lancamentos entraram no campo (com forca de 55% a 100%)`);

  // Força mínima não deve conseguir dar a volta — senão o lançador não tem
  // graduação nenhuma e tanto faz puxar pouco ou muito.
  const fraco = new M.Jogo({});
  fraco.carregarLancador();
  fraco.forcaDoLancador = 0;
  fraco.soltarLancador();
  let subiuPouco = true;
  for (let i = 0; i < 120 * 4; i++) {
    fraco.passo(DT);
    if (fraco.bolas[0] && fraco.bolas[0].p.x < 340) subiuPouco = false;
  }
  ok(subiuPouco, 'com forca zero a bola nao da a volta (o lancador gradua)');
}

function teste2_paredes() {
  console.log('\n2. A bola nunca atravessa parede, mesmo em velocidade absurda');
  const aleatorio = rnd(20260728);
  let piorPosicao = null;
  let quadros = 0;

  for (let k = 0; k < 60; k++) {
    const mesa = M.criarMesa();
    // Nasce em ponto aleatorio do campo, com velocidade no teto do motor.
    const bola = F.Bola(60 + aleatorio() * 260, 250 + aleatorio() * 300, mesa.raioBola);
    const ang = aleatorio() * Math.PI * 2;
    const vel = 2000 + aleatorio() * 600;
    bola.v = F.vec(Math.cos(ang) * vel, Math.sin(ang) * vel);
    const bolas = [bola];

    for (let i = 0; i < 120 * 8; i++) {
      // Flippers batendo sem parar: é o caso pior, a bola leva pancada forte
      // exatamente onde a geometria é mais apertada.
      for (const f of mesa.flippers) f.acionado = (i % 24) < 12;
      F.MotorFisica.passo(mesa, bolas, DT, null);
      quadros++;
      if (bola.p.y > M.LINHA_DE_DRENO) break;      // drenou, tudo bem
      if (!dentroDaMesa(bola)) {
        piorPosicao = { k, i, x: bola.p.x, y: bola.p.y,
                        v: F.comprimento(bola.v) };
        break;
      }
    }
    if (piorPosicao) break;
  }

  ok(piorPosicao === null,
     piorPosicao
       ? `escapou em (${piorPosicao.x.toFixed(0)}, ${piorPosicao.y.toFixed(0)}) ` +
         `a ${piorPosicao.v.toFixed(0)} px/s`
       : `${quadros} quadros simulados a 2000-2600 px/s, nenhuma fuga`);
}

function teste3_semTravar() {
  console.log('\n3. A bola nao fica presa em canto');

  // Este teste era 30 largadas em posicao aleatoria, e nao achou NADA — nem a
  // portinhola horizontal onde a bola morava 92% do tempo, nem o teto reto do
  // buraco de missao. Quem achou as duas foi a simulacao de partida, por
  // acidente.
  //
  // A razao e que o defeito nao e "um canto ruim em algum lugar", e uma classe:
  // toda superficie HORIZONTAL virada para cima e uma prateleira, e a bola sem
  // energia fica ali para sempre. Trinta pontos ao acaso passam longe delas.
  //
  // Agora a mesa e varrida inteira: a bola e largada parada de cada ponto de
  // uma grade de 16 px e tem 8 s para chegar ao ralo ou continuar se movendo.
  // Cada ponto e testado com tres empurroes laterais, e so conta como preso se
  // PELO MENOS DOIS pararem. Os dois numeros foram calibrados injetando de
  // volta os defeitos que a mesa ja teve e vendo o teste acusar cada um:
  //
  // - Exigir os tres deixava passar a portinhola horizontal. Numa prateleira, a
  //   bola empurrada PARA FORA da borda desliza e cai; so dois dos tres casos
  //   ficam presos.
  // - Exigir um so acusava equilibrio de medida zero: a bola no alto exato de
  //   um poste de 6 px, que existe na matematica e nunca numa mesa. Perturbada
  //   para qualquer lado ela rola — 1 de 3.
  //
  // O empurrao e pequeno (10 px/s) porque precisa ficar ABAIXO do limite de
  // parada: com 45 px/s a bola atravessava a prateleira inteira em velocidade
  // de "esta se movendo" e o defeito sumia da conta.
  const PASSO_DA_GRADE = 16;
  const NUDGES = [-10, 0, 10];
  const PRESO_SE = 2;
  const mesa = M.criarMesa();
  const presas = [];
  let piorParada = 0;
  let largadas = 0;

  /// Ponto dentro de um poligono (o miolo maciço das peças) — ali nao ha
  /// espaco jogavel, e largar a bola dentro nao diz nada sobre a mesa.
  function dentroDeSolido(x, y) {
    for (const poli of mesa.solidos) {
      let dentro = false;
      for (let i = 0, j = poli.length - 1; i < poli.length; j = i++) {
        const [xi, yi] = poli[i], [xj, yj] = poli[j];
        if ((yi > y) !== (yj > y) &&
            x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) dentro = !dentro;
      }
      if (dentro) return true;
    }
    return false;
  }

  for (let x = 30; x <= 370; x += PASSO_DA_GRADE) {
    for (let y = 30; y <= 700; y += PASSO_DA_GRADE) {
      // A calha do lancador esta fora: ali ficar parado e o certo.
      if (x > 344 && y > 230) continue;
      if (dentroDeSolido(x, y)) continue;
      largadas++;

      let paradasNoPonto = 0;
      let ondeParou = null;
      for (const nudge of NUDGES) {
        const bola = F.Bola(x, y, mesa.raioBola);
        bola.v = F.vec(nudge, 0);
        const bolas = [bola];
        let paradaSeguida = 0;

        for (let i = 0; i < 120 * 8; i++) {
          F.MotorFisica.passo(mesa, bolas, DT, null);
          if (bola.p.y > M.LINHA_DE_DRENO) break;
          if (!isFinite(bola.p.x) || !isFinite(bola.p.y)) {
            paradasNoPonto = NUDGES.length;
            ondeParou = { x: NaN, y: NaN };
            break;
          }
          const naCalha = bola.p.x > 344 && bola.p.y > 230;
          if (!naCalha && F.comprimento(bola.v) < 22) {
            paradaSeguida++;
            piorParada = Math.max(piorParada, paradaSeguida);
            if (paradaSeguida > 120 * 3) {
              paradasNoPonto++;
              ondeParou = { x: bola.p.x, y: bola.p.y };
              break;
            }
          } else {
            paradaSeguida = 0;
          }
        }
      }
      if (paradasNoPonto >= PRESO_SE) {
        presas.push({ x: x, y: y, onde: ondeParou });
      }
    }
  }

  if (presas.length) {
    const p = presas[0];
    console.log(`         primeiras: ` + presas.slice(0, 5).map(function (q) {
      return `(${q.x},${q.y})->(${q.onde.x.toFixed(0)},${q.onde.y.toFixed(0)})`;
    }).join(' '));
  }
  ok(presas.length === 0,
     `${largadas} largadas em grade de ${PASSO_DA_GRADE} px: ${presas.length} ficaram presas ` +
     `(maior parada ${(piorParada / 120).toFixed(2)} s)`);
}

function teste4_flipper() {
  console.log('\n4. O flipper joga a bola para cima');
  const mesa = M.criarMesa();
  let melhores = [];

  for (let k = 0; k < 12; k++) {
    const bolas = [F.Bola(150 + k * 2, 560, mesa.raioBola)];
    bolas[0].v = F.vec(0, 120);
    let alturaMinima = 999;
    let bateu = false;

    for (let i = 0; i < 120 * 4; i++) {
      // Aciona quando a bola CHEGA, não antes. Acionar cedo demais faz ela
      // bater num flipper já parado no alto, e aí não há energia nenhuma para
      // transferir — foi assim que este teste acusou a física de um defeito
      // que era do próprio teste.
      const acionar = bolas[0].p.y > 612;
      for (const f of mesa.flippers) f.acionado = (f.lado === 'esq') && acionar;
      F.MotorFisica.passo(mesa, bolas, DT, function (peca) {
        if (peca.tipo === 'flipper') bateu = true;
      });
      if (bateu) alturaMinima = Math.min(alturaMinima, bolas[0].p.y);
      if (bolas[0].p.y > M.LINHA_DE_DRENO) break;
    }
    if (bateu) melhores.push(alturaMinima);
  }

  const media = melhores.reduce((a, b) => a + b, 0) / Math.max(melhores.length, 1);
  ok(melhores.length >= 8, `${melhores.length}/12 lancamentos acertaram o flipper`);
  ok(media < 420,
     `a bola sobe em media ate y=${media.toFixed(0)} (o campo comeca em y=190; ` +
     `menor e mais alto)`);
}

function teste5_portinhola() {
  console.log('\n5. A portinhola nao deixa a bola voltar para a calha');
  const mesa = M.criarMesa();
  let voltou = 0;
  const total = 30;
  for (let k = 0; k < total; k++) {
    // Bola caindo em cima da boca da calha, que e por onde ela tentaria voltar
    const bolas = [F.Bola(360 + (k % 5) * 4, 200, mesa.raioBola)];
    bolas[0].v = F.vec(-40 + (k % 7) * 20, 700);
    for (let i = 0; i < 120 * 3; i++) {
      F.MotorFisica.passo(mesa, bolas, DT, null);
      if (bolas[0].p.x > 350 && bolas[0].p.y > 320) { voltou++; break; }
      if (bolas[0].p.y > M.LINHA_DE_DRENO) break;
    }
  }
  ok(voltou === 0, `${voltou}/${total} bolas conseguiram descer pela calha`);
}

function teste6_partida() {
  console.log('\n6. Uma partida inteira, com um jogador simulado');

  // O jogador NAO e um oraculo: reage com atraso, erra parte das vezes e nem
  // sempre tenta. Medir com jogador perfeito escondia o comportamento real da
  // mesa — dava salto de 50 s para 4 s entre dois tamanhos de flipper
  // vizinhos, porque um oraculo ou cobre o vao ou nao cobre.
  const aleatorio = rnd(4242);
  const REACAO = 0.09;        // segundos
  const ERRO = 0.15;          // fracao de acionamentos que sai errado

  const duracoes = [];
  const pontuacoes = [];
  const eventos = {};
  let imortais = 0;

  for (let partida = 0; partida < 10; partida++) {
    const jogo = new M.Jogo({
      aoEvento: function (e) { eventos[e.tipo] = (eventos[e.tipo] || 0) + 1; },
    });
    let quadros = 0;
    let fila = [];

    while (jogo.estado !== 'fim' && quadros < 120 * 400) {
      if (jogo.estado === 'lancamento') {
        jogo.carregarLancador();
        jogo.forcaDoLancador = 0.6 + aleatorio() * 0.4;
        jogo.soltarLancador();
      }

      const b = jogo.bolas.find(function (x) { return x.viva && !x.presa; });
      if (b && b.p.y > 600 && b.p.y < 676 && b.v.y > 0 && aleatorio() < 0.5) {
        fila.push({
          em: quadros + Math.round(REACAO * 120 * (0.6 + aleatorio() * 0.8)),
          lado: b.p.x < 200 ? 'esq' : 'dir',
          acerta: aleatorio() > ERRO,
        });
      }
      let esq = false, dir = false;
      fila = fila.filter(function (a) {
        if (quadros >= a.em && quadros < a.em + 10 && a.acerta) {
          if (a.lado === 'esq') esq = true; else dir = true;
        }
        return quadros < a.em + 10;
      });
      jogo.acionarFlipper('esq', esq);
      jogo.acionarFlipper('dir', dir);

      jogo.passo(DT);
      quadros++;

      for (const bola of jogo.bolas) {
        if (bola.viva && !bola.presa && !dentroDaMesa(bola)) {
          return ok(false, `bola escapou durante a partida em ` +
                           `(${bola.p.x.toFixed(0)}, ${bola.p.y.toFixed(0)})`);
        }
      }
    }
    if (quadros >= 120 * 400) imortais++;
    duracoes.push(quadros / 120);
    pontuacoes.push(jogo.pontos);
  }

  duracoes.sort(function (a, b) { return a - b; });
  const mediana = duracoes[duracoes.length >> 1];
  const mediaPontos = pontuacoes.reduce(function (a, b) { return a + b; }, 0)
                      / pontuacoes.length;
  console.log(`         partida de 3 bolas: mediana ${mediana.toFixed(0)} s ` +
              `(de ${duracoes[0].toFixed(0)} a ${duracoes[duracoes.length - 1].toFixed(0)} s), ` +
              `pontuacao media ${Math.round(mediaPontos)}`);
  console.log('         eventos:', JSON.stringify(eventos));

  ok(imortais === 0, `nenhuma partida ficou imortal (${imortais}/10 bateram o teto)`);
  ok(mediana > 25 && mediana < 300,
     `a partida dura o que se espera de um pinball (mediana ${mediana.toFixed(0)} s)`);
  ok((eventos.cogumelo || 0) > 60, `os cogumelos sao atingidos (${eventos.cogumelo || 0}x)`);
  ok((eventos.sling || 0) > 20, `os slingshots sao atingidos (${eventos.sling || 0}x)`);
  ok((eventos.alvo || 0) > 10, `os alvos sao derrubados (${eventos.alvo || 0}x)`);
  ok((eventos.dreno || 0) >= 30, `toda bola acaba drenando (${eventos.dreno || 0} drenos)`);
}

function teste6b_missoes() {
  console.log('\n6b. As missoes sao cumpriveis, e nao de graca');

  // Uma escada de oito patentes so e escada se as missoes forem cumpridas de
  // vez em quando. A primeira versao pedia 12 pancadas de cogumelo em 30 s
  // (a taxa medida e 9,3 por minuto) e cancelava a missao a cada bola perdida:
  // 9 cumpridas em 58 abertas, 33 de 40 partidas terminando como RECRUTA.
  //
  // Este teste mede o que aquela versao teria reprovado.
  const aleatorio = rnd(31337);
  let abertas = 0, cumpridas = 0, partidas = 0;
  const patentes = {};

  for (let partida = 0; partida < 24; partida++) {
    partidas++;
    const jogo = new M.Jogo({ aoEvento: function (e) {
      if (e.tipo === 'missao_inicio') abertas++;
      if (e.tipo === 'missao_fim' && e.sucesso) cumpridas++;
    } });
    let quadros = 0, fila = [];
    while (jogo.estado !== 'fim' && quadros < 120 * 400) {
      if (jogo.estado === 'lancamento') {
        jogo.carregarLancador();
        jogo.forcaDoLancador = 0.6 + aleatorio() * 0.4;
        jogo.soltarLancador();
      }
      const b = jogo.bolas.find(function (x) { return x.viva && !x.presa; });
      if (b && b.p.y > 600 && b.p.y < 676 && b.v.y > 0 && aleatorio() < 0.5) {
        fila.push({ em: quadros + Math.round(0.09 * 120 * (0.6 + aleatorio() * 0.8)),
                    lado: b.p.x < 200 ? 'esq' : 'dir', acerta: aleatorio() > 0.15 });
      }
      let esq = false, dir = false;
      fila = fila.filter(function (a) {
        if (quadros >= a.em && quadros < a.em + 10 && a.acerta) {
          if (a.lado === 'esq') esq = true; else dir = true;
        }
        return quadros < a.em + 10;
      });
      jogo.acionarFlipper('esq', esq);
      jogo.acionarFlipper('dir', dir);
      jogo.passo(DT);
      quadros++;
    }
    patentes[jogo.patente()] = (patentes[jogo.patente()] || 0) + 1;
  }

  const taxa = 100 * cumpridas / Math.max(1, abertas);
  const porPartida = abertas / partidas;
  console.log(`         ${abertas} missoes em ${partidas} partidas ` +
              `(${porPartida.toFixed(1)} por partida), ${cumpridas} cumpridas ` +
              `(${taxa.toFixed(0)}%)`);
  console.log('         patente no fim:', JSON.stringify(patentes));

  ok(porPartida >= 1.5, `toda partida ve missao (${porPartida.toFixed(1)} por partida)`);
  ok(taxa > 35 && taxa < 85,
     `a missao e cumprivel sem ser de graca (${taxa.toFixed(0)}% cumpridas)`);
  ok((patentes.RECRUTA || 0) < partidas * 0.5,
     `a escada de patentes anda (${patentes.RECRUTA || 0}/${partidas} pararam em RECRUTA)`);
}

function teste7_regras() {
  console.log('\n7. As regras se comportam');
  const jogo = new M.Jogo({});

  ok(jogo.patente() === 'RECRUTA', 'comeca como RECRUTA');
  jogo.missoesConcluidas = 4;
  ok(jogo.patente() === 'CAPITAO', 'com 4 missoes vira CAPITAO');
  jogo.missoesConcluidas = 0;

  // O banco de alvos multiplica e se reergue
  const antes = jogo.multiplicador;
  for (const alvo of jogo.mesa.alvos) {
    jogo.contabilizar(alvo, jogo.bolas[0], 200);
  }
  ok(jogo.multiplicador === antes + 1, `derrubar os 5 alvos sobe o multiplicador`);
  ok(jogo.mesa.alvos.every(function (a) { return a.ativo; }), 'e o banco se reergue');

  // Missão que vence o prazo é perdida, não fica pendurada
  jogo.iniciarMissao();
  const nome = jogo.missaoAtual.nome;
  jogo.tempoDaMissao = 0.001;
  jogo.estado = 'jogando';
  jogo.passo(0.02);
  ok(jogo.missaoAtual === null, `missao "${nome}" expira quando o prazo acaba`);

  // Concluir a missão sobe a patente
  jogo.iniciarMissao();
  jogo.contadorDaMissao = jogo.missaoAtual.alvo - 1;
  jogo.contarParaMissao(jogo.missaoAtual.tipo);
  ok(jogo.missoesConcluidas === 1 && jogo.missaoAtual === null,
     'concluir a missao encerra e conta');

  // Multibola na terceira missão
  const jogo2 = new M.Jogo({});
  jogo2.estado = 'jogando';
  for (let i = 0; i < 3; i++) {
    jogo2.iniciarMissao();
    jogo2.contadorDaMissao = jogo2.missaoAtual.alvo - 1;
    jogo2.contarParaMissao(jogo2.missaoAtual.tipo);
  }
  ok(jogo2.bolas.length === 3, `a terceira missao abre multibola (${jogo2.bolas.length} bolas)`);
}

function teste8_estabilidade() {
  console.log('\n8. Nada vira NaN em simulacao longa');
  const jogo = new M.Jogo({});
  jogo.carregarLancador();
  jogo.forcaDoLancador = 1;
  jogo.soltarLancador();
  let ruim = false;

  for (let i = 0; i < 120 * 300 && !ruim; i++) {
    if (jogo.estado === 'lancamento') {
      jogo.carregarLancador();
      jogo.forcaDoLancador = 0.9;
      jogo.soltarLancador();
    }
    jogo.acionarFlipper('esq', (i % 40) < 18);
    jogo.acionarFlipper('dir', (i % 53) < 20);
    jogo.passo(DT);
    for (const b of jogo.bolas) {
      if (!isFinite(b.p.x) || !isFinite(b.p.y) ||
          !isFinite(b.v.x) || !isFinite(b.v.y)) ruim = true;
    }
    if (!isFinite(jogo.pontos)) ruim = true;
  }
  ok(!ruim, '5 minutos de simulacao sem NaN em posicao, velocidade ou pontos');
}

// ---------------------------------------------------------------------------

console.log('Orbita 294 — fisica e regras rodadas de verdade no Node\n' +
            '='.repeat(62));
teste1_lancamento();
teste2_paredes();
teste3_semTravar();
teste4_flipper();
teste5_portinhola();
teste6_partida();
teste6b_missoes();
teste7_regras();
teste8_estabilidade();

console.log('\n' + (falhas === 0 ? 'TODOS OS TESTES PASSARAM'
                                 : `${falhas} FALHA(S) ACIMA`));
process.exit(falhas === 0 ? 0 : 1);
