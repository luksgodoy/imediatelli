//  ModeloDoApp.swift
//  GrooveGary Mobile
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

    // MARK: - Grade

    @Published private(set) var mascaras: [Int32]
    @Published private(set) var acentos: [Int32]

    // MARK: - Por faixa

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

    @Published var swing: Double = 0 {
        didSet { estado.swing = Float(swing); agendarSalvamento() }
    }

    @Published var volumeGeral: Double = 0.85 {
        didSet { estado.volumeGeral = Float(volumeGeral); agendarSalvamento() }
    }

    /// Passo destacado na grade. -1 quando parado.
    @Published private(set) var passoVisivel: Int = -1

    /// Nível do medidor, já com queda suave para não piscar.
    @Published private(set) var nivel: Double = 0

    // MARK: - Interface

    @Published var faixaSelecionada: Int = 0
    @Published var nomeDoPreset: String = "Casa"

    var faixas: [FaixaCatalogo] { CatalogoDeSamples.faixas }

    /// Problemas de carregamento ou de sessão de áudio, mostrados na tela.
    ///
    /// Precisa ser publicado, e não calculado: o erro do motor só aparece
    /// depois de `iniciar()`, e nada notificaria a interface a tempo.
    @Published private(set) var avisos: [String] = []

    private var relogio: AnyCancellable?
    private var salvamentoPendente: DispatchWorkItem?
    private static let chaveDeSessao = "groovegary.sessao.v1"

    /// Falso até o fim de `init`. Restaurar a sessão passa pelos mesmos
    /// `didSet` das propriedades publicadas, que agendariam um salvamento —
    /// e agendar significa capturar `self` fraco num objeto que ainda está
    /// sendo construído. Além de inútil, é frágil.
    private var pronto = false

    // MARK: - Ciclo de vida

    init() {
        let banco = BancoDeSamples()
        self.banco = banco
        self.motor = MotorDeAudio(banco: banco)

        let n = Self.numeroDeFaixas
        mascaras = Array(repeating: 0, count: n)
        acentos = Array(repeating: 0, count: n)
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
            aplicar(preset: PadraoPreset.todos[0])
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
    //
    // O cursor da grade vem do contador de amostras da thread de áudio, lido
    // aqui a 60 Hz. Um Timer não serve como relógio do sequenciador, mas serve
    // muito bem para desenhar onde ele já está.

    private func iniciarRelogio() {
        guard relogio == nil else { return }
        relogio = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.lerEstadoDoAudio() }
    }

    private func lerEstadoDoAudio() {
        let passo = Int(estado.passoAtual)
        if passo != passoVisivel { passoVisivel = passo }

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

    // MARK: - Grade

    func passoLigado(faixa: Int, passo: Int) -> Bool {
        mascaras[faixa] & (1 << Int32(passo)) != 0
    }

    func passoAcentuado(faixa: Int, passo: Int) -> Bool {
        acentos[faixa] & (1 << Int32(passo)) != 0
    }

    func definirPasso(faixa: Int, passo: Int, ligado: Bool) {
        guard faixa < Self.numeroDeFaixas, passo < Self.numeroDePassos else { return }
        guard passoLigado(faixa: faixa, passo: passo) != ligado else { return }
        let bit: Int32 = 1 << Int32(passo)
        if ligado {
            mascaras[faixa] |= bit
        } else {
            mascaras[faixa] &= ~bit
            acentos[faixa] &= ~bit
        }
        estado.passos[faixa] = mascaras[faixa]
        estado.acentos[faixa] = acentos[faixa]
        agendarSalvamento()
    }

    /// Toque simples percorre desligado → ligado → acentuado → desligado.
    /// Assim o acento cabe no mesmo alvo de toque, sem gesto escondido.
    func avancarPasso(faixa: Int, passo: Int) {
        let bit: Int32 = 1 << Int32(passo)
        let ligado = mascaras[faixa] & bit != 0
        let acentuado = acentos[faixa] & bit != 0

        if !ligado {
            mascaras[faixa] |= bit
        } else if !acentuado {
            acentos[faixa] |= bit
        } else {
            mascaras[faixa] &= ~bit
            acentos[faixa] &= ~bit
        }
        estado.passos[faixa] = mascaras[faixa]
        estado.acentos[faixa] = acentos[faixa]
        agendarSalvamento()
    }

    func limparFaixa(_ faixa: Int) {
        mascaras[faixa] = 0
        acentos[faixa] = 0
        estado.passos[faixa] = 0
        estado.acentos[faixa] = 0
        agendarSalvamento()
    }

    func limparTudo() {
        for faixa in 0..<Self.numeroDeFaixas { limparFaixa(faixa) }
    }

    // MARK: - Escolha do som
    //
    // É a diferença central em relação à versão VST: em vez de abrir um
    // seletor de arquivo por faixa, o usuário escolhe entre 5 sons que já
    // estão carregados na memória. Trocar de som é escrever um índice.

    func escolherSom(faixa: Int, som: Int) {
        guard faixa < Self.numeroDeFaixas,
              som >= 0, som < CatalogoDeSamples.sonsPorFaixa else { return }
        somSelecionado[faixa] = som
        estado.amostraDaFaixa[faixa] =
            Int32(CatalogoDeSamples.indiceGlobal(faixa: faixa, som: som))
        // Pré-escuta: escolher um som toca esse som na hora.
        motor.tocarAgora(faixa: faixa)
        agendarSalvamento()
    }

    func somAtual(daFaixa faixa: Int) -> SomCatalogo {
        faixas[faixa].sons[min(somSelecionado[faixa], faixas[faixa].sons.count - 1)]
    }

    // MARK: - Parâmetros da faixa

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

    /// Solo em qualquer faixa emudece todas as outras; o mute continua valendo
    /// por cima, então uma faixa em solo e mudo segue muda.
    private func aplicarMudoESolo() {
        let temSolo = solo.contains(true)
        for faixa in 0..<Self.numeroDeFaixas {
            let silenciar = mudo[faixa] || (temSolo && !solo[faixa])
            estado.silenciada[faixa] = silenciar ? 1 : 0
        }
    }

    func faixaEstaSoando(_ faixa: Int) -> Bool {
        let temSolo = solo.contains(true)
        return !(mudo[faixa] || (temSolo && !solo[faixa]))
    }

    // MARK: - Pads

    func tocarPad(faixa: Int) {
        motor.tocarAgora(faixa: faixa)
    }

    // MARK: - Presets

    func aplicar(preset: PadraoPreset) {
        nomeDoPreset = preset.nome
        bpm = Double(preset.bpm)
        swing = Double(preset.swing)

        for faixa in 0..<Self.numeroDeFaixas {
            let linha = faixa < preset.linhas.count ? preset.linhas[faixa] : ""
            let (passos, acento) = PadraoPreset.mascaras(de: linha)
            mascaras[faixa] = passos
            acentos[faixa] = acento
            somSelecionado[faixa] = faixa < preset.sons.count ? preset.sons[faixa] : 0
            mudo[faixa] = false
            solo[faixa] = false
        }
        sincronizarTudo()
        agendarSalvamento()
    }

    /// Empurra o espelho inteiro para a memória lida pela thread de áudio.
    private func sincronizarTudo() {
        for faixa in 0..<Self.numeroDeFaixas {
            estado.passos[faixa] = mascaras[faixa]
            estado.acentos[faixa] = acentos[faixa]
            estado.amostraDaFaixa[faixa] = Int32(
                CatalogoDeSamples.indiceGlobal(faixa: faixa, som: somSelecionado[faixa]))
            estado.volume[faixa] = volume[faixa]
            estado.panorama[faixa] = panorama[faixa]
            estado.afinacao[faixa] = afinacao[faixa]
        }
        aplicarMudoESolo()
        estado.bpm = Float(bpm)
        estado.swing = Float(swing)
        estado.volumeGeral = Float(volumeGeral)
    }

    // MARK: - Persistência
    //
    // Salvar a cada toque na grade seria escrita demais, então o salvamento é
    // adiado meio segundo e reagendado a cada mudança.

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
        var swing: Double
        var volumeGeral: Double
        var nomeDoPreset: String
        var mascaras: [Int32]
        var acentos: [Int32]
        var somSelecionado: [Int]
        var volume: [Float]
        var panorama: [Float]
        var afinacao: [Float]
        var mudo: [Bool]
        var solo: [Bool]
    }

    private func salvar() {
        let sessao = Sessao(bpm: bpm, swing: swing, volumeGeral: volumeGeral,
                            nomeDoPreset: nomeDoPreset,
                            mascaras: mascaras, acentos: acentos,
                            somSelecionado: somSelecionado, volume: volume,
                            panorama: panorama, afinacao: afinacao,
                            mudo: mudo, solo: solo)
        guard let dados = try? JSONEncoder().encode(sessao) else { return }
        UserDefaults.standard.set(dados, forKey: Self.chaveDeSessao)
    }

    /// Devolve falso se não havia sessão salva ou se ela veio de um formato
    /// incompatível — nesse caso o app cai no preset inicial em vez de abrir
    /// num estado meio preenchido.
    private func restaurar() -> Bool {
        guard let dados = UserDefaults.standard.data(forKey: Self.chaveDeSessao),
              let s = try? JSONDecoder().decode(Sessao.self, from: dados) else { return false }
        let n = Self.numeroDeFaixas
        guard s.mascaras.count == n, s.acentos.count == n, s.somSelecionado.count == n,
              s.volume.count == n, s.panorama.count == n, s.afinacao.count == n,
              s.mudo.count == n, s.solo.count == n else { return false }

        bpm = s.bpm
        swing = s.swing
        volumeGeral = s.volumeGeral
        nomeDoPreset = s.nomeDoPreset
        mascaras = s.mascaras
        acentos = s.acentos
        somSelecionado = s.somSelecionado.map { min(max($0, 0), CatalogoDeSamples.sonsPorFaixa - 1) }
        volume = s.volume
        panorama = s.panorama
        afinacao = s.afinacao
        mudo = s.mudo
        solo = s.solo
        return true
    }
}
