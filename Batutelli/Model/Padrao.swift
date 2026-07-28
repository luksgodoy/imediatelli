//  Padrao.swift
//  Batutelli Mobile
//
//  O padrão de um compasso: o que cada uma das 10 tracks toca em cada um dos
//  16 passos.
//
//  Um passo não é mais ligado/desligado. Ele guarda três coisas, que é o que
//  o sorteio precisa para produzir groove em vez de ruído:
//
//    velocidade    0 = calado; acima disso, quão forte a batida sai
//    subBatidas    1 = uma batida; 2, 3 ou 4 dividem o passo (o ratchet)
//    deslocamento  fração de passo que a batida atrasa ou adianta
//
//  O deslocamento é o micro-timing. Ele é gravado no padrão, e não calculado
//  na hora de tocar, porque assim uma frase sorteada soa exatamente igual toda
//  vez que dá a volta — o balanço faz parte do padrão, não é tremor aleatório.

import Foundation

struct Padrao: Codable, Equatable {

    static let numeroDeFaixas = CatalogoDeSamples.numeroDeFaixas
    static let numeroDePassos = 16
    static let numeroDeCelulas = numeroDeFaixas * numeroDePassos

    /// 0 = passo calado. Acima de zero, ganho da batida (0,2 a 1,0).
    var velocidade: [Float]
    /// Batidas dentro do passo: 1 (normal), 2, 3 ou 4.
    var subBatidas: [Int32]
    /// Fração de passo, de -0,15 a +0,15. Negativo adianta, positivo atrasa.
    var deslocamento: [Float]

    init() {
        velocidade = Array(repeating: 0, count: Self.numeroDeCelulas)
        subBatidas = Array(repeating: 1, count: Self.numeroDeCelulas)
        deslocamento = Array(repeating: 0, count: Self.numeroDeCelulas)
    }

    static func indice(faixa: Int, passo: Int) -> Int {
        faixa * numeroDePassos + passo
    }

    func ligado(faixa: Int, passo: Int) -> Bool {
        velocidade[Self.indice(faixa: faixa, passo: passo)] > 0
    }

    func velocidade(faixa: Int, passo: Int) -> Float {
        velocidade[Self.indice(faixa: faixa, passo: passo)]
    }

    func subBatidas(faixa: Int, passo: Int) -> Int {
        Int(subBatidas[Self.indice(faixa: faixa, passo: passo)])
    }

    mutating func desligar(faixa: Int, passo: Int) {
        let i = Self.indice(faixa: faixa, passo: passo)
        velocidade[i] = 0
        subBatidas[i] = 1
        deslocamento[i] = 0
    }

    mutating func ligar(faixa: Int, passo: Int, velocidade v: Float,
                        subBatidas s: Int32 = 1, deslocamento d: Float = 0) {
        let i = Self.indice(faixa: faixa, passo: passo)
        velocidade[i] = min(max(v, 0.2), 1.0)
        subBatidas[i] = min(max(s, 1), 4)
        deslocamento[i] = min(max(d, -0.15), 0.15)
    }

    mutating func limparFaixa(_ faixa: Int) {
        for passo in 0..<Self.numeroDePassos { desligar(faixa: faixa, passo: passo) }
    }

    mutating func limparTudo() {
        for faixa in 0..<Self.numeroDeFaixas { limparFaixa(faixa) }
    }

    func batidasDaFaixa(_ faixa: Int) -> [Int] {
        (0..<Self.numeroDePassos).filter { ligado(faixa: faixa, passo: $0) }
    }

    var totalDeBatidas: Int {
        velocidade.reduce(0) { $1 > 0 ? $0 + 1 : $0 }
    }

    /// Verdadeiro se um padrão restaurado do disco tem o formato esperado.
    /// Uma versão antiga do app, ou um arquivo truncado, cairia aqui em vez de
    /// deixar o app abrir num estado meio preenchido.
    var temFormatoValido: Bool {
        velocidade.count == Self.numeroDeCelulas
            && subBatidas.count == Self.numeroDeCelulas
            && deslocamento.count == Self.numeroDeCelulas
    }
}
