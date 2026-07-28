//  SeletorDeKit.swift
//  GrooveGary Mobile
//
//  As 40 amostras numa tela só: 8 faixas, 5 sons cada.
//
//  O painel da faixa já deixa trocar o som da faixa selecionada, mas montar um
//  kit inteiro assim exige alternar de faixa oito vezes. Aqui a lista completa
//  fica visível de uma vez, que é o modo natural de comparar e escolher.

import SwiftUI

struct SeletorDeKit: View {
    @ObservedObject var modelo: ModeloDoApp
    @Environment(\.dismiss) private var fechar

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Text("Toque num som para escolhê-lo e ouvi-lo. Os 40 sons já "
                         + "estão carregados na memória — não há arquivo para abrir.")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Tema.textoFraco)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    ForEach(modelo.faixas) { faixa in
                        linhaDaFaixa(faixa)
                    }
                }
                .padding(16)
            }
            .background(Tema.fundo)
            .navigationTitle("Kit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Pronto") { fechar() }
                        .foregroundStyle(Tema.mint)
                }
            }
            .toolbarBackground(Tema.painel, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
    }

    private func linhaDaFaixa(_ faixa: FaixaCatalogo) -> some View {
        let cor = Tema.cor(faixa.cor)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle().fill(cor).frame(width: 7, height: 7)
                Text(faixa.nome)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Tema.texto)
                Spacer(minLength: 0)
                Button {
                    modelo.tocarPad(faixa: faixa.indice)
                    vibracaoLeve()
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Tema.textoFraco)
                        .frame(width: 30, height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Tema.painelAlto)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ouvir \(faixa.nome)")
            }

            HStack(spacing: 5) {
                ForEach(Array(faixa.sons.enumerated()), id: \.element.id) { posicao, som in
                    let escolhido = modelo.somSelecionado[faixa.indice] == posicao
                    Button {
                        modelo.faixaSelecionada = faixa.indice
                        modelo.escolherSom(faixa: faixa.indice, som: posicao)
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
                            .frame(height: 40)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(escolhido ? cor : Tema.painelAlto)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(faixa.nome), \(som.rotulo)")
                    .accessibilityAddTraits(escolhido ? [.isSelected] : [])
                }
            }
        }
        .padding(10)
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
