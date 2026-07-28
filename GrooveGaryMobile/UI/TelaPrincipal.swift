//  TelaPrincipal.swift
//  GrooveGary Mobile

import SwiftUI

struct TelaPrincipal: View {
    @StateObject private var modelo = ModeloDoApp()
    @Environment(\.scenePhase) private var faseDaCena
    @State private var mostrandoKit = false

    var body: some View {
        ZStack {
            Tema.fundo.ignoresSafeArea()

            VStack(spacing: 10) {
                BarraDeTransporte(modelo: modelo)

                // A grade ocupa o que sobrar: é ela que se adapta à altura do
                // aparelho, enquanto transporte e painel mantêm tamanho fixo.
                GradeDePassos(modelo: modelo)
                    .frame(maxHeight: .infinity)

                PainelDaFaixa(modelo: modelo, mostrandoKit: $mostrandoKit)

                if !modelo.avisos.isEmpty {
                    avisos
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 6)
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(false)
        .sheet(isPresented: $mostrandoKit) {
            SeletorDeKit(modelo: modelo)
        }
        .onAppear { modelo.aoAparecer() }
        .onChange(of: faseDaCena) { _, nova in
            if nova != .active { modelo.aoIrParaSegundoPlano() }
        }
    }

    /// Falhas de carregamento ou de sessão de áudio aparecem na tela em vez de
    /// virarem uma faixa misteriosamente muda.
    private var avisos: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(modelo.avisos, id: \.self) { aviso in
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                    Text(aviso)
                        .font(.system(size: 10, design: .rounded))
                        .lineLimit(2)
                }
                .foregroundStyle(Tema.perigo)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Tema.perigo.opacity(0.12))
        )
    }
}

#Preview {
    TelaPrincipal()
}
