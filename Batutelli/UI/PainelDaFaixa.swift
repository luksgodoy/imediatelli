//  PainelDaFaixa.swift
//  Batutelli Mobile
//
//  Controles da track selecionada, com a escolha do som em destaque.
//
//  É aqui que mora a diferença em relação ao Batutelli de desktop: lá cada
//  linha recebe um arquivo arrastado do Finder; aqui a track mostra os seus
//  5 sons lado a lado. Todos já estão carregados na memória, então trocar é
//  instantâneo e tocar no som já dá a pré-escuta.

import SwiftUI

struct PainelDaFaixa: View {
    @ObservedObject var modelo: ModeloDoApp

    private var indice: Int { modelo.faixaSelecionada }
    private var faixa: FaixaCatalogo { modelo.faixas[indice] }
    private var cor: Color { Tema.cor(faixa) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            cabecalho
            seletorDeSons
            controles
        }
    }

    private var cabecalho: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 1).fill(cor).frame(width: 8, height: 8)
            Text(faixa.codigo)
                .font(Tema.mono(13, .heavy))
                .foregroundStyle(cor)
            Text(faixa.nome)
                .font(Tema.mono(10, .regular))
                .foregroundStyle(Tema.textoFraco)
                .lineLimit(1)

            Spacer(minLength: 0)

            botao("M", ativo: modelo.mudo[indice], corAtiva: Tema.rosa) {
                modelo.alternarMudo(faixa: indice)
            }
            .accessibilityLabel(modelo.mudo[indice] ? "Tirar mudo" : "Emudecer track")

            botao("S", ativo: modelo.solo[indice], corAtiva: Tema.ciano) {
                modelo.alternarSolo(faixa: indice)
            }
            .accessibilityLabel(modelo.solo[indice] ? "Tirar solo" : "Solar track")

            botao("×", ativo: false, corAtiva: Tema.rosa) {
                modelo.limparFaixa(indice)
            }
            .accessibilityLabel("Limpar os passos desta track")

            botao("▶", ativo: false, corAtiva: Tema.verde) {
                modelo.tocarPad(faixa: indice)
            }
            .accessibilityLabel("Ouvir \(faixa.nome)")
        }
    }

    private func botao(_ titulo: String, ativo: Bool, corAtiva: Color,
                       acao: @escaping () -> Void) -> some View {
        Button {
            acao()
            vibracaoLeve()
        } label: {
            Text(titulo)
                .font(Tema.mono(10, .bold))
                .foregroundStyle(ativo ? Tema.fundo : Tema.textoFraco)
                .frame(width: 26, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(ativo ? corAtiva : Tema.painelAlto)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Os 5 sons da track

    private var seletorDeSons: some View {
        HStack(spacing: 4) {
            ForEach(Array(faixa.sons.enumerated()), id: \.element.id) { posicao, som in
                let escolhido = modelo.somSelecionado[indice] == posicao
                Button {
                    modelo.escolherSom(faixa: indice, som: posicao)
                    vibracaoLeve()
                } label: {
                    Text(som.rotulo)
                        .font(Tema.mono(10, escolhido ? .bold : .regular))
                        .foregroundStyle(escolhido ? Tema.fundo : Tema.textoFraco)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                        .padding(.horizontal, 2)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: Tema.raio, style: .continuous)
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

    // MARK: - Volume, panorama e afinação

    private var controles: some View {
        HStack(spacing: 10) {
            DeslizanteCompacto(titulo: "Nível", valor: volumeDaFaixa,
                               limites: 0...1, cor: cor) {
                String(format: "%.0f%%", $0 * 100)
            }
            DeslizanteCompacto(titulo: "Pan", valor: panoramaDaFaixa,
                               limites: -1...1, cor: cor, bipolar: true,
                               formatar: textoDePanorama)
            DeslizanteCompacto(titulo: "Tune", valor: afinacaoEmSemitons,
                               limites: -12...12, cor: cor) {
                String(format: "%+.0f st", $0)
            }
        }
    }

    private var volumeDaFaixa: Binding<Double> {
        Binding(get: { Double(modelo.volume[indice]) },
                set: { modelo.definirVolume(faixa: indice, $0) })
    }

    private var panoramaDaFaixa: Binding<Double> {
        Binding(get: { Double(modelo.panorama[indice]) },
                set: { modelo.definirPanorama(faixa: indice, $0) })
    }

    /// O motor trabalha com fator de reprodução (1 = original), mas quem usa
    /// pensa em semitons. A conversão fica aqui, na borda da interface.
    private var afinacaoEmSemitons: Binding<Double> {
        Binding(get: { 12.0 * log2(Double(modelo.afinacao[indice])) },
                set: { modelo.definirAfinacao(faixa: indice, pow(2.0, $0 / 12.0)) })
    }

    private func textoDePanorama(_ v: Double) -> String {
        if abs(v) < 0.02 { return "C" }
        return v < 0 ? String(format: "E%.0f", -v * 100) : String(format: "D%.0f", v * 100)
    }
}
