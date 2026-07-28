//  EstadoCompartilhado.swift
//  Batutelli Mobile
//
//  Ponte entre a thread da interface e a thread de áudio.
//
//  A thread de áudio tem um orçamento de tempo fixo por bloco (com buffer de
//  256 quadros a 48 kHz, ~5,3 ms). Estourar esse prazo produz um estalo
//  audível. Por isso, dentro do callback de render é proibido: alocar memória,
//  pegar lock, usar ARC (retain/release) e chamar qualquer coisa de
//  Objective-C. Este arquivo existe para que a UI consiga mudar o padrão sem
//  que a thread de áudio precise de nenhuma dessas coisas.
//
//  Como funciona: todo estado compartilhado — as quatro variações inteiras E
//  os escalares — mora num bloco de memória cru, alocado uma única vez, com
//  campos de 32 bits alinhados. A UI escreve através das propriedades
//  calculadas daqui; o motor guarda os ponteiros e lê direto.
//
//  As QUATRO variações ficam residentes de propósito. Encadeando A→B→C→D, a
//  troca acontece na virada do compasso; se a UI tivesse que reescrever a
//  grade nesse instante, o primeiro passo da variação nova sairia com o
//  conteúdo da anterior. Com tudo em memória, o motor só troca um índice.
//
//  Por que ler sem sincronização é seguro na prática: em arm64 uma carga ou
//  escrita de 32 bits alinhada não pode ser dividida ao meio — a thread de
//  áudio sempre lê ou o valor antigo inteiro, ou o novo inteiro, nunca uma
//  mistura. O que ela não tem é garantia de *quando* enxerga o valor novo:
//  pode continuar vendo o antigo por um bloco (~5 ms), o que é irrelevante
//  para um sequenciador.
//
//  A ressalva honesta: isto é uma corrida de dados perante o modelo de memória
//  formal do Swift, ainda que a leitura rasgada seja impossível no hardware
//  alvo. A alternativa formalmente correta seria `Atomic` do módulo
//  Synchronization (iOS 18+), ao custo de lidar com tipos não-copiáveis em
//  ponteiro. Se o alvo mínimo subir para iOS 18, vale trocar.

import Foundation

final class EstadoCompartilhado {

    static let numeroDeFaixas = CatalogoDeSamples.numeroDeFaixas
    static let numeroDePassos = Padrao.numeroDePassos
    static let numeroDeVariacoes = 4

    static let celulasPorVariacao = numeroDeFaixas * numeroDePassos
    static let totalDeCelulas = celulasPorVariacao * numeroDeVariacoes

    // MARK: - Grade das quatro variações

    /// 0 = passo calado; acima disso, o ganho da batida.
    let velocidade: UnsafeMutablePointer<Float>
    /// Batidas dentro do passo: 1, 2, 3 ou 4.
    let subBatidas: UnsafeMutablePointer<Int32>
    /// Micro-timing em fração de passo, de -0,15 a +0,15.
    let deslocamento: UnsafeMutablePointer<Float>

    /// Posição de uma célula no bloco: primeiro a variação, depois a track.
    static func celula(variacao: Int, faixa: Int, passo: Int) -> Int {
        (variacao * numeroDeFaixas + faixa) * numeroDePassos + passo
    }

    // MARK: - Vetores por track

    /// Índice global no banco de amostras (track * 5 + som escolhido).
    let amostraDaFaixa: UnsafeMutablePointer<Int32>
    /// 1 = track emudecida (por mute direto ou por solo em outra).
    let silenciada: UnsafeMutablePointer<Int32>
    /// A UI escreve 1 para tocar a track imediatamente (modo pad).
    let gatilhoManual: UnsafeMutablePointer<Int32>
    /// Grupo de corte, copiado do catálogo para o motor não ler um Array.
    let grupoDeCorte: UnsafeMutablePointer<Int32>

    let volume: UnsafeMutablePointer<Float>
    let panorama: UnsafeMutablePointer<Float>
    /// Fator de reprodução. 1 = original, 2 = uma oitava acima.
    let afinacao: UnsafeMutablePointer<Float>

    // MARK: - Escalares
    //
    // Os índices são fixos e aparecem literalmente no motor, onde qualquer
    // constante nomeada custaria uma inicialização preguiçosa por acesso.
    //
    //   reais:    0 = BPM · 1 = swing · 2 = volume geral · 3 = pico de saída
    //   inteiros: 0 = tocando · 1 = passo atual · 2 = variação ativa
    //             3 = encadear · 4 = volta

    let reais: UnsafeMutablePointer<Float>
    let inteiros: UnsafeMutablePointer<Int32>

    // MARK: - Acesso pela interface

    var bpm: Float { get { reais[0] } set { reais[0] = newValue } }
    var swing: Float { get { reais[1] } set { reais[1] = newValue } }
    var volumeGeral: Float { get { reais[2] } set { reais[2] = newValue } }
    /// Pico do último bloco, para o medidor. Só o áudio escreve.
    var picoDeSaida: Float { reais[3] }

    var tocando: Int32 { get { inteiros[0] } set { inteiros[0] = newValue } }
    /// Passo que está soando agora, ou -1 quando parado.
    var passoAtual: Int32 { get { inteiros[1] } set { inteiros[1] = newValue } }
    /// Variação em execução, 0 a 3 (A, B, C, D).
    var variacaoAtiva: Int32 { get { inteiros[2] } set { inteiros[2] = newValue } }
    /// 1 = ao fim de cada compasso, passa para a variação seguinte.
    var encadear: Int32 { get { inteiros[3] } set { inteiros[3] = newValue } }
    /// Contador de compassos tocados, mostrado como VOLTA na tela.
    var volta: Int32 { get { inteiros[4] } set { inteiros[4] = newValue } }

    // MARK: - Escrita da grade pela interface

    /// Copia um padrão inteiro para uma das variações.
    func gravar(_ padrao: Padrao, em variacao: Int) {
        guard variacao >= 0 && variacao < Self.numeroDeVariacoes else { return }
        for faixa in 0..<Self.numeroDeFaixas {
            for passo in 0..<Self.numeroDePassos {
                let origem = Padrao.indice(faixa: faixa, passo: passo)
                let destino = Self.celula(variacao: variacao, faixa: faixa, passo: passo)
                velocidade[destino] = padrao.velocidade[origem]
                subBatidas[destino] = padrao.subBatidas[origem]
                deslocamento[destino] = padrao.deslocamento[origem]
            }
        }
    }

    /// Escreve uma célula só, para a edição na grade não repassar tudo.
    func gravarCelula(variacao: Int, faixa: Int, passo: Int,
                      velocidade v: Float, subBatidas s: Int32, deslocamento d: Float) {
        let i = Self.celula(variacao: variacao, faixa: faixa, passo: passo)
        velocidade[i] = v
        subBatidas[i] = s
        deslocamento[i] = d
    }

    // MARK: - Ciclo de vida

    init() {
        let n = Self.numeroDeFaixas
        let celulas = Self.totalDeCelulas

        velocidade = .allocate(capacity: celulas)
        subBatidas = .allocate(capacity: celulas)
        deslocamento = .allocate(capacity: celulas)
        velocidade.initialize(repeating: 0, count: celulas)
        subBatidas.initialize(repeating: 1, count: celulas)
        deslocamento.initialize(repeating: 0, count: celulas)

        amostraDaFaixa = .allocate(capacity: n)
        silenciada = .allocate(capacity: n)
        gatilhoManual = .allocate(capacity: n)
        grupoDeCorte = .allocate(capacity: n)
        volume = .allocate(capacity: n)
        panorama = .allocate(capacity: n)
        afinacao = .allocate(capacity: n)
        amostraDaFaixa.initialize(repeating: 0, count: n)
        silenciada.initialize(repeating: 0, count: n)
        gatilhoManual.initialize(repeating: 0, count: n)
        grupoDeCorte.initialize(repeating: 0, count: n)
        volume.initialize(repeating: 0.8, count: n)
        panorama.initialize(repeating: 0, count: n)
        afinacao.initialize(repeating: 1, count: n)

        reais = .allocate(capacity: 4)
        inteiros = .allocate(capacity: 5)
        reais.initialize(repeating: 0, count: 4)
        inteiros.initialize(repeating: 0, count: 5)

        for faixa in 0..<n {
            amostraDaFaixa[faixa] = Int32(CatalogoDeSamples.indiceGlobal(faixa: faixa, som: 0))
            if faixa < CatalogoDeSamples.volumeInicial.count {
                volume[faixa] = CatalogoDeSamples.volumeInicial[faixa]
            }
            if faixa < CatalogoDeSamples.grupoDeCorte.count {
                grupoDeCorte[faixa] = CatalogoDeSamples.grupoDeCorte[faixa]
            }
        }

        bpm = 100
        swing = 0
        volumeGeral = 0.85
        passoAtual = -1
    }

    deinit {
        let n = Self.numeroDeFaixas
        let celulas = Self.totalDeCelulas

        velocidade.deinitialize(count: celulas); velocidade.deallocate()
        deslocamento.deinitialize(count: celulas); deslocamento.deallocate()
        subBatidas.deinitialize(count: celulas); subBatidas.deallocate()

        for p in [amostraDaFaixa, silenciada, gatilhoManual, grupoDeCorte] {
            p.deinitialize(count: n); p.deallocate()
        }
        for p in [volume, panorama, afinacao] {
            p.deinitialize(count: n); p.deallocate()
        }
        reais.deinitialize(count: 4); reais.deallocate()
        inteiros.deinitialize(count: 5); inteiros.deallocate()
    }
}
