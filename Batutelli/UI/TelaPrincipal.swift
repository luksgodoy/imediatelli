//  TelaPrincipal.swift
//  Batutelli Mobile
//
//  Disposição fixa, sem rolagem na tela principal: a grade fica sempre à
//  vista, e é ela que se ajusta à altura do aparelho. Os dois painéis de baixo
//  dividem o mesmo espaço por abas — com 10 tracks, mostrar os controles da
//  track E os do sorteio ao mesmo tempo não caberia num celular.

import SwiftUI

struct TelaPrincipal: View {
    @StateObject private var modelo = ModeloDoApp()
    @Environment(\.scenePhase) private var faseDaCena
    @State private var aba: Aba = .track
    @State private var mostrandoKit = false

    private enum Aba: String, CaseIterable {
        case track = "TRACK"
        case sorteio = "SORTEIO"
    }

    var body: some View {
        ZStack {
            Tema.fundo.ignoresSafeArea()

            VStack(spacing: 8) {
                BarraDeTransporte(modelo: modelo)

                GradeDePassos(modelo: modelo)
                    .frame(maxHeight: .infinity)

                PainelAleatorio(modelo: modelo)

                Painel(preenchimento: 8) {
                    VStack(spacing: 8) {
                        seletorDeAba
                        Group {
                            switch aba {
                            case .track:   PainelDaFaixa(modelo: modelo)
                            case .sorteio: PainelDeSorteio(modelo: modelo)
                            }
                        }
                        // Altura por aba, não uma só para as duas. TRACK ocupa
                        // exatamente 124 (cabeçalho, pílulas e três
                        // deslizantes); reservar mais tirava altura da grade
                        // sem dar nada em troca. SORTEIO tem nove controles e
                        // rola de qualquer jeito, mas com 124 apareciam só dois
                        // — 168 mostra o suficiente para o painel se explicar.
                        // As duas coisas só ficaram visíveis na prévia.
                        .frame(height: aba == .track ? 124 : 168)
                    }
                }

                if !modelo.avisos.isEmpty { avisos }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 4)
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $mostrandoKit) { SeletorDeKit(modelo: modelo) }
        .onAppear { modelo.aoAparecer() }
        .onChange(of: faseDaCena) { _, nova in
            if nova != .active { modelo.aoIrParaSegundoPlano() }
        }
    }

    private var seletorDeAba: some View {
        HStack(spacing: 6) {
            ForEach(Aba.allCases, id: \.self) { opcao in
                let ativa = aba == opcao
                Button {
                    aba = opcao
                    vibracaoLeve()
                } label: {
                    Text(opcao.rawValue)
                        .font(Tema.mono(10, .bold))
                        .tracking(0.8)
                        .foregroundStyle(ativa ? Tema.fundo : Tema.textoFraco)
                        .frame(maxWidth: .infinity)
                        .frame(height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: Tema.raio, style: .continuous)
                                .fill(ativa ? Tema.texto : Tema.painelAlto)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(ativa ? [.isSelected] : [])
            }

            Button {
                mostrandoKit = true
            } label: {
                Text("KIT")
                    .font(Tema.mono(10, .bold))
                    .foregroundStyle(Tema.fundo)
                    .frame(width: 52, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: Tema.raio, style: .continuous)
                            .fill(Tema.ciano)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Abrir o kit completo")
        }
    }

    /// Falhas de carregamento ou de sessão de áudio aparecem na tela em vez de
    /// virarem uma track misteriosamente muda.
    private var avisos: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(modelo.avisos, id: \.self) { aviso in
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 9))
                    Text(aviso)
                        .font(Tema.mono(9))
                        .lineLimit(2)
                }
                .foregroundStyle(Tema.rosa)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: Tema.raio, style: .continuous)
                .fill(Tema.rosa.opacity(0.12))
        )
    }
}

#Preview {
    TelaPrincipal()
}
