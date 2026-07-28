//  PainelAleatorio.swift
//  Batutelli Mobile
//
//  Os três botões de sorteio do Batutelli, com a mesma semântica do VST — que
//  é o que distingue um do outro e vale ter escrito:
//
//    ALEATORIO  caracter novo   sorteia os parâmetros, o kit e as quatro
//                               variações. Tudo muda.
//    GERAR      mesmo caracter  outro padrão com os mesmos parâmetros. Muda a
//                               frase, mantém o clima.
//    EVOLUIR    o groove anda   mexe nos detalhes e preserva o esqueleto. É o
//                               botão de ficar apertando enquanto toca.
//
//  Abaixo, as variações A/B/C/D e o ENCADEAR, que faz o motor passar de uma
//  para a seguinte a cada compasso.

import SwiftUI

struct PainelAleatorio: View {
    @ObservedObject var modelo: ModeloDoApp

    var body: some View {
        Painel(preenchimento: 8) {
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    BotaoDeComando(titulo: "ALEATORIO", fundo: Tema.rosa,
                                   corDoTexto: Tema.fundo, altura: 34) {
                        modelo.aleatorio()
                        vibracaoLeve(.heavy)
                    }
                    BotaoDeComando(titulo: "GERAR", fundo: Tema.amarelo,
                                   corDoTexto: Tema.fundo, altura: 34) {
                        modelo.gerar()
                        vibracaoLeve(.medium)
                    }
                    BotaoDeComando(titulo: "EVOLUIR", fundo: Tema.verde,
                                   corDoTexto: Tema.fundo, altura: 34) {
                        modelo.evoluir()
                        vibracaoLeve(.medium)
                    }
                }

                HStack(spacing: 6) {
                    ForEach(0..<ModeloDoApp.numeroDeVariacoes, id: \.self) { variacao in
                        botaoDeVariacao(variacao)
                    }

                    BotaoDeComando(titulo: "ENCADEAR",
                                   fundo: modelo.encadear ? Tema.ciano : Tema.painelAlto,
                                   corDoTexto: modelo.encadear ? Tema.fundo : Tema.textoFraco,
                                   altura: 28, tamanhoDaFonte: 10) {
                        modelo.encadear.toggle()
                        vibracaoLeve()
                    }
                    .accessibilityHint("Passa para a variação seguinte a cada compasso")

                    BotaoDeComando(titulo: "LIMPAR", altura: 28, tamanhoDaFonte: 10) {
                        modelo.limparVariacao()
                        vibracaoLeve()
                    }
                }
            }
        }
    }

    private func botaoDeVariacao(_ variacao: Int) -> some View {
        let ativa = modelo.variacaoAtiva == variacao
        let vazia = modelo.padroes[variacao].totalDeBatidas == 0
        return Button {
            modelo.escolherVariacao(variacao)
            vibracaoLeve()
        } label: {
            Text(ModeloDoApp.nomesDasVariacoes[variacao])
                .font(Tema.mono(13, .bold))
                .foregroundStyle(ativa ? Tema.fundo : (vazia ? Tema.textoApagado : Tema.texto))
                .frame(width: 30, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: Tema.raio, style: .continuous)
                        .fill(ativa ? Tema.rosa : Tema.painelAlto)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Variação \(ModeloDoApp.nomesDasVariacoes[variacao])")
        .accessibilityAddTraits(ativa ? [.isSelected] : [])
        .accessibilityHint(vazia ? "vazia" : "")
    }
}
