//  Tema.swift
//  GrooveGary Mobile
//
//  Paleta da 294 Records, a mesma dos plugins de desktop: fundo quase preto
//  com dois destaques de alta saturação. O app é escuro fixo — não segue o
//  modo claro do sistema — porque é a mesma identidade dos plugins e porque
//  uma grade de passos precisa de contraste alto para ser lida de relance.

import SwiftUI

enum Tema {

    // MARK: - Cores

    static let fundo        = Color(hex: 0x14141F)
    static let painel       = Color(hex: 0x1C1C2B)
    static let painelAlto   = Color(hex: 0x24243A)
    static let borda        = Color(hex: 0x2E2E44)

    static let lime         = Color(hex: 0xE2FF6B)
    static let mint         = Color(hex: 0x00FFC3)

    static let texto        = Color(hex: 0xE8E8F0)
    static let textoFraco   = Color(hex: 0x8A8AA0)
    static let textoApagado = Color(hex: 0x55556A)

    static let perigo       = Color(hex: 0xFF6B6B)

    static func cor(_ c: CorFaixa) -> Color {
        switch c {
        case .lime: return lime
        case .mint: return mint
        }
    }

    // MARK: - Métricas
    //
    // A grade tem 16 colunas e precisa caber na largura de um iPhone. Com a
    // coluna de nomes em 96 pt sobram ~272 pt no aparelho mais estreito
    // atualmente em uso (iPhone SE, 320 pt de largura útil), o que dá 17 pt
    // por passo. É apertado para um alvo de toque, e é por isso que a célula é
    // um retângulo alto: a altura de 30 pt compensa a largura na hora de
    // acertar o dedo, e o gesto de arrastar permite pintar vários passos sem
    // precisar acertar cada um isoladamente.

    static let larguraDoRotulo: CGFloat = 96
    /// A linha se ajusta à altura que sobrar na tela, entre estes limites.
    static let alturaMinimaDaLinha: CGFloat = 24
    static let alturaMaximaDaLinha: CGFloat = 38
    static let espacoDaCelula: CGFloat = 2
    static let raio: CGFloat = 7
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
    var preenchimento: CGFloat = 12
    @ViewBuilder var conteudo: Conteudo

    var body: some View {
        conteudo
            .padding(preenchimento)
            .background(
                RoundedRectangle(cornerRadius: Tema.raio + 3, style: .continuous)
                    .fill(Tema.painel)
                    .overlay(
                        RoundedRectangle(cornerRadius: Tema.raio + 3, style: .continuous)
                            .stroke(Tema.borda, lineWidth: 1)
                    )
            )
    }
}

/// Rótulo pequeno em maiúsculas, usado acima dos controles.
struct RotuloDeSecao: View {
    let texto: String
    var body: some View {
        Text(texto.uppercased())
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .tracking(1.2)
            .foregroundStyle(Tema.textoFraco)
    }
}

/// Botão redondo de destaque (mute, solo, pad).
struct BotaoCompacto: View {
    let titulo: String
    let ativo: Bool
    var corAtiva: Color = Tema.lime
    let acao: () -> Void

    var body: some View {
        Button(action: acao) {
            Text(titulo)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(ativo ? Tema.fundo : Tema.textoFraco)
                .frame(width: 28, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(ativo ? corAtiva : Tema.painelAlto)
                )
        }
        .buttonStyle(.plain)
    }
}
