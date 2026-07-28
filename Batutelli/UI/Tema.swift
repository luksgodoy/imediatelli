//  Tema.swift
//  Batutelli Mobile
//
//  Paleta do Batutelli VST3/AU, amostrada pixel a pixel da tela do plugin —
//  não são cores aproximadas de memória.
//
//  Duas cores são estimativas, e vale dizer qual: TOM e TEXTURA aparecem na
//  captura só no quadradinho de 25% de opacidade da lista de tracks, nunca
//  numa célula acesa. As duas foram reconstruídas a partir do quadradinho
//  (vermelho de tijolo e verde) e podem sair um tom fora do plugin.
//
//  O app é escuro fixo, sem seguir o modo do sistema: é a identidade da 294
//  Records e uma grade de passos precisa de contraste alto para ser lida de
//  relance.

import SwiftUI

enum Tema {

    // MARK: - Cores da moldura

    static let fundo          = Color(hex: 0x0D0D15)
    static let painel         = Color(hex: 0x191925)
    static let celulaApagada  = Color(hex: 0x11111B)
    static let painelAlto     = Color(hex: 0x2B2B39)
    static let borda          = Color(hex: 0x24243A)

    static let amarelo        = Color(hex: 0xF8D45D)   // título, GERAR
    static let ciano          = Color(hex: 0x71E5EE)   // 294 RECORDS
    static let verde          = Color(hex: 0x84E059)   // BPM, EVOLUIR
    static let rosa           = Color(hex: 0xEB4F98)   // VAR, ALEATORIO, STOP

    static let texto          = Color(hex: 0xC8C8D8)
    static let textoFraco     = Color(hex: 0x6A6A80)
    static let textoApagado   = Color(hex: 0x3E3E52)

    /// Cor de destaque de uma track, vinda do catálogo.
    static func cor(_ faixa: FaixaCatalogo) -> Color { Color(hex: faixa.cor) }

    // MARK: - Métricas
    //
    // São 10 tracks e 16 passos numa tela de celular. A linha se ajusta ao que
    // sobrar de altura, entre os limites abaixo; abaixo do mínimo a grade
    // deixaria de ser tocável, acima do máximo sobraria espaço morto.

    static let larguraDoRotulo: CGFloat = 74
    static let alturaMinimaDaLinha: CGFloat = 14
    static let alturaMaximaDaLinha: CGFloat = 32
    static let espacoDaCelula: CGFloat = 2
    static let raio: CGFloat = 4

    // MARK: - Tipografia
    //
    // O plugin usa uma fonte de pixel. Ela não é redistribuível junto com o
    // app, então aqui a escolha é a monoespaçada do sistema — mantém o ar de
    // terminal sem fingir ser a mesma fonte.

    static func mono(_ tamanho: CGFloat, _ peso: Font.Weight = .regular) -> Font {
        .system(size: tamanho, weight: peso, design: .monospaced)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: 1.0
        )
    }
}

// MARK: - Peças reaproveitadas

/// Caixa escura padrão do app.
struct Painel<Conteudo: View>: View {
    var preenchimento: CGFloat = 10
    @ViewBuilder var conteudo: Conteudo

    var body: some View {
        conteudo
            .padding(preenchimento)
            .background(
                RoundedRectangle(cornerRadius: Tema.raio + 2, style: .continuous)
                    .fill(Tema.painel)
                    .overlay(
                        RoundedRectangle(cornerRadius: Tema.raio + 2, style: .continuous)
                            .stroke(Tema.borda, lineWidth: 1)
                    )
            )
    }
}

/// Rótulo pequeno em maiúsculas, usado acima dos controles.
struct RotuloDeSecao: View {
    let texto: String
    var cor: Color = Tema.textoFraco
    var body: some View {
        Text(texto.uppercased())
            .font(Tema.mono(9, .semibold))
            .tracking(0.8)
            .foregroundStyle(cor)
    }
}

/// Botão retangular de comando, no estilo dos do painel ALEATORIO do VST.
struct BotaoDeComando: View {
    let titulo: String
    var fundo: Color = Tema.painelAlto
    var corDoTexto: Color = Tema.texto
    var altura: CGFloat = 32
    var tamanhoDaFonte: CGFloat = 12
    var habilitado: Bool = true
    let acao: () -> Void

    var body: some View {
        Button(action: acao) {
            Text(titulo)
                .font(Tema.mono(tamanhoDaFonte, .bold))
                .tracking(0.6)
                .foregroundStyle(habilitado ? corDoTexto : Tema.textoApagado)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(maxWidth: .infinity)
                .frame(height: altura)
                .background(
                    RoundedRectangle(cornerRadius: Tema.raio, style: .continuous)
                        .fill(habilitado ? fundo : Tema.painelAlto.opacity(0.5))
                )
        }
        .buttonStyle(.plain)
        .disabled(!habilitado)
    }
}
