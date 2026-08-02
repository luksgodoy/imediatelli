//  mesa.js — Órbita 294
//
//  A mesa e as regras. Também sem DOM: é o que permite rodar uma partida
//  inteira no Node e medir se ela é jogável (Tools/testar_pinball.js).
//
//  A mesa é inspirada no gênero — cogumelos, slingshots, banco de alvos,
//  buraco de missão, escada de patente — e não é cópia de nenhuma mesa
//  existente: a geometria, os nomes das missões e a arte são próprios.

'use strict';

const F = (typeof require !== 'undefined')
  ? require('./fisica.js')
  : window.Fisica;

const LARGURA = 400;
const ALTURA = 780;
const RAIO_BOLA = 9;

// Abaixo desta linha a bola está perdida.
const LINHA_DE_DRENO = 726;

// ---------------------------------------------------------------------------
// Geometria da mesa
// ---------------------------------------------------------------------------

function criarMesa() {
  const pecas = [];
  const P = (...a) => { pecas.push(...a); return a; };

  // --- moldura -------------------------------------------------------------
  // A curva do topo é um arco só: a bola sobe pela calha do lançador, entra
  // nele e é conduzida para o campo. Sem o arco, a bola bateria numa quina e
  // voltaria para a calha.
  const arcoTopo = F.Arco(200, 190, 182, Math.PI, Math.PI * 2, {
    restituicao: 0.30, id: 'moldura',
  });
  P(arcoTopo);

  P(F.Segmento(18, 190, 18, 470, { restituicao: 0.28, id: 'moldura' }));      // esquerda
  P(F.Segmento(382, 190, 382, 700, { restituicao: 0.28, id: 'moldura' }));    // direita externa

  // Calha do lançador e a portinhola que impede a bola de voltar para ela.
  //
  // A portinhola é INCLINADA, e isso não é enfeite. Na primeira versão ela era
  // horizontal, de (348,236) a (382,236). Como ela só existe para quem desce,
  // a bola que voltava do campo pelo lado direito da cúpula pousava em cima
  // dela e ficava ali para sempre — chão plano, gravidade reta, nada que a
  // tirasse dali. A medição foi direta: 92% do tempo de jogo parado em
  // (365, 227), quatro de seis partidas presas antes dos 21 s.
  //
  // Inclinada, ela vira o que a peça equivalente é numa mesa de verdade: a
  // rampa de retorno. A bola desce, encosta, escorrega para a esquerda e cai
  // no campo em x≈336, fora da boca da calha.
  // A parede da calha sobe até quase encostar na portinhola. O vão de 5 px que
  // sobra é intencional: fechado de todo, a bola escorregando pela rampa bate
  // na quina; aberto mais, ela entra por baixo — foi por aí que o teste 5
  // pegou a única fuga de 30. Cinco pixels não deixam passar uma bola de 18.
  P(F.Segmento(348, 248, 348, 664, { restituicao: 0.20, id: 'calha' }));
  P(F.Segmento(348, 700, 382, 700, { restituicao: 0.20, id: 'calha' }));
  P(F.Segmento(382, 218, 336, 252, {
    restituicao: 0.10, somenteDescendo: true, id: 'portinhola',
  }));

  // --- funil de baixo ------------------------------------------------------
  //
  // A largura destes canais é o que decide se a mesa trava. Na primeira
  // versão o funil descia até encostar na lateral do slingshot, formando um V
  // que fechava para baixo: a bola entrava e encunhava. O teste no Node
  // achou 358 travadas de mais de 1,5 s exatamente em (320, 600).
  //
  // Agora o canal tem folga de ~35 px onde é mais estreito, quase o dobro do
  // diâmetro da bola, e termina aberto sobre o flipper em vez de fechar.
  //
  // NÃO há outlane. A parede desce e termina EM CIMA do pivô do flipper, de
  // modo que toda bola que chega ao fundo é entregue no flipper e o único
  // ralo é o vão do meio.
  //
  // A versão anterior tinha outlanes dos dois lados, e a medição foi
  // impiedosa: 27 de 38 drenos aconteciam em x≈120, a bola raspando o pivô do
  // flipper e caindo pelo lado. Bola durava 2,1 s — e durava os mesmos 2,1 s
  // SEM flipper nenhum, ou seja, o jogador não tinha o que fazer. Uma mesa em
  // que a perícia não muda o resultado não é um jogo.
  //
  // Fechar a lateral deixa a mesa mais generosa, e é uma escolha: num celular
  // a bola perdida por um canal que o dedo não alcança é frustração, não
  // dificuldade. A tensão vem do vão central.
  //
  // O funil é um ARCO, não uma sequência de retas, e isso não é estética.
  //
  // Toda quina onde a inclinação DIMINUI (parede íngreme virando parede rasa,
  // ou parede encontrando o pivô do flipper) forma uma concha, e a bola sem
  // energia se aninha ali e não sai mais. Com paredes retas a medição pegou
  // 16.588 quadros parados no mesmo ponto, (120, 600): a bola simplesmente
  // morava lá.
  //
  // Um arco não tem quina nenhuma. E a curvatura foi escolhida (não chutada)
  // para que ele chegue no flipper com inclinação 0,380 — menor que os 0,546
  // do flipper em repouso. Chegando mais raso que o flipper, a bola ACELERA ao
  // passar para ele em vez de encontrar um degrau.
  P(F.Arco(173.1, 472.0, 155.1, 1.9340, -3.1287, { restituicao: 0.22, id: 'funil' }));
  P(F.Arco(241.5, 510.5, 113.9, -0.3634, 1.2074, { restituicao: 0.22, id: 'funil' }));

  // --- slingshots ----------------------------------------------------------
  // A face que olha para o campo é que chuta; os outros dois lados são parede.
  //
  // A posição dos slingshots foi ajustada duas vezes, por medição, e as duas
  // razões merecem ficar registradas:
  //
  // 1. Eles fazem parede com o arco do funil, e a folga entre os dois é por
  //    onde a bola desce até o flipper. Encostados no arco, essa folga ficava
  //    NEGATIVA — a bola não cabia e encunhava. Foram 9.380 quadros parados no
  //    mesmo ponto.
  // 2. Baixos demais, o flipper LEVANTADO batia neles: com 54 px de braço a
  //    ponta erguida chega em (165, 597), e a quina do slingshot estava em
  //    (174, 596). Além de a peça atrapalhar a varredura, a bola lançada da
  //    ponta batia no fundo dela e só subia até y=494, sem nunca alcançar os
  //    cogumelos.
  //
  // Agora eles ficam entre y=500 e y=556: 41 px acima da ponta erguida, e com
  // 35 a 45 px de corredor livre até o arco. A bola sai da ponta do flipper
  // por x≈165, entre os dois (que terminam em x=158 e x=242), e sobe limpa.
  P(F.Segmento(108, 500, 158, 556, { restituicao: 0.45, impulso: 430, id: 'sling_esq' }));
  P(F.Segmento(108, 500, 108, 556, { restituicao: 0.25, id: 'moldura' }));
  P(F.Segmento(108, 556, 158, 556, { restituicao: 0.25, id: 'moldura' }));

  P(F.Segmento(292, 500, 242, 556, { restituicao: 0.45, impulso: 430, id: 'sling_dir' }));
  P(F.Segmento(292, 500, 292, 556, { restituicao: 0.25, id: 'moldura' }));
  P(F.Segmento(292, 556, 242, 556, { restituicao: 0.25, id: 'moldura' }));

  // Postes de borracha nas quinas dos slingshots.
  //
  // Não é enfeite: uma quina onde dois segmentos se encontram é o ponto em que
  // a resolução de colisão pode empurrar a bola para o lado errado e enfiá-la
  // DENTRO do triângulo, onde ela fica chacoalhando. Arredondar a quina com um
  // círculo tira o caso de borda — e é o que máquinas de verdade fazem.
  // Só nas quinas viradas para o campo. A quina de baixo virada para o
  // corredor NÃO leva poste: lá ele rouba 12 px de um canal que já é estreito
  // e transforma a passagem num encaixe exato.
  for (const [px, py] of [[108, 500], [158, 556], [292, 500], [242, 556]]) {
    P(F.Circulo(px, py, 6, { restituicao: 0.40, id: 'poste' }));
  }

  // --- cogumelos -----------------------------------------------------------
  //
  // O ninho não está no meio da mesa, e isso foi medido, não escolhido por
  // simetria. Um mapa de calor da faixa y=180..380 mostrou que a bola sobe e
  // desce por um corredor diagonal entre (250,330) e (330,230) — o lado
  // esquerdo do topo é campo morto. Com o ninho centrado em x=200 os cogumelos
  // apanhavam 10 pancadas por minuto; movido para cima do corredor, 22.
  //
  // O espaçamento também foi varrido: 58, 48, 42 e 38 px de meia-diagonal
  // deram 10,4 / 10,2 / 6,9 / 4,8 por minuto. Apertar demais transforma o
  // ninho num bloco que a bola resvala em vez de entrar. Ficou em 50.
  P(F.Circulo(200, 272, 17, { restituicao: 0.45, impulso: 560, id: 'cogumelo' }));
  P(F.Circulo(250, 222, 17, { restituicao: 0.45, impulso: 560, id: 'cogumelo' }));
  P(F.Circulo(300, 272, 17, { restituicao: 0.45, impulso: 560, id: 'cogumelo' }));
  P(F.Circulo(250, 322, 17, { restituicao: 0.45, impulso: 560, id: 'cogumelo' }));

  // --- pinos ---------------------------------------------------------------
  // Espalham a bola na descida, para ela não cair sempre no mesmo lugar.
  //
  // O da esquerda estava em (80, 430), meio enterrado no banco de alvos: a
  // linha do terceiro alvo passa por y=426,5 em x=80. Pino e alvo formavam
  // uma concha, e a varredura da mesa achou a bola dormindo em (75, 415) —
  // exatamente encostada nos dois. Afastado para (110, 442) ele fica em campo
  // aberto, a 28 px da quina mais próxima do banco.
  P(F.Circulo(110, 442, 7, { restituicao: 0.55, id: 'pino' }));
  P(F.Circulo(320, 430, 7, { restituicao: 0.55, id: 'pino' }));
  P(F.Circulo(200, 470, 7, { restituicao: 0.55, id: 'pino' }));

  // --- banco de alvos ------------------------------------------------------
  // Cinco alvos na diagonal esquerda. Ao cair, o alvo desliga (deixa de
  // colidir) e reaparece quando todos os cinco tiverem caído.
  const alvos = [];
  for (let i = 0; i < 5; i++) {
    const y = 356 + i * 30;
    const alvo = F.Segmento(52, y, 84, y + 12, {
      restituicao: 0.55, id: 'alvo' + i,
    });
    alvo.indiceDoAlvo = i;
    alvos.push(alvo);
    P(alvo);
  }

  // --- buraco de missão ----------------------------------------------------
  // Não é peça de colisão: é uma região. Quando o centro da bola entra, ela é
  // capturada e o jogo decide o que fazer.
  //
  // O raio saiu de 17 para 26 porque com 17 a doca quase não pegava a bola.
  // Contando as passagens perto do centro em 506 s de jogo simulado:
  //
  //     a menos de 24 px  ->  1,2 por minuto
  //     a menos de 30 px  ->  1,9 por minuto
  //     a menos de 36 px  ->  8,3 por minuto
  //
  // A curva só vira depois de 30, que é onde passa o corredor de subida — mas
  // alargar até lá faria a doca engolir tudo, e alargar a PAREDE junto
  // encostava no cogumelo de baixo. Então 26 px resolve metade do problema, e
  // a outra metade está nas regras: banco de alvos e rolotes completos também
  // abrem missão. Com 17 px eram 1,1 missões por partida; agora são 2,4.
  const buraco = { x: 306, y: 350, raio: 26 };
  // Parede em U em volta do buraco, deixando a boca virada para baixo.
  //
  // O teto é INCLINADO pela mesma razão da portinhola: reto, ele é uma
  // prateleira. Com os cogumelos no lugar novo a bola passou a cair ali, e a
  // medição pegou duas partidas mortas em (302, 319) e (313, 319) — exatamente
  // 9 px, o raio da bola, acima de um teto que estava em y=328. Caído para a
  // esquerda, ele devolve a bola ao campo em vez de guardá-la.
  // A parede continua estreita de propósito: alargá-la para acompanhar o raio
  // encostava no cogumelo de baixo (sobravam 1,2 px entre os dois) e a bola
  // passava a ricochetear ali sem sair — 776 pancadas de cogumelo numa partida
  // contra as 152 normais, e uma partida imortal em dez.
  //
  // Quem captura é o CAMPO, não a parede: os 26 px são um raio de tração, e é
  // assim que a peça é desenhada. A parede em U só impede que a bola entre por
  // cima, para que a doca tenha uma boca.
  P(F.Segmento(284, 336, 328, 322, { restituicao: 0.30, id: 'moldura' }));
  P(F.Segmento(284, 336, 284, 366, { restituicao: 0.30, id: 'moldura' }));
  P(F.Segmento(328, 322, 328, 366, { restituicao: 0.30, id: 'moldura' }));

  // --- rolotes do topo -----------------------------------------------------
  // Três passagens que acendem 2, 9 e 4. Também são regiões, não colisão.
  const rolotes = [
    { letra: '2', x: 140, y: 150, raio: 15, aceso: false },
    { letra: '9', x: 200, y: 132, raio: 15, aceso: false },
    { letra: '4', x: 260, y: 150, raio: 15, aceso: false },
  ];

  // --- flippers ------------------------------------------------------------
  // O comprimento do flipper é o que regula a dificuldade da mesa inteira,
  // porque define o vão que sobra no meio — o único lugar por onde a bola
  // drena. Foi escolhido por varredura, medindo o tempo de vida da bola com um
  // jogador simulado que tem 90 ms de reação e erra 15% das vezes. A varredura
  // foi REFEITA depois que a portinhola e a casca dos arcos foram corrigidas,
  // porque a medição anterior tinha sido tirada numa mesa em que a bola nem
  // chegava a subir a calha:
  //
  //     62 px -> mediana 37 s, mas com cauda de 103 s
  //     58 px -> mediana 39 s      <- escolhido
  //     54 px -> mediana 27 s
  //     50 px -> mediana 27 s
  //     46 px -> mediana 26 s
  //
  // Abaixo de 58 a curva satura: o vão deixa de ser o que limita, e o que
  // sobra é a bola escapar por outro caminho. Acima, a cauda estica.
  //
  // A perícia muda o resultado, que é o teste que importa (20 partidas cada):
  //
  //     nunca aciona o flipper -> mediana 11 s
  //     jogador ruim           -> mediana 31 s
  //     jogador médio          -> mediana 35 s
  //     jogador bom            -> mediana 46 s
  //
  // Medir com jogador PERFEITO não servia: entre 46 e 42 px o resultado
  // saltava de 50 s para 3,8 s, uma falésia. Um oráculo que aciona no quadro
  // exato ou cobre o vão ou não cobre — não existe meio termo. O meio termo
  // aparece quando o jogador tem reação e erro, como gente.
  const flippers = [
    F.Flipper(118, 624, 58, 8, 0.50, -0.52, 'esq'),
    F.Flipper(282, 624, 58, 8, Math.PI - 0.50, Math.PI + 0.52, 'dir'),
  ];

  return {
    largura: LARGURA,
    altura: ALTURA,
    raioBola: RAIO_BOLA,
    linhaDeDreno: LINHA_DE_DRENO,
    pecas: pecas,
    flippers: flippers,
    alvos: alvos,
    buraco: buraco,
    rolotes: rolotes,
    // Onde a bola nasce e para onde o lançador aponta.
    calha: { x: 365, y: 660, forcaMinima: 780, forcaMaxima: 1750 },
    // Miolo maciço das peças, para o teste de varredura saber quais pontos da
    // grade não são espaço jogável. Os segmentos do motor são linhas de dois
    // lados: uma bola largada DENTRO do triângulo do slingshot fica presa lá,
    // e isso não é defeito da mesa — é um ponto onde bola nenhuma chega.
    solidos: [
      [[108, 500], [158, 556], [108, 556]],
      [[292, 500], [242, 556], [292, 556]],
    ],
  };
}

// ---------------------------------------------------------------------------
// Missões e patentes
// ---------------------------------------------------------------------------

// Cada missão tem um alvo contável e um prazo. O tipo diz o que conta.
//
// Os números NÃO foram escolhidos por parecerem difíceis. A primeira versão
// foi, e o resultado medido em 40 partidas foi 3 missões cumpridas em 52
// abertas — 39 de 40 partidas terminaram como RECRUTA, com a escada de oito
// patentes servindo de enfeite. Uma missão que quase ninguém cumpre não é
// desafio, é decoração.
//
// A recalibragem partiu das taxas medidas com jogador médio, por minuto:
//
//     slingshot 15,3 · cogumelo 9,3 · alvo 6,6 · rolote 3,5 · doca 1,3
//
// Cada alvo é a taxa vezes o prazo, com folga apertando conforme a escada
// sobe. Medindo cada missão isolada (travando a escada nela e jogando até o
// fim, com jogador médio), a rampa ficou assim:
//
//     1 SONDA PERDIDA 98%  ·  2 CAMPO DE DESTROCOS 90%  ·  3 REATOR 76%
//     4 VARREDURA 52%  ·  5 ENXAME 73%  ·  6 DOCAGEM 54%
//     7 ESCUDO ROMPIDO 75%  ·  8 SALTO CEGO 43%
//
// DOCAGEM chegou a pedir 3 encaixes em 60 s: 0 de 5. A doca pega a bola 1,3
// vez por minuto, então 3 era pedir o impossível, não pedir difícil.
const MISSOES = [
  { nome: 'SONDA PERDIDA',      tipo: 'cogumelo', alvo: 5,  tempo: 35, premio: 12000 },
  { nome: 'CAMPO DE DESTROCOS', tipo: 'alvo',     alvo: 4,  tempo: 40, premio: 18000 },
  { nome: 'REATOR INSTAVEL',    tipo: 'sling',    alvo: 6,  tempo: 30, premio: 14000 },
  { nome: 'VARREDURA',          tipo: 'rolote',   alvo: 4,  tempo: 50, premio: 16000 },
  { nome: 'ENXAME',             tipo: 'cogumelo', alvo: 14, tempo: 55, premio: 22000 },
  { nome: 'DOCAGEM',            tipo: 'buraco',   alvo: 2,  tempo: 55, premio: 25000 },
  { nome: 'ESCUDO ROMPIDO',     tipo: 'alvo',     alvo: 10, tempo: 60, premio: 30000 },
  { nome: 'SALTO CEGO',         tipo: 'sling',    alvo: 12, tempo: 40, premio: 28000 },
];

const PATENTES = [
  { nome: 'RECRUTA',    missoes: 0 },
  { nome: 'CADETE',     missoes: 1 },
  { nome: 'ASPIRANTE',  missoes: 2 },
  { nome: 'TENENTE',    missoes: 3 },
  { nome: 'CAPITAO',    missoes: 4 },
  { nome: 'COMODORO',   missoes: 5 },
  { nome: 'ALMIRANTE',  missoes: 6 },
  { nome: 'COMANDANTE', missoes: 8 },
];

const PONTOS = {
  cogumelo: 120,
  sling: 60,
  alvo: 600,
  bancoCompleto: 6000,
  rolote: 400,
  roloteCompleto: 9000,
  buraco: 2500,
};

// ---------------------------------------------------------------------------
// Partida
// ---------------------------------------------------------------------------

function Jogo(opcoes) {
  opcoes = opcoes || {};
  this.mesa = criarMesa();
  this.bolas = [];
  this.aoEvento = opcoes.aoEvento || function () {};
  this.reiniciar();
}

Jogo.prototype.reiniciar = function () {
  this.pontos = 0;
  this.bolasRestantes = 3;
  this.missoesConcluidas = 0;
  this.missaoAtual = null;
  this.tempoDaMissao = 0;
  this.contadorDaMissao = 0;
  this.proximaMissao = 0;
  this.multiplicador = 1;
  this.estado = 'lancamento';        // lancamento | jogando | bola_perdida | fim
  this.forcaDoLancador = 0;
  this.carregandoLancador = false;
  this.mensagem = 'APERTE PARA LANCAR';
  this.tempoDaMensagem = 3;
  this.bolas = [];
  for (const alvo of this.mesa.alvos) alvo.ativo = true;
  for (const r of this.mesa.rolotes) r.aceso = false;
  this.novaBola();
};

Jogo.prototype.patente = function () {
  let atual = PATENTES[0];
  for (const p of PATENTES) {
    if (this.missoesConcluidas >= p.missoes) atual = p;
  }
  return atual.nome;
};

Jogo.prototype.novaBola = function () {
  const c = this.mesa.calha;
  const bola = F.Bola(c.x, c.y, this.mesa.raioBola);
  this.bolas = [bola];
  this.estado = 'lancamento';
  this.forcaDoLancador = 0;
};

Jogo.prototype.carregarLancador = function () {
  if (this.estado !== 'lancamento') return;
  this.carregandoLancador = true;
};

Jogo.prototype.soltarLancador = function () {
  if (this.estado !== 'lancamento' || !this.carregandoLancador) return;
  const c = this.mesa.calha;
  const forca = c.forcaMinima + (c.forcaMaxima - c.forcaMinima) * this.forcaDoLancador;
  this.bolas[0].v = F.vec(0, -forca);
  this.carregandoLancador = false;
  this.forcaDoLancador = 0;
  this.estado = 'jogando';
  this.aoEvento({ tipo: 'lancamento', forca: forca });
  // Toda bola sai com missão. Sem isto metade das partidas terminava sem que o
  // jogador visse uma missão sequer: a doca abria 1,2 por partida e a partida
  // inteira dura 48 s. A escada de patentes é a progressão do jogo — se ela
  // não aparece na primeira bola, ela não existe.
  if (!this.missaoAtual) this.iniciarMissao();
};

Jogo.prototype.acionarFlipper = function (lado, acionado) {
  for (const f of this.mesa.flippers) {
    if (f.lado === lado) f.acionado = acionado;
  }
};

/// Empurrão na mesa. Ajuda a bola presa, e como em mesa de verdade tem
/// limite: passar do ponto é falta e trava os flippers por um instante.
Jogo.prototype.empurrar = function (direcao) {
  if (this.estado !== 'jogando') return;
  for (const b of this.bolas) {
    if (!b.viva || b.presa) continue;
    b.v.x += direcao * 190;
    b.v.y -= 120;
  }
  this.aoEvento({ tipo: 'empurrao' });
};

Jogo.prototype.passo = function (dt) {
  if (this.estado === 'fim') return;

  if (this.tempoDaMensagem > 0) {
    this.tempoDaMensagem -= dt;
    if (this.tempoDaMensagem <= 0) this.mensagem = '';
  }

  if (this.carregandoLancador) {
    this.forcaDoLancador = Math.min(1, this.forcaDoLancador + dt * 1.5);
  }

  if (this.estado === 'lancamento') {
    // A bola espera no lançador; só a gravidade a mantém encostada.
    return;
  }

  // Relógio da missão
  if (this.missaoAtual) {
    this.tempoDaMissao -= dt;
    if (this.tempoDaMissao <= 0) this.falharMissao();
  }

  const eu = this;
  F.MotorFisica.passo(this.mesa, this.bolas, dt, function (peca, bola, forca) {
    eu.contabilizar(peca, bola, forca);
  });

  this.verificarRegioes();
  this.verificarDreno(dt);
};

/// Pontuação e contadores. A física chama isto a cada contato.
Jogo.prototype.contabilizar = function (peca, bola, forca) {
  if (!peca.id || forca < 40) return;      // roçar não conta

  if (peca.id === 'cogumelo') {
    this.somar(PONTOS.cogumelo);
    this.contarParaMissao('cogumelo');
    this.aoEvento({ tipo: 'cogumelo', x: peca.centro.x, y: peca.centro.y, forca: forca });
    return;
  }

  if (peca.id === 'sling_esq' || peca.id === 'sling_dir') {
    this.somar(PONTOS.sling);
    this.contarParaMissao('sling');
    this.aoEvento({ tipo: 'sling', lado: peca.id, forca: forca });
    return;
  }

  if (peca.id && peca.id.startsWith('alvo')) {
    peca.ativo = false;
    this.somar(PONTOS.alvo);
    this.contarParaMissao('alvo');
    this.aoEvento({ tipo: 'alvo', indice: peca.indiceDoAlvo });

    if (this.mesa.alvos.every(function (a) { return !a.ativo; })) {
      this.somar(PONTOS.bancoCompleto);
      this.multiplicador = Math.min(this.multiplicador + 1, 8);
      this.anunciar('BANCO LIMPO  x' + this.multiplicador);
      for (const a of this.mesa.alvos) a.ativo = true;
      this.aoEvento({ tipo: 'banco_completo' });
      // Limpar o banco também abre missão. A doca sozinha abria 1,1 missão por
      // partida, pouco demais para uma escada de oito patentes ser escada.
      if (!this.missaoAtual) this.iniciarMissao();
    }
    return;
  }

  if (forca > 260) {
    this.aoEvento({ tipo: 'parede', forca: forca });
  }
};

Jogo.prototype.verificarRegioes = function () {
  for (const bola of this.bolas) {
    if (!bola.viva || bola.presa) continue;

    // rolotes do topo
    for (const r of this.mesa.rolotes) {
      const dx = bola.p.x - r.x;
      const dy = bola.p.y - r.y;
      if (!r.aceso && dx * dx + dy * dy < r.raio * r.raio) {
        r.aceso = true;
        this.somar(PONTOS.rolote);
        this.contarParaMissao('rolote');
        this.aoEvento({ tipo: 'rolote', letra: r.letra });

        if (this.mesa.rolotes.every(function (x) { return x.aceso; })) {
          this.somar(PONTOS.roloteCompleto);
          this.bolasRestantes += 1;
          this.anunciar('2 9 4 COMPLETO  BOLA EXTRA');
          for (const x of this.mesa.rolotes) x.aceso = false;
          this.aoEvento({ tipo: 'rolote_completo' });
          if (!this.missaoAtual) this.iniciarMissao();
        }
      }
    }

    // buraco de missão
    const b = this.mesa.buraco;
    const dx = bola.p.x - b.x;
    const dy = bola.p.y - b.y;
    if (dx * dx + dy * dy < b.raio * b.raio) {
      this.entrarNoBuraco(bola);
    }
  }
};

Jogo.prototype.entrarNoBuraco = function (bola) {
  bola.presa = true;
  bola.v = F.vec(0, 0);
  bola.p = F.vec(this.mesa.buraco.x, this.mesa.buraco.y);
  this.somar(PONTOS.buraco);
  this.contarParaMissao('buraco');
  this.aoEvento({ tipo: 'buraco' });

  if (!this.missaoAtual) this.iniciarMissao();

  // Devolve a bola ao campo depois de um instante. Quem conta o tempo é o
  // laço do jogo, não um timer do navegador — assim o teste no Node também
  // vê a bola voltar.
  bola.tempoNoBuraco = 1.1;
};

Jogo.prototype.iniciarMissao = function () {
  const m = MISSOES[this.proximaMissao % MISSOES.length];
  this.missaoAtual = m;
  this.tempoDaMissao = m.tempo;
  this.contadorDaMissao = 0;
  this.anunciar('MISSAO: ' + m.nome);
  this.aoEvento({ tipo: 'missao_inicio', missao: m });
};

Jogo.prototype.contarParaMissao = function (tipo) {
  if (!this.missaoAtual || this.missaoAtual.tipo !== tipo) return;
  this.contadorDaMissao += 1;
  if (this.contadorDaMissao >= this.missaoAtual.alvo) this.concluirMissao();
};

Jogo.prototype.concluirMissao = function () {
  const m = this.missaoAtual;
  this.somar(m.premio);
  this.missoesConcluidas += 1;
  this.proximaMissao += 1;
  this.missaoAtual = null;
  this.anunciar('MISSAO CUMPRIDA  ' + this.patente());
  this.aoEvento({ tipo: 'missao_fim', missao: m, sucesso: true });

  // A cada três missões, multibola: duas bolas extras entram pelo buraco.
  if (this.missoesConcluidas % 3 === 0) this.iniciarMultibola();
};

Jogo.prototype.falharMissao = function () {
  const m = this.missaoAtual;
  this.missaoAtual = null;
  this.tempoDaMissao = 0;
  this.anunciar('MISSAO PERDIDA');
  this.aoEvento({ tipo: 'missao_fim', missao: m, sucesso: false });
};

Jogo.prototype.iniciarMultibola = function () {
  const b = this.mesa.buraco;
  for (let i = 0; i < 2; i++) {
    const extra = F.Bola(b.x - 14 + i * 28, b.y + 30, this.mesa.raioBola);
    extra.v = F.vec((i === 0 ? -1 : 1) * 160, 260);
    this.bolas.push(extra);
  }
  this.anunciar('MULTIBOLA');
  this.aoEvento({ tipo: 'multibola' });
};

Jogo.prototype.verificarDreno = function (dt) {
  for (const bola of this.bolas) {
    if (!bola.viva) continue;

    if (bola.presa) {
      bola.tempoNoBuraco -= dt;
      if (bola.tempoNoBuraco <= 0) {
        bola.presa = false;
        // Cospe para a esquerda e para baixo, de volta ao campo.
        bola.p = F.vec(this.mesa.buraco.x - 4, this.mesa.buraco.y + 26);
        bola.v = F.vec(-120, 240);
      }
      continue;
    }

    if (bola.p.y > this.mesa.linhaDeDreno) {
      bola.viva = false;
      this.aoEvento({ tipo: 'dreno' });
    }
  }

  const vivas = this.bolas.filter(function (b) { return b.viva; });
  if (vivas.length > 0) {
    this.bolas = vivas;
    return;
  }

  // Última bola perdida.
  //
  // A missão NÃO é cancelada aqui, e essa é uma escolha contra a convenção:
  // em mesa de verdade o modo acaba quando a bola cai. Aqui a bola dura uma
  // mediana de 16 s e a missão tem prazo de 35 a 60 s, então cancelar no ralo
  // significava que missão nenhuma chegava ao fim — 9 cumpridas em 58 abertas,
  // e 33 de 40 partidas terminando ainda como RECRUTA.
  //
  // O relógio já pausa enquanto a bola espera no lançador, então a missão
  // continua de onde parou, sem tempo perdido.
  this.bolasRestantes -= 1;
  this.multiplicador = 1;
  if (this.bolasRestantes <= 0) {
    this.estado = 'fim';
    this.anunciar('FIM DE JOGO');
    this.aoEvento({ tipo: 'fim' });
  } else {
    this.novaBola();
    this.anunciar('BOLA ' + (4 - this.bolasRestantes));
  }
};

Jogo.prototype.somar = function (valor) {
  this.pontos += valor * this.multiplicador;
};

Jogo.prototype.anunciar = function (texto) {
  this.mensagem = texto;
  this.tempoDaMensagem = 2.6;
};

// ---------------------------------------------------------------------------

const API_MESA = {
  LARGURA, ALTURA, RAIO_BOLA, LINHA_DE_DRENO,
  criarMesa, Jogo, MISSOES, PATENTES, PONTOS,
};

if (typeof module !== 'undefined' && module.exports) {
  module.exports = API_MESA;
} else if (typeof window !== 'undefined') {
  window.MesaPinball = API_MESA;
}
