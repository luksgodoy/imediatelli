//  PainelDaFaixa.swift
//  GrooveGary Mobile
//
//  Controles da faixa selecionada, com a escolha do som em destaque.
//
//  É aqui que mora a diferença em relação ao GrooveGary de desktop: em vez de
//  um botão que abre o seletor de arquivos do sistema, a faixa mostra os seus
//  5 sons lado a lado. Todos já estão carregados em memória, então trocar é
//  instantâneo e tocar no som já dá a pré-escuta.

import SwiftUI

struct PainelDaFaixa: View {
    @ObservedObject var modelo: ModeloDoApp
    @Binding var mostrandoKit: Bool

    private var indice: Int { modelo.faixaSelecionada }
    private var faixa: FaixaCatalogo { modelo.faixas[indice] }
    private var cor: Color { Tema.cor(faixa.cor) }

    var body: some View {
        Painel {
            VStack(alignment: .leading, spacing: 12) {
                cabecalho
                seletorDeSons
                controles
            }
        }
    }

    // MARK: - Cabeçalho

    private var cabecalho: some View {
        HStack(spacing: 8) {
            Circle().fill(cor).frame(width: 8, height: 8)
            Text(faixa.nome)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(Tema.texto)
                .lineLimit(1)

            Spacer(minLength: 0)

            BotaoCompacto(titulo: "M", ativo: modelo.mudo[indice], corAtiva: Tema.perigo) {
                modelo.alternarMudo(faixa: indice)
                vibracaoLeve()
            }
            .accessibilityLabel(modelo.mudo[indice] ? "Tirar mudo" : "Emudecer faixa")

            BotaoCompacto(titulo: "S", ativo: modelo.solo[indice], corAtiva: Tema.mint) {
                modelo.alternarSolo(faixa: indice)
                vibracaoLeve()
            }
            .accessibilityLabel(modelo.solo[indice] ? "Tirar solo" : "Solar faixa")

            Button {
                modelo.limparFaixa(indice)
                vibracaoLeve()
            } label: {
                Image(systemName: "eraser")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Tema.textoFraco)
                    .frame(width: 28, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Tema.painelAlto)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Limpar passos desta faixa")

            Button {
                mostrandoKit = true
            } label: {
                Text("KIT")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(Tema.fundo)
                    .frame(width: 40, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Tema.mint)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Abrir o kit completo")
        }
    }

    // MARK: - Os 5 sons da faixa

    private var seletorDeSons: some View {
        VStack(alignment: .leading, spacing: 5) {
            RotuloDeSecao(texto: "Som da faixa")
            HStack(spacing: 5) {
                ForEach(Array(faixa.sons.enumerated()), id: \.element.id) { posicao, som in
                    let escolhido = modelo.somSelecionado[indice] == posicao
                    Button {
                        modelo.escolherSom(faixa: indice, som: posicao)
                        vibracaoLeve()
                    } label: {
                        Text(som.rotulo)
                            .font(.system(size: 11, weight: escolhido ? .bold : .medium,
                                          design: .rounded))
                            .foregroundStyle(escolhido ? Tema.fundo : Tema.textoFraco)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(.horizontal, 2)
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(escolhido ? cor : Tema.painelAlto)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(som.rotulo)
                    .accessibilityAddTraits(escolhido ? [.isSelected] : [])
                    .accessibilityHint("Escolhe este som e toca uma vez")
                }
            }
        }
    }

    // MARK: - Volume, panorama e afinação

    private var controles: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                DeslizanteCompacto(
                    titulo: "Volume", valor: volumeDaFaixa, limites: 0...1, cor: cor
                ) { String(format: "%.0f%%", $0 * 100) }

                DeslizanteCompacto(
                    titulo: "Panorama", valor: panoramaDaFaixa, limites: -1...1,
                    cor: cor, bipolar: true, formatar: textoDePanorama
                )
            }
            DeslizanteCompacto(
                titulo: "Afinação", valor: afinacaoEmSemitons, limites: -12...12, cor: cor
            ) { String(format: "%+.0f semitons", $0) }
        }
    }

    private var volumeDaFaixa: Binding<Double> {
        Binding(
            get: { Double(modelo.volume[indice]) },
            set: { modelo.definirVolume(faixa: indice, $0) }
        )
    }

    private var panoramaDaFaixa: Binding<Double> {
        Binding(
            get: { Double(modelo.panorama[indice]) },
            set: { modelo.definirPanorama(faixa: indice, $0) }
        )
    }

    /// O motor trabalha com fator de reprodução (1 = original), mas quem usa
    /// pensa em semitons. A conversão fica aqui, na borda da interface.
    private var afinacaoEmSemitons: Binding<Double> {
        Binding(
            get: { 12.0 * log2(Double(modelo.afinacao[indice])) },
            set: { modelo.definirAfinacao(faixa: indice, pow(2.0, $0 / 12.0)) }
        )
    }

    private func textoDePanorama(_ v: Double) -> String {
        if abs(v) < 0.02 { return "centro" }
        return v < 0 ? String(format: "E %.0f", -v * 100)
                     : String(format: "D %.0f", v * 100)
    }
}
