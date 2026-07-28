//  BancoDeSamples.swift
//  Batutelli Mobile
//
//  Carrega as 50 amostras do bundle para a memória na abertura do app.
//
//  Esta é a diferença central em relação ao Batutelli de desktop: lá o usuário
//  arrasta um arquivo para cada linha; aqui o kit inteiro já vem embutido e a
//  escolha é só selecionar um dos 5 sons da track. Isso muda o requisito de
//  áudio: como nenhum carregamento acontece durante a execução, tudo pode ser
//  lido de uma vez e a thread de áudio nunca toca em disco nem aloca memória.

import AVFoundation
import Foundation

final class BancoDeSamples {

    /// Uma amostra já decodificada e residente em memória.
    struct Amostra {
        /// Áudio mono em ponto flutuante. Vive enquanto o banco viver.
        let dados: UnsafeMutablePointer<Float>
        let comprimento: Int
        /// Taxa do arquivo. O motor compensa a diferença para a taxa da placa.
        let taxa: Double
    }

    private(set) var amostras: [Amostra] = []

    /// Arquivos que não puderam ser lidos. A tela principal mostra um aviso se
    /// esta lista não estiver vazia — silenciar a falha esconderia um bug de
    /// empacotamento (`.wav` fora do target) até o usuário achar a faixa muda.
    private(set) var falhas: [String] = []

    init() {
        amostras.reserveCapacity(CatalogoDeSamples.arquivosEmOrdem.count)
        for nome in CatalogoDeSamples.arquivosEmOrdem {
            amostras.append(carregar(nome: nome))
        }
    }

    deinit {
        for a in amostras {
            a.dados.deinitialize(count: max(a.comprimento, 1))
            a.dados.deallocate()
        }
    }

    subscript(indice: Int) -> Amostra? {
        guard indice >= 0 && indice < amostras.count else { return nil }
        let a = amostras[indice]
        return a.comprimento > 0 ? a : nil
    }

    // MARK: - Carregamento

    private func carregar(nome: String) -> Amostra {
        guard let url = Bundle.main.url(forResource: nome, withExtension: "wav") else {
            falhas.append("\(nome).wav não está no bundle")
            return vazia()
        }
        do {
            let arquivo = try AVAudioFile(forReading: url)
            let formato = arquivo.processingFormat          // Float32, não-intercalado
            let quadros = AVAudioFrameCount(arquivo.length)
            guard quadros > 0,
                  let buffer = AVAudioPCMBuffer(pcmFormat: formato, frameCapacity: quadros) else {
                falhas.append("\(nome).wav está vazio")
                return vazia()
            }
            try arquivo.read(into: buffer)

            let n = Int(buffer.frameLength)
            guard n > 0, let canais = buffer.floatChannelData else {
                falhas.append("\(nome).wav não decodificou")
                return vazia()
            }

            let destino = UnsafeMutablePointer<Float>.allocate(capacity: n)
            destino.initialize(repeating: 0, count: n)

            // As amostras do kit são mono, mas somamos os canais se um dia
            // alguém trocar um arquivo por uma versão estéreo.
            let numCanais = Int(formato.channelCount)
            if numCanais == 1 {
                destino.update(from: canais[0], count: n)
            } else {
                let escala = 1.0 / Float(numCanais)
                for c in 0..<numCanais {
                    let origem = canais[c]
                    for i in 0..<n { destino[i] += origem[i] * escala }
                }
            }
            return Amostra(dados: destino, comprimento: n, taxa: formato.sampleRate)
        } catch {
            falhas.append("\(nome).wav: \(error.localizedDescription)")
            return vazia()
        }
    }

    /// Amostra de comprimento zero. O motor a ignora, então uma falha de
    /// carregamento deixa a faixa muda em vez de derrubar o app.
    private func vazia() -> Amostra {
        let p = UnsafeMutablePointer<Float>.allocate(capacity: 1)
        p.initialize(repeating: 0, count: 1)
        return Amostra(dados: p, comprimento: 0, taxa: 44100)
    }
}
