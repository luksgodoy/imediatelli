//  GradeDePassos.swift
//  GrooveGary Mobile
//
//  As 8 faixas x 16 passos.
//
//  Três decisões que valem explicação:
//
//  1. Um toque simples percorre desligado → ligado → acentuado → desligado.
//     Colocar o acento no mesmo alvo evita um gesto escondido (toque longo,
//     por exemplo) que ninguém descobre sozinho.
//
//  2. Arrastar pinta. Numa tela de celular a célula tem ~17 pt de largura, e
//     acertar dezesseis delas uma a uma é ruim. Arrastando, o primeiro passo
//     define se a passada vai ligar ou desligar e o resto acompanha — é o
//     mesmo comportamento de pintar células numa planilha.
//
//  3. A grade se ajusta à altura que sobrar na tela em vez de rolar. Uma
//     ScrollView aqui disputaria o toque com o gesto de pintar: todo arrasto
//     horizontal viraria uma tentativa de rolagem.
//
//  A coluna de nomes fica FORA da área do gesto, numa pilha própria — dentro
//  dela, o DragGesture de distância mínima zero engoliria os toques nos
//  botões de seleção de faixa.

import SwiftUI
import UIKit

private struct Celula: Equatable {
    let faixa: Int
    let passo: Int
}

struct GradeDePassos: View {
    @ObservedObject var modelo: ModeloDoApp

    @State private var celulaInicial: Celula?
    @State private var celulaAtual: Celula?
    @State private var valorDePintura: Bool?

    private static let alturaDaRegua: CGFloat = 12

    var body: some View {
        GeometryReader { geo in
            let altura = alturaDaLinha(paraAltura: geo.size.height)
            let largura = larguraDaCelula(paraLargura: geo.size.width)

            VStack(spacing: Tema.espacoDaCelula) {
                HStack(spacing: Tema.espacoDaCelula) {
                    Color.clear
                        .frame(width: Tema.larguraDoRotulo, height: Self.alturaDaRegua)
                    reguaDeCompasso
                }

                HStack(alignment: .top, spacing: Tema.espacoDaCelula) {
                    VStack(spacing: Tema.espacoDaCelula) {
                        ForEach(modelo.faixas) { faixa in
                            rotulo(faixa, altura: altura)
                        }
                    }
                    .frame(width: Tema.larguraDoRotulo)

                    gradeDeCelulas(largura: largura, altura: altura)
                        .contentShape(Rectangle())
                        .gesture(gestoDePintura(largura: largura, altura: altura))
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Medidas

    private func alturaDaLinha(paraAltura disponivel: CGFloat) -> CGFloat {
        let n = CGFloat(ModeloDoApp.numeroDeFaixas)
        let vaos = n * Tema.espacoDaCelula      // entre linhas + o vão da régua
        let util = disponivel - Self.alturaDaRegua - vaos
        return min(max(util / n, Tema.alturaMinimaDaLinha), Tema.alturaMaximaDaLinha)
    }

    private func larguraDaCelula(paraLargura disponivel: CGFloat) -> CGFloat {
        let n = CGFloat(ModeloDoApp.numeroDePassos)
        let util = disponivel - Tema.larguraDoRotulo - Tema.espacoDaCelula
        return max((util - (n - 1) * Tema.espacoDaCelula) / n, 1)
    }

    // MARK: - Régua de compasso

    private var reguaDeCompasso: some View {
        HStack(spacing: Tema.espacoDaCelula) {
            ForEach(0..<ModeloDoApp.numeroDePassos, id: \.self) { passo in
                Text(passo % 4 == 0 ? "\(passo / 4 + 1)" : "")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(modelo.passoVisivel == passo
                                     ? Tema.mint : Tema.textoApagado)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: Self.alturaDaRegua)
    }

    // MARK: - Coluna de nomes

    private func rotulo(_ faixa: FaixaCatalogo, altura: CGFloat) -> some View {
        let selecionada = modelo.faixaSelecionada == faixa.indice
        let soando = modelo.faixaEstaSoando(faixa.indice)
        return Button {
            modelo.faixaSelecionada = faixa.indice
            modelo.tocarPad(faixa: faixa.indice)
            vibracaoLeve()
        } label: {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(selecionada ? Tema.cor(faixa.cor) : Tema.borda)
                    .frame(width: 3)
                VStack(alignment: .leading, spacing: 1) {
                    Text(faixa.nome)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(soando ? Tema.texto : Tema.textoApagado)
                    Text(modelo.somAtual(daFaixa: faixa.indice).rotulo)
                        .font(.system(size: 9, design: .rounded))
                        .foregroundStyle(selecionada ? Tema.cor(faixa.cor) : Tema.textoFraco)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .padding(.trailing, 4)
            .frame(width: Tema.larguraDoRotulo, height: altura, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Tema.raio, style: .continuous)
                    .fill(selecionada ? Tema.painelAlto : Tema.painel)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(faixa.nome), som \(modelo.somAtual(daFaixa: faixa.indice).rotulo)")
        .accessibilityHint("Toque para selecionar a faixa e ouvir o som")
    }

    // MARK: - Células

    private func gradeDeCelulas(largura: CGFloat, altura: CGFloat) -> some View {
        VStack(spacing: Tema.espacoDaCelula) {
            ForEach(modelo.faixas) { faixa in
                HStack(spacing: Tema.espacoDaCelula) {
                    ForEach(0..<ModeloDoApp.numeroDePassos, id: \.self) { passo in
                        celula(faixa: faixa.indice, passo: passo, altura: altura)
                            .frame(width: largura, height: altura)
                    }
                }
            }
        }
    }

    private func celula(faixa: Int, passo: Int, altura: CGFloat) -> some View {
        let ligado = modelo.passoLigado(faixa: faixa, passo: passo)
        let acentuado = modelo.passoAcentuado(faixa: faixa, passo: passo)
        let cor = Tema.cor(modelo.faixas[faixa].cor)
        let noCursor = modelo.passoVisivel == passo
        let inicioDeTempo = passo % 4 == 0

        return RoundedRectangle(cornerRadius: Tema.raio - 2, style: .continuous)
            .fill(preenchimento(ligado: ligado, acentuado: acentuado,
                                cor: cor, inicioDeTempo: inicioDeTempo))
            .overlay(
                RoundedRectangle(cornerRadius: Tema.raio - 2, style: .continuous)
                    .stroke(noCursor ? Tema.mint.opacity(0.9) : Color.clear, lineWidth: 1.5)
            )
            // O acento leva um risco interno: fica distinguível de "ligado"
            // mesmo para quem não separa bem os dois tons.
            .overlay {
                if acentuado {
                    Capsule()
                        .fill(Tema.fundo.opacity(0.55))
                        .frame(width: 3, height: altura * 0.4)
                }
            }
            .opacity(modelo.faixaEstaSoando(faixa) ? 1 : 0.35)
            .accessibilityLabel("\(modelo.faixas[faixa].nome), passo \(passo + 1)")
            .accessibilityValue(acentuado ? "acentuado" : (ligado ? "ligado" : "desligado"))
    }

    private func preenchimento(ligado: Bool, acentuado: Bool,
                               cor: Color, inicioDeTempo: Bool) -> Color {
        if acentuado { return cor }
        if ligado { return cor.opacity(0.45) }
        return inicioDeTempo ? Tema.painelAlto : Tema.painel
    }

    // MARK: - Gesto

    private func gestoDePintura(largura: CGFloat, altura: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { valor in
                guard let alvo = celulaEm(ponto: valor.location,
                                          largura: largura, altura: altura) else { return }

                if celulaInicial == nil {
                    // Ainda pode ser um toque simples: só decide ao sair da célula.
                    celulaInicial = alvo
                    celulaAtual = alvo
                    return
                }
                guard alvo != celulaAtual else { return }

                if valorDePintura == nil, let inicio = celulaInicial {
                    // O primeiro deslocamento define o sentido da passada.
                    valorDePintura = !modelo.passoLigado(faixa: inicio.faixa,
                                                         passo: inicio.passo)
                    aplicarPintura(em: inicio)
                }
                celulaAtual = alvo
                aplicarPintura(em: alvo)
            }
            .onEnded { _ in
                if valorDePintura == nil, let toque = celulaInicial {
                    modelo.avancarPasso(faixa: toque.faixa, passo: toque.passo)
                    vibracaoLeve()
                }
                celulaInicial = nil
                celulaAtual = nil
                valorDePintura = nil
            }
    }

    private func aplicarPintura(em celula: Celula) {
        guard let valor = valorDePintura,
              modelo.passoLigado(faixa: celula.faixa, passo: celula.passo) != valor else { return }
        modelo.definirPasso(faixa: celula.faixa, passo: celula.passo, ligado: valor)
        vibracaoLeve()
    }

    private func celulaEm(ponto: CGPoint, largura: CGFloat, altura: CGFloat) -> Celula? {
        guard ponto.x >= 0, ponto.y >= 0 else { return nil }
        let passo = Int(ponto.x / (largura + Tema.espacoDaCelula))
        let faixa = Int(ponto.y / (altura + Tema.espacoDaCelula))
        guard passo >= 0, passo < ModeloDoApp.numeroDePassos,
              faixa >= 0, faixa < ModeloDoApp.numeroDeFaixas else { return nil }
        return Celula(faixa: faixa, passo: passo)
    }
}
