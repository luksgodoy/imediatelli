//  BarraDeTransporte.swift
//  Batutelli Mobile
//
//  Cabeçalho e transporte, na mesma disposição do VST: identidade à esquerda,
//  posição no compasso no meio, andamento e variação à direita.

import SwiftUI

struct BarraDeTransporte: View {
    @ObservedObject var modelo: ModeloDoApp
    @State private var batidasDoTap: [Date] = []

    var body: some View {
        Painel {
            VStack(spacing: 8) {
                identidade
                HStack(alignment: .center, spacing: 10) {
                    botaoTocar
                    andamento
                    Spacer(minLength: 0)
                    botaoTap
                    leituraDeEstado
                }
            }
        }
    }

    // MARK: - Identidade e posição

    private var identidade: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text("BATUTELLI")
                    .font(Tema.mono(17, .heavy))
                    .tracking(1.5)
                    .foregroundStyle(Tema.amarelo)
                Text("294 RECORDS · CAIXA DE RITMO")
                    .font(Tema.mono(7, .semibold))
                    .tracking(0.6)
                    .foregroundStyle(Tema.ciano)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text(textoDoPasso)
                    .font(Tema.mono(9, .semibold))
                    .foregroundStyle(Tema.textoFraco)
                    .monospacedDigit()
                MedidorDeNivel(nivel: modelo.nivel)
            }
        }
    }

    private var textoDoPasso: String {
        let passo = modelo.passoVisivel
        guard passo >= 0 else { return "PASSO --/16" }
        return String(format: "PASSO %02d/16", passo + 1)
    }

    // MARK: - Transporte

    private var botaoTocar: some View {
        Button {
            modelo.tocando.toggle()
            vibracaoLeve(.medium)
        } label: {
            Image(systemName: modelo.tocando ? "stop.fill" : "play.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Tema.fundo)
                .frame(width: 48, height: 48)
                .background(
                    RoundedRectangle(cornerRadius: Tema.raio + 2, style: .continuous)
                        .fill(modelo.tocando ? Tema.rosa : Tema.verde)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(modelo.tocando ? "Parar" : "Tocar")
    }

    private var andamento: some View {
        VStack(alignment: .leading, spacing: -2) {
            RotuloDeSecao(texto: "BPM")
            HStack(spacing: 6) {
                NumeroArrastavel(valor: $modelo.bpm, limites: 40...240, casas: 0,
                                 cor: Tema.verde)
                VStack(spacing: 2) {
                    passoDeBpm(sinal: "plus", delta: 1)
                    passoDeBpm(sinal: "minus", delta: -1)
                }
            }
        }
    }

    private func passoDeBpm(sinal: String, delta: Double) -> some View {
        Button {
            modelo.bpm = min(max(modelo.bpm + delta, 40), 240)
        } label: {
            Image(systemName: sinal)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(Tema.textoFraco)
                .frame(width: 22, height: 15)
                .background(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Tema.painelAlto)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(delta > 0 ? "Aumentar andamento" : "Diminuir andamento")
    }

    /// Bate o andamento com o dedo. Usa a média dos últimos intervalos e
    /// descarta a série se o usuário parar por mais de 2 s — sem isso, uma
    /// pausa entre duas batidas puxaria o andamento para valores absurdos.
    private var botaoTap: some View {
        Button {
            let agora = Date()
            if let ultima = batidasDoTap.last, agora.timeIntervalSince(ultima) > 2.0 {
                batidasDoTap.removeAll()
            }
            batidasDoTap.append(agora)
            if batidasDoTap.count > 5 { batidasDoTap.removeFirst() }

            if batidasDoTap.count >= 2 {
                var intervalos: [TimeInterval] = []
                for i in 1..<batidasDoTap.count {
                    intervalos.append(batidasDoTap[i].timeIntervalSince(batidasDoTap[i - 1]))
                }
                let media = intervalos.reduce(0, +) / Double(intervalos.count)
                if media > 0.05 { modelo.bpm = min(max(60.0 / media, 40), 240) }
            }
            vibracaoLeve()
        } label: {
            Text("TAP")
                .font(Tema.mono(11, .heavy))
                .foregroundStyle(Tema.ciano)
                .frame(width: 42, height: 40)
                .background(
                    RoundedRectangle(cornerRadius: Tema.raio, style: .continuous)
                        .fill(Tema.painelAlto)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Bater andamento")
    }

    private var leituraDeEstado: some View {
        VStack(alignment: .trailing, spacing: 1) {
            HStack(spacing: 4) {
                Text("VAR")
                    .font(Tema.mono(9, .semibold))
                    .foregroundStyle(Tema.textoFraco)
                Text(ModeloDoApp.nomesDasVariacoes[modelo.variacaoAtiva])
                    .font(Tema.mono(15, .heavy))
                    .foregroundStyle(Tema.rosa)
            }
            Text(String(format: "VOLTA %03d", modelo.volta))
                .font(Tema.mono(8, .regular))
                .foregroundStyle(Tema.textoApagado)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Variação \(ModeloDoApp.nomesDasVariacoes[modelo.variacaoAtiva]), "
                            + "volta \(modelo.volta)")
    }
}
