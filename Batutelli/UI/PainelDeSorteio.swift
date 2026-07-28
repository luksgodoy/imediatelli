//  PainelDeSorteio.swift
//  Batutelli Mobile
//
//  O painel GROOVE E SORTEIO do VST: os parâmetros que descrevem o "caracter"
//  do groove e que os botões ALEATORIO / GERAR / EVOLUIR usam.
//
//  Uma coisa importante e que a interface precisa deixar clara: quase todos
//  estes controles NÃO mexem no que já está tocando. Densidade, caos, acento e
//  companhia entram no próximo sorteio, porque o resultado deles fica gravado
//  no padrão. A exceção é o SWING, que o motor lê a cada passo e por isso
//  responde na hora. O aviso no rodapé existe para isso.

import SwiftUI

struct PainelDeSorteio: View {
    @ObservedObject var modelo: ModeloDoApp

    var body: some View {
        // Com indicador: o painel é mais alto que a área, e sem a barra
        // ninguém descobre que há mais controle abaixo.
        ScrollView(.vertical, showsIndicators: true) {
            VStack(spacing: 10) {
                modeloDeGroove

                dupla(Item(titulo: "Densidade", caminho: \.densidade, cor: Tema.amarelo),
                      Item(titulo: "Caos", caminho: \.caos, cor: Tema.rosa))
                dupla(Item(titulo: "Rnd Vel", caminho: \.randVel, cor: Tema.verde),
                      Item(titulo: "Sub-batida", caminho: \.subBatidas, cor: Tema.verde))
                dupla(Item(titulo: "Acento", caminho: \.acento, cor: Tema.amarelo),
                      Item(titulo: "Evolução", caminho: \.evolucao, cor: Tema.rosa))
                dupla(Item(titulo: "Swing", caminho: \.swing, cor: Tema.ciano, maximo: 0.6),
                      Item(titulo: "Drift", caminho: \.drift, cor: Tema.ciano))

                DeslizanteCompacto(titulo: "Master", valor: Binding(
                    get: { modelo.volumeGeral }, set: { modelo.volumeGeral = $0 }),
                    limites: 0...1, cor: Tema.amarelo, formatar: porcento)

                Text("SÓ O SWING MUDA O QUE JÁ ESTÁ TOCANDO. OS OUTROS VALEM "
                     + "NO PRÓXIMO GERAR OU EVOLUIR.")
                    .font(Tema.mono(7.5, .regular))
                    .foregroundStyle(Tema.textoApagado)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text("MODELOS DE MICRO-TIMING SÃO INTERPRETAÇÃO, NÃO MEDIÇÃO DE HARDWARE.")
                    .font(Tema.mono(7.5, .regular))
                    .foregroundStyle(Tema.textoApagado)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.bottom, 4)
        }
    }

    private func porcento(_ v: Double) -> String { String(format: "%.0f%%", v * 100) }

    /// Um parâmetro do caracter. Uma struct em vez de uma tupla de cinco
    /// campos: tupla grande dentro de ViewBuilder deixa a inferência de tipo
    /// lenta e as mensagens de erro ilegíveis.
    private struct Item {
        let titulo: String
        let caminho: ReferenceWritableKeyPath<ModeloDoApp, Double>
        let cor: Color
        var maximo: Double = 1.0
    }

    private func dupla(_ esquerda: Item, _ direita: Item) -> some View {
        HStack(spacing: 10) {
            deslizante(esquerda)
            deslizante(direita)
        }
    }

    private func deslizante(_ item: Item) -> some View {
        let maximo = item.maximo
        return DeslizanteCompacto(
            titulo: item.titulo,
            valor: Binding(get: { modelo[keyPath: item.caminho] },
                           set: { modelo[keyPath: item.caminho] = $0 }),
            limites: 0...maximo,
            cor: item.cor
        ) { valor in
            String(format: "%.0f%%", maximo > 0 ? valor / maximo * 100 : 0)
        }
    }

    private var modeloDeGroove: some View {
        VStack(alignment: .leading, spacing: 4) {
            RotuloDeSecao(texto: "Groove")
            HStack(spacing: 5) {
                ForEach(ModeloDeGroove.allCases, id: \.self) { opcao in
                    let escolhido = modelo.modeloDeGroove == opcao
                    Button {
                        modelo.modeloDeGroove = opcao
                        vibracaoLeve()
                    } label: {
                        Text(opcao.rawValue)
                            .font(Tema.mono(10, escolhido ? .bold : .regular))
                            .foregroundStyle(escolhido ? Tema.fundo : Tema.textoFraco)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: Tema.raio, style: .continuous)
                                    .fill(escolhido ? Tema.ciano : Tema.painelAlto)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(escolhido ? [.isSelected] : [])
                }
            }
        }
    }
}
