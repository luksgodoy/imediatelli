//  Controles.swift
//  GrooveGary Mobile
//
//  Controles reaproveitados pela barra de transporte e pelo painel da faixa.
//  O Slider nativo do iOS não aceita o visual do resto do app (trilha fina,
//  preenchimento na cor da faixa, marca de centro no panorama), então estes
//  são desenhados à mão sobre um DragGesture.

import SwiftUI
import UIKit

/// Trilha horizontal com rótulo e valor. Arrastar em qualquer ponto da trilha
/// move o valor; o toque simples também salta para a posição tocada.
struct DeslizanteCompacto: View {
    let titulo: String
    @Binding var valor: Double
    var limites: ClosedRange<Double> = 0...1
    var cor: Color = Tema.mint
    /// Desenha o preenchimento a partir do centro, para parâmetros bipolares
    /// como o panorama.
    var bipolar: Bool = false
    var formatar: (Double) -> String

    private let altura: CGFloat = 26

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                RotuloDeSecao(texto: titulo)
                Spacer(minLength: 0)
                Text(formatar(valor))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(cor)
                    .monospacedDigit()
            }
            GeometryReader { geo in
                let largura = max(geo.size.width, 1)
                let fracao = fracaoAtual
                ZStack(alignment: .leading) {
                    Capsule().fill(Tema.painelAlto)

                    if bipolar {
                        let centro = largura / 2
                        let x = centro + (fracao - 0.5) * largura
                        Capsule()
                            .fill(cor.opacity(0.75))
                            .frame(width: abs(x - centro))
                            .offset(x: min(x, centro))
                    } else {
                        Capsule()
                            .fill(cor.opacity(0.75))
                            .frame(width: largura * fracao)
                    }

                    Circle()
                        .fill(cor)
                        .frame(width: altura - 12, height: altura - 12)
                        .offset(x: (largura - (altura - 12)) * fracao)
                }
                .frame(height: altura)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { toque in
                            let f = min(max(toque.location.x / largura, 0), 1)
                            valor = limites.lowerBound
                                + f * (limites.upperBound - limites.lowerBound)
                        }
                )
            }
            .frame(height: altura)
        }
        .accessibilityElement()
        .accessibilityLabel(titulo)
        .accessibilityValue(formatar(valor))
        .accessibilityAdjustableAction { direcao in
            let passo = (limites.upperBound - limites.lowerBound) / 20
            switch direcao {
            case .increment: valor = min(valor + passo, limites.upperBound)
            case .decrement: valor = max(valor - passo, limites.lowerBound)
            default: break
            }
        }
    }

    private var fracaoAtual: Double {
        let amplitude = limites.upperBound - limites.lowerBound
        guard amplitude > 0 else { return 0 }
        return min(max((valor - limites.lowerBound) / amplitude, 0), 1)
    }
}

/// Número grande que se altera arrastando na horizontal. É como um andamento
/// se ajusta numa caixa de ritmo de verdade: sem alvo pequeno para acertar.
struct NumeroArrastavel: View {
    @Binding var valor: Double
    var limites: ClosedRange<Double>
    /// Quanto o valor muda por ponto de deslocamento do dedo.
    var sensibilidade: Double = 0.25
    var casas: Int = 0
    var cor: Color = Tema.lime

    @State private var valorAoIniciar: Double?

    var body: some View {
        Text(String(format: "%.\(casas)f", valor))
            .font(.system(size: 34, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(cor)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { toque in
                        let inicio = valorAoIniciar ?? valor
                        if valorAoIniciar == nil { valorAoIniciar = inicio }
                        let novo = inicio + Double(toque.translation.width) * sensibilidade
                        valor = min(max(novo, limites.lowerBound), limites.upperBound)
                    }
                    .onEnded { _ in valorAoIniciar = nil }
            )
            .accessibilityElement()
            .accessibilityValue(String(format: "%.\(casas)f", valor))
            .accessibilityAdjustableAction { direcao in
                switch direcao {
                case .increment: valor = min(valor + 1, limites.upperBound)
                case .decrement: valor = max(valor - 1, limites.lowerBound)
                default: break
                }
            }
    }
}

/// Medidor de pico da saída. Verde até -6 dBFS, âmbar depois, vermelho no topo.
struct MedidorDeNivel: View {
    let nivel: Double
    private let segmentos = 14

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<segmentos, id: \.self) { i in
                let limiar = Double(i + 1) / Double(segmentos)
                RoundedRectangle(cornerRadius: 1)
                    .fill(nivel >= limiar ? corDoSegmento(i) : Tema.painelAlto)
                    .frame(width: 4)
            }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }

    private func corDoSegmento(_ i: Int) -> Color {
        let f = Double(i) / Double(segmentos - 1)
        if f > 0.92 { return Tema.perigo }
        if f > 0.78 { return Tema.lime }
        return Tema.mint
    }
}

func vibracaoLeve(_ estilo: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
    UIImpactFeedbackGenerator(style: estilo).impactOccurred()
}
