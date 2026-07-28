//  PadroesPreset.swift
//  GrooveGary Mobile
//
//  Padrões que já vêm no app, para o usuário ter som no primeiro toque em vez
//  de uma grade vazia.
//
//  A notação é uma linha de 16 caracteres por faixa, na ordem do catálogo:
//      .  passo desligado
//      x  passo ligado
//      X  passo ligado e acentuado
//
//  Escrever assim deixa o padrão legível e editável direto no código — é bem
//  mais fácil de conferir do que uma máscara de bits em hexadecimal.

import Foundation

struct PadraoPreset {
    let nome: String
    let bpm: Float
    let swing: Float
    /// Uma linha por faixa, na ordem: Bumbo, Caixa, Chimbal Fechado,
    /// Chimbal Aberto, Palma, Tom, Percussão, Prato.
    let linhas: [String]
    /// Som escolhido em cada faixa (0 a 4). Vazio = primeiro som de cada uma.
    let sons: [Int]

    static let todos: [PadraoPreset] = [
        PadraoPreset(
            nome: "Casa",
            bpm: 124, swing: 0.0,
            linhas: [
                "X...X...X...X...",   // Bumbo
                "....x.......x...",   // Caixa
                "..x...x...x...x.",   // Chimbal Fechado
                "......x.......x.",   // Chimbal Aberto
                "....x.......x...",   // Palma
                "................",   // Tom
                "................",   // Percussão
                "X...............",   // Prato
            ],
            sons: [0, 0, 1, 4, 0, 0, 0, 0]
        ),

        PadraoPreset(
            nome: "Hip-Hop",
            bpm: 92, swing: 0.16,
            linhas: [
                "X.....x..X......",
                "....X.......X...",
                "x.x.x.x.x.x.x.x.",
                "................",
                "................",
                "................",
                "..............x.",
                "................",
            ],
            sons: [4, 2, 4, 0, 0, 0, 2, 0]
        ),

        PadraoPreset(
            nome: "Trap",
            bpm: 140, swing: 0.0,
            linhas: [
                "X.....X...X.....",
                "........X.......",
                "x.xxx.x.x.xxxxxx",
                "................",
                "........x.......",
                "................",
                "................",
                "................",
            ],
            sons: [2, 1, 1, 0, 3, 0, 0, 0]
        ),

        PadraoPreset(
            nome: "Rock",
            bpm: 118, swing: 0.0,
            linhas: [
                "X.......X...x...",
                "....X.......X...",
                "x.x.x.x.x.x.x.x.",
                "................",
                "................",
                "..............x.",
                "................",
                "X...............",
            ],
            sons: [0, 2, 0, 0, 0, 1, 0, 0]
        ),

        PadraoPreset(
            nome: "Quebrado",
            bpm: 104, swing: 0.22,
            linhas: [
                "X....x..x...X...",
                "....X..x....X...",
                "x.xxx.x.x.xxx.x.",
                "..........x.....",
                "................",
                ".....x....x.....",
                "..x....x..x....x",
                "................",
            ],
            sons: [3, 4, 4, 1, 0, 2, 3, 0]
        ),

        PadraoPreset(
            nome: "Vazio",
            bpm: 100, swing: 0.0,
            linhas: Array(repeating: "................", count: 8),
            sons: []
        ),
    ]

    /// Converte uma linha em (máscara de passos, máscara de acentos).
    static func mascaras(de linha: String) -> (Int32, Int32) {
        var passos: Int32 = 0
        var acentos: Int32 = 0
        for (i, c) in linha.enumerated() where i < EstadoCompartilhado.numeroDePassos {
            let bit: Int32 = 1 << Int32(i)
            if c == "x" || c == "X" { passos |= bit }
            if c == "X" { acentos |= bit }
        }
        return (passos, acentos)
    }
}
