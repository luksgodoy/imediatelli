//  GradeDePassos.swift
//  Batutelli Mobile
//
//  As 10 tracks x 16 passos, na variação em execução.
//
//  A célula mostra três informações ao mesmo tempo, e por caminhos diferentes
//  para não virar sopa:
//
//    velocidade    altura do bloco dentro da linha — forte enche, fraco é uma
//                  tira baixa. É o mesmo código visual do VST.
//    sub-batidas   o bloco vira listras verticais, uma por batida
//    passo tocando a coluna inteira ganha um realce ciano por cima
//
//  Interação:
//    toque         percorre calado → forte → médio → fraco → calado
//    toque longo   percorre as sub-batidas (1, 2, 3, 4)
//    arrastar      pinta vários passos de uma vez
//
//  A coluna de nomes fica FORA da área do gesto, numa pilha própria — dentro
//  dela, o DragGesture de distância mínima zero engoliria os toques nos botões
//  de seleção de track.
//
//  A grade se ajusta à altura que sobrar em vez de rolar: uma ScrollView aqui
//  disputaria o toque com o gesto de pintar, e todo arrasto horizontal viraria
//  tentativa de rolagem.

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
    @State private var inicioDoToque: Date?

    private static let alturaDaRegua: CGFloat = 11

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
        let vaos = n * Tema.espacoDaCelula
        let util = disponivel - Self.alturaDaRegua - vaos
        return min(max(util / n, Tema.alturaMinimaDaLinha), Tema.alturaMaximaDaLinha)
    }

    private func larguraDaCelula(paraLargura disponivel: CGFloat) -> CGFloat {
        let n = CGFloat(ModeloDoApp.numeroDePassos)
        let util = disponivel - Tema.larguraDoRotulo - Tema.espacoDaCelula
        return max((util - (n - 1) * Tema.espacoDaCelula) / n, 1)
    }

    // MARK: - Régua

    private var reguaDeCompasso: some View {
        HStack(spacing: Tema.espacoDaCelula) {
            ForEach(0..<ModeloDoApp.numeroDePassos, id: \.self) { passo in
                Text(passo % 4 == 0 ? "\(passo + 1)" : "")
                    .font(Tema.mono(8, .semibold))
                    .foregroundStyle(modelo.passoVisivel == passo ? Tema.ciano : Tema.textoApagado)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: Self.alturaDaRegua)
    }

    // MARK: - Coluna de nomes

    private func rotulo(_ faixa: FaixaCatalogo, altura: CGFloat) -> some View {
        let selecionada = modelo.faixaSelecionada == faixa.indice
        let soando = modelo.faixaEstaSoando(faixa.indice)
        let cor = Tema.cor(faixa)
        return Button {
            modelo.faixaSelecionada = faixa.indice
            modelo.tocarPad(faixa: faixa.indice)
            vibracaoLeve()
        } label: {
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(soando ? cor : cor.opacity(0.25))
                    .frame(width: 8, height: 8)
                Text(faixa.codigo)
                    .font(Tema.mono(11, selecionada ? .bold : .regular))
                    .foregroundStyle(soando ? (selecionada ? cor : Tema.texto) : Tema.textoApagado)
                Spacer(minLength: 0)
                if modelo.mudo[faixa.indice] {
                    Text("M")
                        .font(Tema.mono(8, .bold))
                        .foregroundStyle(Tema.rosa)
                }
            }
            .padding(.horizontal, 5)
            .frame(width: Tema.larguraDoRotulo, height: altura, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Tema.raio, style: .continuous)
                    .fill(selecionada ? Tema.painelAlto : Tema.painel)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(faixa.nome), som \(modelo.somAtual(daFaixa: faixa.indice).rotulo)")
        .accessibilityHint("Toque para selecionar a track e ouvir o som")
    }

    // MARK: - Células

    private func gradeDeCelulas(largura: CGFloat, altura: CGFloat) -> some View {
        VStack(spacing: Tema.espacoDaCelula) {
            ForEach(modelo.faixas) { faixa in
                HStack(spacing: Tema.espacoDaCelula) {
                    ForEach(0..<ModeloDoApp.numeroDePassos, id: \.self) { passo in
                        celula(faixa: faixa, passo: passo, altura: altura)
                            .frame(width: largura, height: altura)
                    }
                }
            }
        }
    }

    private func celula(faixa: FaixaCatalogo, passo: Int, altura: CGFloat) -> some View {
        let indice = faixa.indice
        let velocidade = modelo.velocidade(faixa: indice, passo: passo)
        let divisoes = modelo.subBatidas(faixa: indice, passo: passo)
        let cor = Tema.cor(faixa)
        let noCursor = modelo.passoVisivel == passo
        let inicioDeTempo = passo % 4 == 0

        return ZStack {
            RoundedRectangle(cornerRadius: Tema.raio - 2, style: .continuous)
                .fill(inicioDeTempo ? Tema.painel : Tema.celulaApagada)

            if velocidade > 0 {
                // Bloco de altura proporcional à velocidade, encostado embaixo:
                // é o mesmo código visual do plugin, e dá para ler a dinâmica
                // do padrão sem tocar em nada.
                //
                // A altura vem por parâmetro, e não de um GeometryReader: são
                // 160 células na tela, e um GeometryReader em cada uma custa
                // caro à toa quando o valor já é conhecido pela grade.
                HStack(spacing: 1) {
                    ForEach(0..<max(divisoes, 1), id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 1, style: .continuous)
                            .fill(cor.opacity(0.55 + 0.45 * Double(velocidade)))
                    }
                }
                .frame(height: max((altura - 2) * CGFloat(velocidade), 3))
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(1)
            }
        }
        // O cursor é um realce da coluna, não um contorno por célula. Com 10
        // tracks, contornar cada uma virava uma escada de caixas vazias que
        // competia com o próprio padrão — só deu para ver isso na prévia.
        .overlay(
            RoundedRectangle(cornerRadius: Tema.raio - 2, style: .continuous)
                .fill(noCursor ? Tema.ciano.opacity(0.15) : Color.clear)
        )
        .opacity(modelo.faixaEstaSoando(indice) ? 1 : 0.3)
        .accessibilityLabel("\(faixa.codigo), passo \(passo + 1)")
        .accessibilityValue(descricao(velocidade: velocidade, divisoes: divisoes))
    }

    private func descricao(velocidade: Float, divisoes: Int) -> String {
        guard velocidade > 0 else { return "calado" }
        let forca = velocidade > 0.75 ? "forte" : (velocidade > 0.45 ? "médio" : "fraco")
        return divisoes > 1 ? "\(forca), \(divisoes) sub-batidas" : forca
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
                    inicioDoToque = Date()
                    return
                }
                guard alvo != celulaAtual else { return }

                if valorDePintura == nil, let inicio = celulaInicial {
                    // O primeiro deslocamento define o sentido da passada.
                    valorDePintura = !modelo.ligado(faixa: inicio.faixa, passo: inicio.passo)
                    aplicarPintura(em: inicio)
                }
                celulaAtual = alvo
                aplicarPintura(em: alvo)
            }
            .onEnded { _ in
                if valorDePintura == nil, let toque = celulaInicial {
                    // Um DragGesture não convive bem com um LongPressGesture no
                    // mesmo alvo, então o toque longo é medido aqui pelo tempo
                    // que o dedo ficou parado na mesma célula.
                    let demorou = (inicioDoToque.map { Date().timeIntervalSince($0) } ?? 0) > 0.45
                    if demorou {
                        modelo.avancarSubBatidas(faixa: toque.faixa, passo: toque.passo)
                        vibracaoLeve(.medium)
                    } else {
                        modelo.avancarPasso(faixa: toque.faixa, passo: toque.passo)
                        vibracaoLeve()
                    }
                }
                celulaInicial = nil
                celulaAtual = nil
                valorDePintura = nil
                inicioDoToque = nil
            }
    }

    private func aplicarPintura(em celula: Celula) {
        guard let valor = valorDePintura,
              modelo.ligado(faixa: celula.faixa, passo: celula.passo) != valor else { return }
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
