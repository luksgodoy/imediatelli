//  ModeloDoApp.swift
//  Batutelli Mobile
//
//  Estado que a interface observa. A fonte da verdade para o áudio continua
//  sendo o EstadoCompartilhado (memória crua lida pela thread de tempo real);
//  este objeto é o espelho publicado dela, e toda escrita passa por aqui para
//  que os dois nunca divirjam.

import Combine
import Foundation
import SwiftUI

final class ModeloDoApp: ObservableObject {

    let banco: BancoDeSamples
    let motor: MotorDeAudio

    private var estado: EstadoCompartilhado { motor.estado }

    static let numeroDeFaixas = EstadoCompartilhado.numeroDeFaixas
    static let numeroDePassos = EstadoCompartilhado.numeroDePassos
    static let numeroDeVariacoes = EstadoCompartilhado.numeroDeVariacoes
    static let nomesDasVariacoes = ["A", "B", "C", "D"]

    // MARK: - Grade

    /// As quatro variações. A que está à vista é `padroes[variacaoAtiva]`.
    @Published private(set) var padroes: [Padrao]

    /// Variação em execução e em edição. Com ENCADEAR ligado, quem manda nela
    /// é o motor, e a interface acompanha.
    @Published private(set) var variacaoAtiva: Int = 0

    var padraoAtual: Padrao { padroes[variacaoAtiva] }

    // MARK: - Sorteio

    @Published private(set) var caracter = Caracter()

    // MARK: - Por track

    @Published private(set) var somSelecionado: [Int]
    @Published private(set) var volume: [Float]
    @Published private(set) var panorama: [Float]
    @Published private(set) var afinacao: [Float]
    @Published private(set) var mudo: [Bool]
    @Published private(set) var solo: [Bool]

    // MARK: - Transporte

    @Published var tocando: Bool = false {
        didSet {
            guard tocando != oldValue else { return }
            tocando ? motor.tocar() : motor.parar()
            if !tocando { passoVisivel = -1 }
        }
    }

    @Published var bpm: Double = 100 {
        didSet { estado.bpm = Float(bpm); agendarSalvamento() }
    }

    @Published var volumeGeral: Double = 0.85 {
        didSet { estado.volumeGeral = Float(volumeGeral); agendarSalvamento() }
    }

    @Published var encadear: Bool = false {
        didSet { estado.encadear = encadear ? 1 : 0; agendarSalvamento() }
    }

    /// Passo destacado na grade. -1 quando parado.
    @Published private(set) var passoVisivel: Int = -1
    /// Compassos tocados desde a partida, mostrado como VOLTA.
    @Published private(set) var volta: Int = 0
    /// Nível do medidor, já com queda suave para não piscar.
    @Published private(set) var nivel: Double = 0

    // MARK: - Interface

    @Published var faixaSelecionada: Int = 0

    /// Problemas de carregamento ou de sessão de áudio, mostrados na tela.
    @Published private(set) var avisos: [String] = []

    var faixas: [FaixaCatalogo] { CatalogoDeSamples.faixas }

    private var relogio: AnyCancellable?
    private var salvamentoPendente: DispatchWorkItem?
    private var contadorDeSementes: UInt64 = 0
    private static let chaveDeSessao = "batutelli.sessao.v1"

    /// Falso até o fim de `init`. Restaurar a sessão passa pelos mesmos
    /// `didSet` das propriedades publicadas, que agendariam um salvamento —
    /// e agendar significa capturar `self` fraco num objeto que ainda está
    /// sendo construído.
    private var pronto = false

    // MARK: - Ciclo de vida

    init() {
        let banco = BancoDeSamples()
        self.banco = banco
        self.motor = MotorDeAudio(banco: banco)

        let n = Self.numeroDeFaixas
        padroes = (0..<Self.numeroDeVariacoes).map { _ in Padrao() }
        somSelecionado = Array(repeating: 0, count: n)
        volume = (0..<n).map { faixa in
            faixa < CatalogoDeSamples.volumeInicial.count
                ? CatalogoDeSamples.volumeInicial[faixa] : 0.8
        }
        panorama = Array(repeating: 0, count: n)
        afinacao = Array(repeating: 1, count: n)
        mudo = Array(repeating: false, count: n)
        solo = Array(repeating: false, count: n)

        if !restaurar() {
            // Primeira abertura: já entra com um groove no lugar de uma grade
            // vazia, e com as quatro variações preenchidas para que ENCADEAR
            // funcione de imediato.
            aplicarSorteioCompleto(semente: 0x8AD5_1CE2_4B77_9E01)
        }
        sincronizarTudo()
        pronto = true
    }

    func aoAparecer() {
        motor.iniciar()
        atualizarAvisos()
        iniciarRelogio()
    }

    func aoIrParaSegundoPlano() {
        salvamentoPendente?.cancel()
        salvar()
    }

    // MARK: - Relógio da interface

    private func iniciarRelogio() {
        guard relogio == nil else { return }
        relogio = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.lerEstadoDoAudio() }
    }

    private func lerEstadoDoAudio() {
        let passo = Int(estado.passoAtual)
        if passo != passoVisivel { passoVisivel = passo }

        let voltaAtual = Int(estado.volta)
        if voltaAtual != volta { volta = voltaAtual }

        // Com ENCADEAR ligado, quem troca de variação é o motor, na virada do
        // compasso. A interface só descobre aqui e acompanha.
        let ativa = Int(estado.variacaoAtiva)
        if ativa != variacaoAtiva, ativa >= 0, ativa < Self.numeroDeVariacoes {
            variacaoAtiva = ativa
        }

        // Ataque imediato, queda lenta: é o comportamento que se espera de um
        // medidor de pico e evita que ele fique tremendo.
        let pico = Double(estado.picoDeSaida)
        let novo = pico > nivel ? pico : nivel * 0.88
        if abs(novo - nivel) > 0.002 { nivel = min(novo, 1) }

        atualizarAvisos()
    }

    /// Comparar antes de atribuir evita republicar 60 vezes por segundo. No
    /// caso normal os dois lados estão vazios e a comparação é imediata.
    private func atualizarAvisos() {
        var novos = banco.falhas
        if let erro = motor.ultimoErro { novos.append(erro) }
        if novos != avisos { avisos = novos }
    }

    // MARK: - Sementes

    /// Semente nova a cada chamada. O relógio entra para que reabrir o app não
    /// repita a mesma sequência de sorteios.
    private func proximaSemente() -> UInt64 {
        contadorDeSementes &+= 1
        let relogio = UInt64(Date().timeIntervalSince1970 * 1000)
        return relogio ^ (contadorDeSementes &* 0x9E37_79B9_7F4A_7C15)
    }

    // MARK: - ALEATORIO · GERAR · EVOLUIR

    /// ALEATORIO — caracter novo: sorteia os parâmetros, o kit e as quatro
    /// variações de uma vez.
    ///
    /// Preencher as quatro, e não só a que está à vista, é o que faz ENCADEAR
    /// valer alguma coisa logo de cara: A é o padrão base e B, C e D são
    /// evoluções sucessivas dele, então o encadeamento vira uma frase de
    /// quatro compassos que anda em vez de repetir.
    func aleatorio() {
        aplicarSorteioCompleto(semente: proximaSemente())
        agendarSalvamento()
    }

    private func aplicarSorteioCompleto(semente: UInt64) {
        let (novoCaracter, base, sons) = GeradorDePadroes.aleatorio(semente: semente)
        caracter = novoCaracter
        somSelecionado = sons

        var atual = base
        padroes[0] = base
        for variacao in 1..<Self.numeroDeVariacoes {
            atual = GeradorDePadroes.evoluir(atual, caracter: novoCaracter,
                                             semente: semente &+ UInt64(variacao) &* 0x1234_5678)
            padroes[variacao] = atual
        }
        variacaoAtiva = 0
        estado.variacaoAtiva = 0
        sincronizarTudo()
    }

    /// GERAR — mesmo caracter, outro padrão. Só a variação à vista muda.
    func gerar() {
        padroes[variacaoAtiva] = GeradorDePadroes.gerar(caracter: caracter,
                                                        semente: proximaSemente())
        estado.gravar(padroes[variacaoAtiva], em: variacaoAtiva)
        agendarSalvamento()
    }

    /// EVOLUIR — o groove anda, o esqueleto fica.
    func evoluir() {
        padroes[variacaoAtiva] = GeradorDePadroes.evoluir(padroes[variacaoAtiva],
                                                          caracter: caracter,
                                                          semente: proximaSemente())
        estado.gravar(padroes[variacaoAtiva], em: variacaoAtiva)
        agendarSalvamento()
    }

    func limparVariacao() {
        padroes[variacaoAtiva].limparTudo()
        estado.gravar(padroes[variacaoAtiva], em: variacaoAtiva)
        agendarSalvamento()
    }

    func escolherVariacao(_ variacao: Int) {
        guard variacao >= 0 && variacao < Self.numeroDeVariacoes else { return }
        variacaoAtiva = variacao
        estado.variacaoAtiva = Int32(variacao)
        agendarSalvamento()
    }

    // MARK: - Parâmetros do caracter

    private func alterarCaracter(_ mudanca: (inout Caracter) -> Void) {
        var c = caracter
        mudanca(&c)
        caracter = c
        // SWING é o único parâmetro do sorteio que o motor lê ao vivo: os
        // outros só valem no próximo GERAR/EVOLUIR, porque estão gravados no
        // padrão. Mexer neles não deve mudar o que já está tocando.
        estado.swing = Float(c.swing)
        agendarSalvamento()
    }

    var densidade: Double {
        get { caracter.densidade }
        set { alterarCaracter { $0.densidade = newValue } }
    }
    var caos: Double {
        get { caracter.caos }
        set { alterarCaracter { $0.caos = newValue } }
    }
    var randVel: Double {
        get { caracter.randVel }
        set { alterarCaracter { $0.randVel = newValue } }
    }
    var subBatidas: Double {
        get { caracter.subBatidas }
        set { alterarCaracter { $0.subBatidas = newValue } }
    }
    var acento: Double {
        get { caracter.acento }
        set { alterarCaracter { $0.acento = newValue } }
    }
    var swing: Double {
        get { caracter.swing }
        set { alterarCaracter { $0.swing = newValue } }
    }
    var drift: Double {
        get { caracter.drift }
        set { alterarCaracter { $0.drift = newValue } }
    }
    var evolucao: Double {
        get { caracter.evolucao }
        set { alterarCaracter { $0.evolucao = newValue } }
    }
    var modeloDeGroove: ModeloDeGroove {
        get { caracter.modelo }
        set { alterarCaracter { $0.modelo = newValue } }
    }

    // MARK: - Edição da grade

    func ligado(faixa: Int, passo: Int) -> Bool {
        padroes[variacaoAtiva].ligado(faixa: faixa, passo: passo)
    }

    func velocidade(faixa: Int, passo: Int) -> Float {
        padroes[variacaoAtiva].velocidade(faixa: faixa, passo: passo)
    }

    func subBatidas(faixa: Int, passo: Int) -> Int {
        padroes[variacaoAtiva].subBatidas(faixa: faixa, passo: passo)
    }

    /// Toque simples: calado → forte → médio → fraco → calado.
    /// Percorrer a velocidade no mesmo alvo evita um gesto escondido.
    func avancarPasso(faixa: Int, passo: Int) {
        let atual = velocidade(faixa: faixa, passo: passo)
        let proxima: Float
        switch atual {
        case 0:            proxima = 1.0
        case 0.75...1.0:   proxima = 0.70
        case 0.45..<0.75:  proxima = 0.35
        default:           proxima = 0
        }
        if proxima == 0 {
            padroes[variacaoAtiva].desligar(faixa: faixa, passo: passo)
        } else {
            padroes[variacaoAtiva].ligar(
                faixa: faixa, passo: passo, velocidade: proxima,
                subBatidas: Int32(max(subBatidas(faixa: faixa, passo: passo), 1)),
                deslocamento: padroes[variacaoAtiva]
                    .deslocamento[Padrao.indice(faixa: faixa, passo: passo)])
        }
        repassarCelula(faixa: faixa, passo: passo)
    }

    /// Toque longo: percorre as sub-batidas, 1 → 2 → 3 → 4 → 1.
    func avancarSubBatidas(faixa: Int, passo: Int) {
        guard ligado(faixa: faixa, passo: passo) else { return }
        let i = Padrao.indice(faixa: faixa, passo: passo)
        padroes[variacaoAtiva].subBatidas[i] =
            padroes[variacaoAtiva].subBatidas[i] % 4 + 1
        repassarCelula(faixa: faixa, passo: passo)
    }

    func definirPasso(faixa: Int, passo: Int, ligado novoEstado: Bool) {
        guard ligado(faixa: faixa, passo: passo) != novoEstado else { return }
        if novoEstado {
            padroes[variacaoAtiva].ligar(faixa: faixa, passo: passo, velocidade: 0.85)
        } else {
            padroes[variacaoAtiva].desligar(faixa: faixa, passo: passo)
        }
        repassarCelula(faixa: faixa, passo: passo)
    }

    func limparFaixa(_ faixa: Int) {
        padroes[variacaoAtiva].limparFaixa(faixa)
        estado.gravar(padroes[variacaoAtiva], em: variacaoAtiva)
        agendarSalvamento()
    }

    private func repassarCelula(faixa: Int, passo: Int) {
        let p = padroes[variacaoAtiva]
        let i = Padrao.indice(faixa: faixa, passo: passo)
        estado.gravarCelula(variacao: variacaoAtiva, faixa: faixa, passo: passo,
                            velocidade: p.velocidade[i], subBatidas: p.subBatidas[i],
                            deslocamento: p.deslocamento[i])
        agendarSalvamento()
    }

    // MARK: - Escolha do som
    //
    // É a diferença central em relação à versão VST: em vez de arrastar um
    // arquivo para cada linha, a track escolhe entre 5 sons que já estão
    // carregados na memória. Trocar de som é escrever um índice.

    func escolherSom(faixa: Int, som: Int) {
        guard faixa < Self.numeroDeFaixas,
              som >= 0, som < CatalogoDeSamples.sonsPorFaixa else { return }
        somSelecionado[faixa] = som
        estado.amostraDaFaixa[faixa] =
            Int32(CatalogoDeSamples.indiceGlobal(faixa: faixa, som: som))
        motor.tocarAgora(faixa: faixa)      // pré-escuta
        agendarSalvamento()
    }

    func somAtual(daFaixa faixa: Int) -> SomCatalogo {
        faixas[faixa].sons[min(somSelecionado[faixa], faixas[faixa].sons.count - 1)]
    }

    // MARK: - Parâmetros da track

    func definirVolume(faixa: Int, _ valor: Double) {
        volume[faixa] = Float(valor)
        estado.volume[faixa] = Float(valor)
        agendarSalvamento()
    }

    func definirPanorama(faixa: Int, _ valor: Double) {
        panorama[faixa] = Float(valor)
        estado.panorama[faixa] = Float(valor)
        agendarSalvamento()
    }

    func definirAfinacao(faixa: Int, _ valor: Double) {
        afinacao[faixa] = Float(valor)
        estado.afinacao[faixa] = Float(valor)
        agendarSalvamento()
    }

    func alternarMudo(faixa: Int) {
        mudo[faixa].toggle()
        aplicarMudoESolo()
        agendarSalvamento()
    }

    func alternarSolo(faixa: Int) {
        solo[faixa].toggle()
        aplicarMudoESolo()
        agendarSalvamento()
    }

    /// Solo em qualquer track emudece todas as outras; o mute continua valendo
    /// por cima, então uma track em solo e mudo segue muda.
    private func aplicarMudoESolo() {
        let temSolo = solo.contains(true)
        for faixa in 0..<Self.numeroDeFaixas {
            estado.silenciada[faixa] = (mudo[faixa] || (temSolo && !solo[faixa])) ? 1 : 0
        }
    }

    func faixaEstaSoando(_ faixa: Int) -> Bool {
        let temSolo = solo.contains(true)
        return !(mudo[faixa] || (temSolo && !solo[faixa]))
    }

    func tocarPad(faixa: Int) {
        motor.tocarAgora(faixa: faixa)
    }

    // MARK: - Sincronização com o áudio

    /// Empurra o espelho inteiro para a memória lida pela thread de áudio.
    private func sincronizarTudo() {
        for variacao in 0..<Self.numeroDeVariacoes {
            estado.gravar(padroes[variacao], em: variacao)
        }
        for faixa in 0..<Self.numeroDeFaixas {
            estado.amostraDaFaixa[faixa] = Int32(
                CatalogoDeSamples.indiceGlobal(faixa: faixa, som: somSelecionado[faixa]))
            estado.volume[faixa] = volume[faixa]
            estado.panorama[faixa] = panorama[faixa]
            estado.afinacao[faixa] = afinacao[faixa]
        }
        aplicarMudoESolo()
        estado.bpm = Float(bpm)
        estado.swing = Float(caracter.swing)
        estado.volumeGeral = Float(volumeGeral)
        estado.encadear = encadear ? 1 : 0
        estado.variacaoAtiva = Int32(variacaoAtiva)
    }

    // MARK: - Persistência

    private func agendarSalvamento() {
        guard pronto else { return }
        salvamentoPendente?.cancel()
        let tarefa = DispatchWorkItem { [weak self] in self?.salvar() }
        salvamentoPendente = tarefa
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: tarefa)
    }

    private struct Sessao: Codable {
        var versao = 1
        var bpm: Double
        var volumeGeral: Double
        var encadear: Bool
        var variacaoAtiva: Int
        var caracter: Caracter
        var padroes: [Padrao]
        var somSelecionado: [Int]
        var volume: [Float]
        var panorama: [Float]
        var afinacao: [Float]
        var mudo: [Bool]
        var solo: [Bool]
    }

    private func salvar() {
        let sessao = Sessao(bpm: bpm, volumeGeral: volumeGeral, encadear: encadear,
                            variacaoAtiva: variacaoAtiva, caracter: caracter,
                            padroes: padroes, somSelecionado: somSelecionado,
                            volume: volume, panorama: panorama, afinacao: afinacao,
                            mudo: mudo, solo: solo)
        guard let dados = try? JSONEncoder().encode(sessao) else { return }
        UserDefaults.standard.set(dados, forKey: Self.chaveDeSessao)
    }

    /// Devolve falso se não havia sessão salva ou se ela veio de um formato
    /// incompatível — nesse caso o app sorteia em vez de abrir num estado meio
    /// preenchido.
    private func restaurar() -> Bool {
        guard let dados = UserDefaults.standard.data(forKey: Self.chaveDeSessao),
              let s = try? JSONDecoder().decode(Sessao.self, from: dados) else { return false }
        let n = Self.numeroDeFaixas
        guard s.padroes.count == Self.numeroDeVariacoes,
              s.padroes.allSatisfy(\.temFormatoValido),
              s.somSelecionado.count == n, s.volume.count == n, s.panorama.count == n,
              s.afinacao.count == n, s.mudo.count == n, s.solo.count == n else { return false }

        bpm = s.bpm
        volumeGeral = s.volumeGeral
        encadear = s.encadear
        variacaoAtiva = min(max(s.variacaoAtiva, 0), Self.numeroDeVariacoes - 1)
        caracter = s.caracter
        padroes = s.padroes
        somSelecionado = s.somSelecionado.map { min(max($0, 0), CatalogoDeSamples.sonsPorFaixa - 1) }
        volume = s.volume
        panorama = s.panorama
        afinacao = s.afinacao
        mudo = s.mudo
        solo = s.solo
        return true
    }
}
