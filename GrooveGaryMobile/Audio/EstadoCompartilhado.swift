//  EstadoCompartilhado.swift
//  GrooveGary Mobile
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
//  Como funciona: todo estado compartilhado — vetores E escalares — mora num
//  bloco de memória cru, alocado uma única vez, com campos de 32 bits
//  alinhados. A UI escreve através das propriedades calculadas daqui; o motor
//  guarda os ponteiros e lê direto, sem tocar em nenhum objeto.
//
//  Os escalares ficam em memória crua pelo mesmo motivo dos vetores: se
//  fossem propriedades armazenadas desta classe, cada leitura no render seria
//  um acesso a uma referência de classe, que o compilador tem liberdade de
//  cercar com retain/release.
//
//  Por que ler sem sincronização é seguro na prática: em arm64 uma carga ou
//  escrita de 32 bits alinhada não pode ser dividida ao meio — a thread de
//  áudio sempre lê ou o valor antigo inteiro, ou o novo inteiro, nunca uma
//  mistura. O que ela não tem é garantia de *quando* enxerga o valor novo:
//  pode continuar vendo o antigo por um bloco. Para um sequenciador isso é
//  irrelevante — um passo ligado aparece no máximo ~5 ms depois.
//
//  A ressalva honesta: isto é uma corrida de dados perante o modelo de memória
//  formal do Swift, ainda que a leitura rasgada seja impossível no hardware
//  alvo. A alternativa formalmente correta seria `Atomic` do módulo
//  Synchronization (iOS 18+), ao custo de lidar com tipos não-copiáveis em
//  ponteiro. Se o alvo mínimo subir para iOS 18, vale trocar.

import Foundation

final class EstadoCompartilhado {

    static let numeroDeFaixas = CatalogoDeSamples.numeroDeFaixas
    static let numeroDePassos = 16

    // MARK: - Vetores por faixa (escritos pela UI, lidos pelo áudio)

    /// Máscara de 16 bits por faixa: bit N ligado = passo N toca.
    let passos: UnsafeMutablePointer<Int32>

    /// Máscara de 16 bits por faixa: bit N ligado = passo N é acentuado.
    let acentos: UnsafeMutablePointer<Int32>

    /// Índice global no banco de amostras (faixa * 5 + som escolhido).
    let amostraDaFaixa: UnsafeMutablePointer<Int32>

    /// 1 = faixa emudecida (por mute direto ou por solo em outra faixa).
    let silenciada: UnsafeMutablePointer<Int32>

    /// A UI escreve 1 para tocar a faixa imediatamente (modo pad).
    /// A thread de áudio consome e devolve a zero.
    let gatilhoManual: UnsafeMutablePointer<Int32>

    /// Grupo de corte por faixa, copiado do catálogo aqui para que o motor
    /// não precise ler um Array estático durante o render.
    let grupoDeCorte: UnsafeMutablePointer<Int32>

    /// Volume linear por faixa, 0 a 1.
    let volume: UnsafeMutablePointer<Float>

    /// Panorama por faixa, -1 (esquerda) a +1 (direita).
    let panorama: UnsafeMutablePointer<Float>

    /// Fator de reprodução por faixa. 1 = original, 2 = uma oitava acima.
    let afinacao: UnsafeMutablePointer<Float>

    // MARK: - Escalares
    //
    // Os índices são fixos e aparecem literalmente no motor, onde qualquer
    // constante nomeada custaria uma inicialização preguiçosa por acesso.
    //
    //   escalares: 0 = BPM · 1 = swing · 2 = volume geral · 3 = pico de saída
    //   inteiros:  0 = tocando · 1 = passo atual

    let escalares: UnsafeMutablePointer<Float>
    let inteiros: UnsafeMutablePointer<Int32>

    // MARK: - Acesso pela interface

    var bpm: Float {
        get { escalares[0] } set { escalares[0] = newValue }
    }
    var swing: Float {
        get { escalares[1] } set { escalares[1] = newValue }
    }
    var volumeGeral: Float {
        get { escalares[2] } set { escalares[2] = newValue }
    }
    /// Pico do último bloco, para o medidor. Só o áudio escreve.
    var picoDeSaida: Float { escalares[3] }

    var tocando: Int32 {
        get { inteiros[0] } set { inteiros[0] = newValue }
    }
    /// Passo que está soando agora, ou -1 quando parado.
    var passoAtual: Int32 {
        get { inteiros[1] } set { inteiros[1] = newValue }
    }

    // MARK: - Ciclo de vida

    init() {
        let n = Self.numeroDeFaixas

        passos = .allocate(capacity: n)
        acentos = .allocate(capacity: n)
        amostraDaFaixa = .allocate(capacity: n)
        silenciada = .allocate(capacity: n)
        gatilhoManual = .allocate(capacity: n)
        grupoDeCorte = .allocate(capacity: n)
        volume = .allocate(capacity: n)
        panorama = .allocate(capacity: n)
        afinacao = .allocate(capacity: n)
        escalares = .allocate(capacity: 4)
        inteiros = .allocate(capacity: 2)

        passos.initialize(repeating: 0, count: n)
        acentos.initialize(repeating: 0, count: n)
        amostraDaFaixa.initialize(repeating: 0, count: n)
        silenciada.initialize(repeating: 0, count: n)
        gatilhoManual.initialize(repeating: 0, count: n)
        grupoDeCorte.initialize(repeating: 0, count: n)
        volume.initialize(repeating: 0.8, count: n)
        panorama.initialize(repeating: 0, count: n)
        afinacao.initialize(repeating: 1, count: n)
        escalares.initialize(repeating: 0, count: 4)
        inteiros.initialize(repeating: 0, count: 2)

        for faixa in 0..<n {
            // Cada faixa começa apontando para o seu primeiro som.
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
        for p in [passos, acentos, amostraDaFaixa, silenciada, gatilhoManual, grupoDeCorte] {
            p.deinitialize(count: n)
            p.deallocate()
        }
        for p in [volume, panorama, afinacao] {
            p.deinitialize(count: n)
            p.deallocate()
        }
        escalares.deinitialize(count: 4)
        escalares.deallocate()
        inteiros.deinitialize(count: 2)
        inteiros.deallocate()
    }
}
