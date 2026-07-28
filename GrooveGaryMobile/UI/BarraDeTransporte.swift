//  BarraDeTransporte.swift
//  GrooveGary Mobile
//
//  Tocar/parar, andamento, swing, volume geral e escolha de padrão.

import SwiftUI

struct BarraDeTransporte: View {
    @ObservedObject var modelo: ModeloDoApp
    @State private var batidasDoTap: [Date] = []

    var body: some View {
        Painel {
            VStack(spacing: 12) {
                cabecalho
                HStack(alignment: .center, spacing: 14) {
                    botaoTocar
                    blocoDeAndamento
                    Spacer(minLength: 0)
                    botaoTap
                }
                HStack(spacing: 14) {
                    DeslizanteCompacto(
                        titulo: "Swing", valor: $modelo.swing,
                        limites: 0...0.6, cor: Tema.mint
                    ) { String(format: "%.0f%%", $0 / 0.6 * 100) }

                    DeslizanteCompacto(
                        titulo: "Volume", valor: $modelo.volumeGeral,
                        limites: 0...1, cor: Tema.lime
                    ) { String(format: "%.0f%%", $0 * 100) }
                }
            }
        }
    }

    // MARK: - Cabeçalho

    private var cabecalho: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                Text("GROOVE").foregroundStyle(Tema.texto)
                Text("GARY").foregroundStyle(Tema.lime)
            }
            .font(.system(size: 15, weight: .heavy, design: .rounded))

            Text("MOBILE")
                .font(.system(size: 8, weight: .bold, design: .rounded))
                .tracking(1.5)
                .foregroundStyle(Tema.textoApagado)
                .padding(.top, 3)

            Spacer(minLength: 0)
            MedidorDeNivel(nivel: modelo.nivel)
            menuDePresets
        }
    }

    private var menuDePresets: some View {
        Menu {
            ForEach(PadraoPreset.todos, id: \.nome) { preset in
                Button(preset.nome) { modelo.aplicar(preset: preset) }
            }
            Divider()
            Button("Limpar grade", role: .destructive) { modelo.limparTudo() }
        } label: {
            HStack(spacing: 4) {
                Text(modelo.nomeDoPreset)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(Tema.mint)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Tema.painelAlto)
            )
        }
        .accessibilityLabel("Padrão \(modelo.nomeDoPreset)")
    }

    // MARK: - Transporte

    private var botaoTocar: some View {
        Button {
            modelo.tocando.toggle()
            vibracaoLeve(.medium)
        } label: {
            Image(systemName: modelo.tocando ? "stop.fill" : "play.fill")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Tema.fundo)
                .frame(width: 58, height: 58)
                .background(
                    Circle().fill(modelo.tocando ? Tema.perigo : Tema.lime)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(modelo.tocando ? "Parar" : "Tocar")
    }

    private var blocoDeAndamento: some View {
        VStack(alignment: .leading, spacing: 0) {
            RotuloDeSecao(texto: "BPM")
            HStack(spacing: 8) {
                NumeroArrastavel(valor: $modelo.bpm, limites: 40...240, casas: 0)
                VStack(spacing: 3) {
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
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Tema.textoFraco)
                .frame(width: 24, height: 17)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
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
                if media > 0.05 {
                    modelo.bpm = min(max(60.0 / media, 40), 240)
                }
            }
            vibracaoLeve(.light)
        } label: {
            Text("TAP")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(Tema.mint)
                .frame(width: 52, height: 44)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Tema.painelAlto)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Bater andamento")
    }
}
