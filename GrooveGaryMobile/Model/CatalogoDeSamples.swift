//  CatalogoDeSamples.swift
//  GrooveGary Mobile
//
//  Descrição das faixas e dos sons disponíveis. As entradas em si vivem em
//  CatalogoGerado.swift, que é escrito pelo script Tools/gerar_samples.py
//  junto com os .wav — assim catálogo e arquivos não saem de sincronia.

import Foundation

/// Cor de destaque de uma faixa na interface.
enum CorFaixa {
    case lime
    case mint
}

/// Um dos 5 sons pré-carregados de uma faixa.
struct SomCatalogo: Identifiable, Hashable {
    /// Identificador estável, usado na persistência do padrão.
    let id: String
    /// Nome mostrado ao usuário.
    let rotulo: String
    /// Nome do .wav no bundle, sem extensão.
    let arquivo: String
}

/// Uma faixa do sequenciador, com seus 5 sons.
struct FaixaCatalogo: Identifiable, Hashable {
    let id: String
    let nome: String
    /// Posição da faixa na grade (0 a 7).
    let indice: Int
    let cor: CorFaixa
    let sons: [SomCatalogo]

    static func == (a: FaixaCatalogo, b: FaixaCatalogo) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum CatalogoDeSamples {

    static let faixas = faixasPadrao

    static let numeroDeFaixas = faixasPadrao.count
    static let sonsPorFaixa = 5

    /// Índice linear de um som no banco de amostras: faixa * 5 + som.
    static func indiceGlobal(faixa: Int, som: Int) -> Int {
        faixa * sonsPorFaixa + som
    }

    /// Nomes de arquivo na mesma ordem do índice global — é assim que o
    /// BancoDeSamples carrega tudo de uma vez na abertura do app.
    static let arquivosEmOrdem: [String] = faixasPadrao.flatMap { $0.sons.map(\.arquivo) }

    /// Volume inicial por faixa.
    ///
    /// As amostras são normalizadas em pico, o que deixa os graves com muito
    /// mais energia média que os agudos (o bumbo mede RMS ~0,34 e o chimbal
    /// ~0,08). Estes valores compensam isso e dão um kit já equilibrado ao
    /// abrir o app; o usuário ajusta a partir daí.
    static let volumeInicial: [Float] = [
        0.92,  // Bumbo
        0.82,  // Caixa
        0.62,  // Chimbal Fechado
        0.58,  // Chimbal Aberto
        0.72,  // Palma
        0.75,  // Tom
        0.68,  // Percussão
        0.55,  // Prato
    ]

    /// Faixas que se cortam entre si. Faixas com o mesmo grupo (diferente de
    /// zero) nunca soam juntas: disparar uma silencia a outra, como acontece
    /// num chimbal de verdade, em que fechar o pedal mata o som aberto.
    static let grupoDeCorte: [Int32] = [
        0,  // Bumbo
        0,  // Caixa
        1,  // Chimbal Fechado  ─┐ mesmo grupo
        1,  // Chimbal Aberto   ─┘
        0,  // Palma
        0,  // Tom
        0,  // Percussão
        0,  // Prato
    ]
}
