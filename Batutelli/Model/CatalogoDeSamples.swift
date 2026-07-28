//  CatalogoDeSamples.swift
//  Batutelli Mobile
//
//  Descrição das 10 tracks e dos sons de cada uma. As entradas em si vivem em
//  CatalogoGerado.swift, escrito por Tools/gerar_samples.py junto com os .wav.
//
//  Códigos, nomes e cores são os mesmos do Batutelli VST3/AU, para que quem
//  usa os dois não precise reaprender nada.

import Foundation

/// Um dos 5 sons pré-carregados de uma track.
struct SomCatalogo: Identifiable, Hashable {
    /// Identificador estável, usado na persistência.
    let id: String
    /// Nome mostrado ao usuário.
    let rotulo: String
    /// Nome do .wav no bundle, sem extensão.
    let arquivo: String
}

/// Uma track do sequenciador.
struct FaixaCatalogo: Identifiable, Hashable {
    let id: String
    /// Sigla curta da grade: BD1, SD, CH...
    let codigo: String
    /// Nome por extenso: BUMBO 1, CAIXA, CHIMBAL FECH...
    let nome: String
    /// Posição na grade, 0 a 9.
    let indice: Int
    /// Cor de destaque, amostrada da tela do VST.
    let cor: UInt32
    let sons: [SomCatalogo]

    static func == (a: FaixaCatalogo, b: FaixaCatalogo) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum CatalogoDeSamples {

    static let faixas = faixasPadrao

    static let numeroDeFaixas = faixasPadrao.count
    static let sonsPorFaixa = 5

    /// Índice linear de um som no banco de amostras: track * 5 + som.
    static func indiceGlobal(faixa: Int, som: Int) -> Int {
        faixa * sonsPorFaixa + som
    }

    /// Nomes de arquivo na ordem do índice global — é assim que o
    /// BancoDeSamples carrega tudo de uma vez na abertura do app.
    static let arquivosEmOrdem: [String] = faixasPadrao.flatMap { $0.sons.map(\.arquivo) }

    /// Volume inicial por track.
    ///
    /// As amostras são normalizadas em pico, o que deixa os graves com muito
    /// mais energia média que os agudos (o bumbo mede RMS ~0,34 e o chimbal
    /// ~0,08). Estes valores compensam isso e dão um kit já equilibrado ao
    /// abrir o app; o usuário ajusta a partir daí.
    static let volumeInicial: [Float] = [
        0.92,  // BD1  BUMBO 1
        0.70,  // BD2  BUMBO 2   — secundário, entra por baixo do primeiro
        0.82,  // SD   CAIXA
        0.72,  // CP   PALMA
        0.62,  // CH   CHIMBAL FECH
        0.58,  // OH   CHIMBAL ABER
        0.75,  // TT   TOM
        0.66,  // RS   ARO
        0.68,  // PC   PERCUSSAO
        0.50,  // LP   TEXTURA    — camada de fundo, não deve puxar a atenção
    ]

    /// Tracks que se cortam entre si. Tracks com o mesmo grupo (diferente de
    /// zero) nunca soam juntas: disparar uma silencia a outra, como acontece
    /// num chimbal de verdade, em que fechar o pedal mata o som aberto.
    static let grupoDeCorte: [Int32] = [
        0,  // BD1
        0,  // BD2
        0,  // SD
        0,  // CP
        1,  // CH  ─┐ mesmo grupo
        1,  // OH  ─┘
        0,  // TT
        0,  // RS
        0,  // PC
        0,  // LP
    ]
}
