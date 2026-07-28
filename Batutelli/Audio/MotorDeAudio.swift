//  MotorDeAudio.swift
//  Batutelli Mobile
//
//  Sequenciador e mixagem, rodando dentro do callback de render de um
//  AVAudioSourceNode.
//
//  Regra que guia todo este arquivo: dentro de `renderizar` não existe
//  alocação de memória, lock, ARC nem chamada Objective-C. Para isso, tudo o
//  que o render precisa é copiado para ponteiros e valores triviais guardados
//  neste objeto na abertura — nem o banco de amostras, nem o catálogo, nem o
//  EstadoCompartilhado são acessados como objeto durante a execução.
//
//  O relógio é o próprio contador de amostras do render, não um Timer. É o que
//  dá precisão de amostra ao sequenciador: um Timer do sistema tem jitter de
//  vários milissegundos, audível como oscilação de andamento.

import AVFoundation
import Foundation

final class MotorDeAudio {

    // MARK: - Tipos internos

    /// Uma nota soando.
    private struct Voz {
        var ativa: Bool = false
        var amostras: UnsafePointer<Float>? = nil
        var comprimento: Int = 0
        var posicao: Double = 0          // fracionária: permite mudar afinação
        var incremento: Double = 1
        var ganhoEsq: Float = 0
        var ganhoDir: Float = 0
        var grupoDeCorte: Int32 = 0
        var liberando: Bool = false
        var ganhoDeLiberacao: Float = 1
        /// Quadros a esperar antes de começar. É o que realiza o micro-timing
        /// e o espaçamento das sub-batidas dentro do passo.
        var atraso: Int = 0
        var idade: UInt64 = 0
    }

    /// Amostra vista pela thread de áudio: só memória crua, sem Array.
    private struct ReferenciaDeAmostra {
        var dados: UnsafePointer<Float>? = nil
        var comprimento: Int = 0
        /// Razão entre a taxa do arquivo e a da placa, já calculada.
        var incrementoBase: Double = 1
    }

    /// Ponteiros dos escalares com nomes. Uma struct de ponteiros não é
    /// contada por ARC e as propriedades calculadas somem na compilação,
    /// então nomear aqui não custa nada no render.
    private struct Reais {
        let base: UnsafeMutablePointer<Float>
        var bpm: Float { base[0] }
        var swing: Float { base[1] }
        var volumeGeral: Float { base[2] }
        func definirPico(_ valor: Float) { base[3] = valor }
    }

    private struct Inteiros {
        let base: UnsafeMutablePointer<Int32>
        var tocando: Int32 { base[0] }
        var variacaoAtiva: Int32 { base[2] }
        var encadear: Int32 { base[3] }
        var volta: Int32 { base[4] }
        func definirPassoAtual(_ v: Int32) { base[1] = v }
        func definirVariacao(_ v: Int32) { base[2] = v }
        func definirVolta(_ v: Int32) { base[4] = v }
    }

    // MARK: - Estado

    let estado: EstadoCompartilhado
    private let banco: BancoDeSamples

    private let engine = AVAudioEngine()
    private var noFonte: AVAudioSourceNode?

    // Cópias dos ponteiros do EstadoCompartilhado, para o render nunca
    // precisar desreferenciar a classe.
    private let pVelocidade: UnsafeMutablePointer<Float>
    private let pSubBatidas: UnsafeMutablePointer<Int32>
    private let pDeslocamento: UnsafeMutablePointer<Float>
    private let pAmostra: UnsafeMutablePointer<Int32>
    private let pSilenciada: UnsafeMutablePointer<Int32>
    private let pGatilho: UnsafeMutablePointer<Int32>
    private let pGrupo: UnsafeMutablePointer<Int32>
    private let pVolume: UnsafeMutablePointer<Float>
    private let pPanorama: UnsafeMutablePointer<Float>
    private let pAfinacao: UnsafeMutablePointer<Float>
    private let reais: Reais
    private let inteiros: Inteiros

    private var vozes: UnsafeMutablePointer<Voz>
    private var referencias: UnsafeMutablePointer<ReferenciaDeAmostra>

    // Contagens guardadas como `let` de instância: uma `static let` custaria
    // uma checagem de inicialização preguiçosa a cada acesso no render.
    private let totalDeVozes: Int
    private let totalDeFaixas: Int
    private let totalDePassos: Int
    private let totalDeVariacoes: Int
    private let totalDeReferencias: Int

    private var proximaVoz = 0
    private var contadorDeIdade: UInt64 = 0

    private var passoCorrente = -1
    private var amostrasRestantes: Double = 0
    private var estavaTocando: Int32 = 0

    private var taxa: Double = 44100
    private var coeficienteDeLiberacao: Float = 0.999
    private var observadoresRegistrados = false

    /// Limiar do limitador de saída, -3,1 dBFS.
    private let limiarDoLimitador: Float = 0.7

    /// Atraso de referência aplicado a TODA batida, em fração de passo.
    ///
    /// Existe para que o micro-timing possa adiantar uma batida. Sem ele, um
    /// deslocamento negativo teria de disparar antes da fronteira do passo, o
    /// que exigiria olhar um passo à frente. Com o deslocamento somado a esta
    /// referência, tudo continua sendo atraso — e um atraso igual em todas as
    /// batidas é inaudível, porque o app não sincroniza com nada externo.
    private let deslocamentoDeReferencia: Double = 0.15

    private(set) var iniciado = false

    /// Erros de configuração de áudio, mostrados na tela em vez de engolidos.
    private(set) var ultimoErro: String?

    // MARK: - Ciclo de vida

    init(banco: BancoDeSamples) {
        // Via variável local: em `init` só se pode ler `self` depois que todas
        // as propriedades armazenadas têm valor.
        let estado = EstadoCompartilhado()
        self.estado = estado
        self.banco = banco

        pVelocidade = estado.velocidade
        pSubBatidas = estado.subBatidas
        pDeslocamento = estado.deslocamento
        pAmostra = estado.amostraDaFaixa
        pSilenciada = estado.silenciada
        pGatilho = estado.gatilhoManual
        pGrupo = estado.grupoDeCorte
        pVolume = estado.volume
        pPanorama = estado.panorama
        pAfinacao = estado.afinacao
        reais = Reais(base: estado.reais)
        inteiros = Inteiros(base: estado.inteiros)

        totalDeFaixas = EstadoCompartilhado.numeroDeFaixas
        totalDePassos = EstadoCompartilhado.numeroDePassos
        totalDeVariacoes = EstadoCompartilhado.numeroDeVariacoes
        totalDeReferencias = max(banco.amostras.count, 1)

        // 10 tracks x até 4 sub-batidas cabem num passo só; somando as caudas
        // longas que ainda estão soando, 64 vozes dão folga confortável.
        let vozesTotais = 64
        totalDeVozes = vozesTotais
        vozes = .allocate(capacity: vozesTotais)
        vozes.initialize(repeating: Voz(), count: vozesTotais)

        referencias = .allocate(capacity: totalDeReferencias)
        referencias.initialize(repeating: ReferenciaDeAmostra(), count: totalDeReferencias)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        pararEngine()
        vozes.deinitialize(count: totalDeVozes)
        vozes.deallocate()
        referencias.deinitialize(count: totalDeReferencias)
        referencias.deallocate()
    }

    // MARK: - Partida

    func iniciar() {
        guard !iniciado else { return }
        do {
            try configurarSessao()
        } catch {
            ultimoErro = "Sessão de áudio: \(error.localizedDescription)"
            return
        }

        taxa = AVAudioSession.sharedInstance().sampleRate
        if taxa < 8000 { taxa = 44100 }
        atualizarReferencias()
        atualizarCoeficienteDeLiberacao()

        guard let formato = AVAudioFormat(standardFormatWithSampleRate: taxa, channels: 2) else {
            ultimoErro = "Não foi possível criar o formato de saída."
            return
        }

        // Uma reabertura (troca de rota, por exemplo) precisa soltar o nó
        // antigo, senão a engine acumula fontes mudas a cada troca.
        if let antigo = noFonte {
            engine.detach(antigo)
            noFonte = nil
        }

        // `unowned(unsafe)` de propósito: uma captura forte criaria ciclo, e
        // uma `weak` faria a thread de áudio pagar ARC a cada bloco. O motor é
        // dono da engine, então o nó nunca sobrevive ao motor.
        let no = AVAudioSourceNode(format: formato) {
            [unowned(unsafe) self] silencio, _, quadros, listaDeBuffers in
            self.renderizar(quadros: Int(quadros), lista: listaDeBuffers, silencio: silencio)
        }
        noFonte = no

        engine.attach(no)
        engine.connect(no, to: engine.mainMixerNode, format: formato)
        engine.prepare()

        do {
            try engine.start()
            iniciado = true
            ultimoErro = nil
        } catch {
            ultimoErro = "Engine de áudio: \(error.localizedDescription)"
            return
        }

        registrarObservadores()
    }

    private func configurarSessao() throws {
        let sessao = AVAudioSession.sharedInstance()
        try sessao.setCategory(.playback, mode: .default, options: [])
        // 5 ms é o menor valor que a maioria dos iPhones atende de fato; o
        // sistema pode entregar mais, por isso a taxa real é relida depois.
        try sessao.setPreferredIOBufferDuration(0.005)
        try sessao.setActive(true)
    }

    private func atualizarReferencias() {
        for i in 0..<min(totalDeReferencias, banco.amostras.count) {
            let a = banco.amostras[i]
            referencias[i] = ReferenciaDeAmostra(
                dados: UnsafePointer(a.dados),
                comprimento: a.comprimento,
                // As amostras são de 44,1 kHz e a placa costuma rodar a
                // 48 kHz. Em vez de reamostrar na carga, a diferença entra
                // aqui e a própria interpolação da voz resolve. Como o passo
                // fica menor que 1, é interpolação, não decimação: não gera
                // aliasing (só uma perda leve de agudos).
                incrementoBase: a.taxa / taxa
            )
        }
    }

    private func atualizarCoeficienteDeLiberacao() {
        // Queda para -60 dB em 6 ms: evita clique ao cortar uma voz.
        let amostrasDeLiberacao = max(0.006 * taxa, 1)
        coeficienteDeLiberacao = Float(pow(0.001, 1.0 / amostrasDeLiberacao))
    }

    private func pararEngine() {
        if engine.isRunning { engine.stop() }
        iniciado = false
    }

    // MARK: - Interrupções e troca de rota

    private func registrarObservadores() {
        guard !observadoresRegistrados else { return }
        observadoresRegistrados = true
        let centro = NotificationCenter.default
        centro.addObserver(self, selector: #selector(aoInterromper(_:)),
                           name: AVAudioSession.interruptionNotification, object: nil)
        centro.addObserver(self, selector: #selector(aoTrocarRota(_:)),
                           name: AVAudioSession.routeChangeNotification, object: nil)
    }

    /// Ligação, alarme ou outro app tomando o áudio.
    @objc private func aoInterromper(_ nota: Notification) {
        guard let info = nota.userInfo,
              let bruto = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let tipo = AVAudioSession.InterruptionType(rawValue: bruto) else { return }

        switch tipo {
        case .began:
            estado.tocando = 0
            estado.passoAtual = -1
            pararEngine()
        case .ended:
            let opcoes = (info[AVAudioSessionInterruptionOptionKey] as? UInt).map {
                AVAudioSession.InterruptionOptions(rawValue: $0)
            }
            if opcoes?.contains(.shouldResume) == true { retomar() }
        @unknown default:
            break
        }
    }

    /// Fone desconectado, saída trocada para Bluetooth, etc. A taxa de
    /// amostragem pode mudar junto, então os incrementos são recalculados.
    @objc private func aoTrocarRota(_ nota: Notification) {
        let novaTaxa = AVAudioSession.sharedInstance().sampleRate
        if novaTaxa > 8000, abs(novaTaxa - taxa) > 1 {
            estado.tocando = 0
            estado.passoAtual = -1
            pararEngine()
            iniciar()          // reabre com a taxa nova e refaz os incrementos
        } else if iniciado, !engine.isRunning {
            retomar()
        }
    }

    private func retomar() {
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            if !engine.isRunning {
                try engine.start()
                iniciado = true
            }
            ultimoErro = nil
        } catch {
            ultimoErro = "Retomada de áudio: \(error.localizedDescription)"
        }
    }

    // MARK: - Transporte (chamado pela UI)

    func tocar() {
        if !iniciado { iniciar() }
        if !engine.isRunning { retomar() }
        estado.tocando = 1
    }

    func parar() {
        estado.tocando = 0
        estado.passoAtual = -1
    }

    /// Dispara uma track fora do sequenciador (modo pad e pré-escuta do som).
    func tocarAgora(faixa: Int) {
        guard faixa >= 0 && faixa < totalDeFaixas else { return }
        if !iniciado { iniciar() }
        estado.gatilhoManual[faixa] = 1
    }

    // MARK: - Render

    private func renderizar(quadros: Int,
                            lista: UnsafeMutablePointer<AudioBufferList>,
                            silencio: UnsafeMutablePointer<ObjCBool>) -> OSStatus {
        let buffers = UnsafeMutableAudioBufferListPointer(lista)
        guard quadros > 0, buffers.count > 0,
              let esq = buffers[0].mData?.assumingMemoryBound(to: Float.self) else {
            silencio.pointee = true
            return noErr
        }
        // O formato padrão do AVAudioEngine é não-intercalado. Se por algum
        // motivo a saída vier mono, os dois ponteiros coincidem e a mixagem
        // soma os dois lados no mesmo buffer.
        let dir: UnsafeMutablePointer<Float>
        if buffers.count > 1, let segundo = buffers[1].mData?.assumingMemoryBound(to: Float.self) {
            dir = segundo
        } else {
            dir = esq
        }

        esq.update(repeating: 0, count: quadros)
        if dir != esq { dir.update(repeating: 0, count: quadros) }

        consumirGatilhosManuais()

        let tocando = inteiros.tocando
        if tocando != 0 && estavaTocando == 0 {
            // Começar do zero: o passo 0 dispara já no primeiro quadro.
            passoCorrente = -1
            amostrasRestantes = 0
        }
        estavaTocando = tocando

        var posicao = 0
        while posicao < quadros {
            var pedaco = quadros - posicao
            if tocando != 0 {
                if amostrasRestantes <= 0 { avancarPasso() }
                // Corta o bloco na fronteira do passo, para que o disparo caia
                // no quadro exato em vez de no início do buffer.
                pedaco = min(pedaco, max(1, Int(amostrasRestantes.rounded(.up))))
                amostrasRestantes -= Double(pedaco)
            }
            misturar(esq: esq, dir: dir, inicio: posicao, quantidade: pedaco)
            posicao += pedaco
        }

        // Volume geral, limitador e medição de pico no mesmo passe.
        let mestre = min(max(reais.volumeGeral, 0), 1)
        var pico: Float = 0
        if dir == esq {
            for i in 0..<quadros {
                let a = limitar(esq[i] * mestre)
                esq[i] = a
                let m = abs(a)
                if m > pico { pico = m }
            }
        } else {
            for i in 0..<quadros {
                let a = limitar(esq[i] * mestre)
                let b = limitar(dir[i] * mestre)
                esq[i] = a
                dir[i] = b
                let m = max(abs(a), abs(b))
                if m > pico { pico = m }
            }
        }
        reais.definirPico(pico)
        silencio.pointee = ObjCBool(pico == 0)
        return noErr
    }

    /// Limitador de joelho suave na saída.
    ///
    /// Existe porque as tracks somadas passam de 0 dBFS: medindo com os WAVs
    /// reais (Tools/testar_mixagem.py), todas acentuadas no mesmo passo
    /// estouram o barramento. Sem isto, o transiente seria cortado a faca.
    ///
    /// Abaixo do limiar o sinal passa sem tocar em nada; acima, a tangente
    /// hiperbólica leva o excesso assintoticamente até 1,0, sem nunca alcançar.
    /// Não tem lookahead nem estado, então não adiciona latência nem precisa de
    /// memória — cabe na thread de áudio.
    private func limitar(_ x: Float) -> Float {
        let t = limiarDoLimitador
        let magnitude = abs(x)
        if magnitude <= t { return x }
        let excesso = (magnitude - t) / (1 - t)
        let comprimido = t + (1 - t) * tanhf(excesso)
        return x < 0 ? -comprimido : comprimido
    }

    /// Pads tocados pela interface. A UI escreve 1; aqui consumimos e zeramos.
    private func consumirGatilhosManuais() {
        for faixa in 0..<totalDeFaixas where pGatilho[faixa] != 0 {
            pGatilho[faixa] = 0
            disparar(faixa: faixa, velocidade: 1.0, atraso: 0)
        }
    }

    private func avancarPasso() {
        passoCorrente = (passoCorrente + 1) % totalDePassos

        if passoCorrente == 0 {
            inteiros.definirVolta(inteiros.volta &+ 1)
            if inteiros.encadear != 0 {
                // A troca acontece ANTES de ler as batidas do passo 0, senão a
                // cabeça do compasso sairia com o conteúdo da variação velha.
                inteiros.definirVariacao((inteiros.variacaoAtiva + 1)
                                         % Int32(totalDeVariacoes))
            }
        }

        let duracao = duracaoDoPasso(passoCorrente)
        let variacao = Int(min(max(inteiros.variacaoAtiva, 0), Int32(totalDeVariacoes - 1)))
        let base = (variacao * totalDeFaixas) * totalDePassos

        for faixa in 0..<totalDeFaixas {
            let celula = base + faixa * totalDePassos + passoCorrente
            let velocidade = pVelocidade[celula]
            guard velocidade > 0 else { continue }

            // Micro-timing: o deslocamento gravado soma à referência fixa, e o
            // resultado nunca fica negativo — é sempre um atraso em quadros.
            let atrasoBase = (deslocamentoDeReferencia
                              + Double(pDeslocamento[celula])) * duracao
            let divisoes = Int(min(max(pSubBatidas[celula], 1), 4))

            for k in 0..<divisoes {
                let atraso = atrasoBase + Double(k) * duracao / Double(divisoes)
                // As repetições saem mais fracas que a primeira: é o que faz a
                // sub-batida soar como ornamento e não como quatro batidas.
                let ganho = k == 0 ? velocidade : velocidade * 0.68
                disparar(faixa: faixa, velocidade: ganho,
                         atraso: max(Int(atraso), 0))
            }
        }

        inteiros.definirPassoAtual(Int32(passoCorrente))
        // Acumula em vez de atribuir: o bloco é cortado em números inteiros de
        // quadros, então cada passo sobra uma fração de amostra. Atribuindo, a
        // sobra seria jogada fora e o andamento ficaria alguns milissegundos
        // adiantado ao longo de uma música inteira; somando, ela entra no
        // passo seguinte e o erro nunca acumula.
        amostrasRestantes += duracao
    }

    private func duracaoDoPasso(_ passo: Int) -> Double {
        let bpm = Double(min(max(reais.bpm, 40), 240))
        let base = 60.0 / bpm / 4.0 * taxa            // uma semicolcheia
        let s = Double(min(max(reais.swing, 0), 0.6))
        // O swing alonga o passo par e encurta o ímpar na mesma medida, então
        // o compasso continua com a mesma duração total.
        return passo % 2 == 0 ? base * (1 + s) : base * (1 - s)
    }

    private func disparar(faixa: Int, velocidade: Float, atraso: Int) {
        guard pSilenciada[faixa] == 0 else { return }

        let indice = Int(pAmostra[faixa])
        guard indice >= 0 && indice < totalDeReferencias else { return }
        let referencia = referencias[indice]
        guard let dados = referencia.dados, referencia.comprimento > 1 else { return }

        let grupo = pGrupo[faixa]
        // Só corta o que já está soando: uma voz ainda esperando o atraso dela
        // não deve ser morta por outra que foi disparada no mesmo passo.
        if grupo != 0 { cortarGrupo(grupo) }

        let voz = vozes.advanced(by: escolherVoz())

        let ganho = min(max(pVolume[faixa], 0), 1) * min(max(velocidade, 0), 1)
        let pan = min(max(pPanorama[faixa], -1), 1)
        // Lei de potência constante: o volume percebido não cai no centro.
        let angulo = (Double(pan) + 1) * 0.25 * Double.pi

        contadorDeIdade &+= 1
        voz.pointee.ativa = true
        voz.pointee.amostras = dados
        voz.pointee.comprimento = referencia.comprimento
        voz.pointee.posicao = 0
        voz.pointee.incremento = referencia.incrementoBase
            * Double(min(max(pAfinacao[faixa], 0.25), 4.0))
        voz.pointee.ganhoEsq = ganho * Float(cos(angulo))
        voz.pointee.ganhoDir = ganho * Float(sin(angulo))
        voz.pointee.grupoDeCorte = grupo
        voz.pointee.liberando = false
        voz.pointee.ganhoDeLiberacao = 1
        voz.pointee.atraso = atraso
        voz.pointee.idade = contadorDeIdade
    }

    /// Tracks do mesmo grupo se cortam — fechar o chimbal mata o som aberto.
    /// O corte é por rampa curta, não instantâneo, senão estala.
    private func cortarGrupo(_ grupo: Int32) {
        for v in 0..<totalDeVozes {
            let voz = vozes.advanced(by: v)
            if voz.pointee.ativa && voz.pointee.grupoDeCorte == grupo
                && voz.pointee.atraso == 0 {
                voz.pointee.liberando = true
            }
        }
    }

    /// Primeira voz livre; se não houver, a mais antiga.
    private func escolherVoz() -> Int {
        for _ in 0..<totalDeVozes {
            let i = proximaVoz
            proximaVoz = (proximaVoz + 1) % totalDeVozes
            if !vozes[i].ativa { return i }
        }
        var maisAntiga = 0
        var menorIdade = UInt64.max
        for v in 0..<totalDeVozes where vozes[v].idade < menorIdade {
            menorIdade = vozes[v].idade
            maisAntiga = v
        }
        return maisAntiga
    }

    private func misturar(esq: UnsafeMutablePointer<Float>,
                          dir: UnsafeMutablePointer<Float>,
                          inicio: Int,
                          quantidade: Int) {
        let mesmoCanal = (esq == dir)

        for v in 0..<totalDeVozes {
            let voz = vozes.advanced(by: v)
            guard voz.pointee.ativa, let dados = voz.pointee.amostras else { continue }

            var i = inicio
            let fim = inicio + quantidade

            // Espera do micro-timing / da sub-batida: consome quadros do bloco
            // sem escrever nada.
            if voz.pointee.atraso > 0 {
                let pular = min(voz.pointee.atraso, quantidade)
                voz.pointee.atraso -= pular
                i += pular
                if i >= fim { continue }
            }

            var posicao = voz.pointee.posicao
            var liberacao = voz.pointee.ganhoDeLiberacao
            let incremento = voz.pointee.incremento
            let ultimo = voz.pointee.comprimento - 1
            let ganhoEsq = voz.pointee.ganhoEsq
            let ganhoDir = voz.pointee.ganhoDir
            let coeficiente = voz.pointee.liberando ? coeficienteDeLiberacao : Float(1)
            var terminou = false

            while i < fim {
                let indice = Int(posicao)
                if indice >= ultimo { terminou = true; break }
                // Interpolação linear: permite afinação fracionária e absorve
                // a diferença entre os 44,1 kHz do arquivo e a taxa da placa.
                let fracao = Float(posicao - Double(indice))
                let bruto = dados[indice] + (dados[indice + 1] - dados[indice]) * fracao
                let amostra = bruto * liberacao

                if mesmoCanal {
                    esq[i] += amostra * (ganhoEsq + ganhoDir)
                } else {
                    esq[i] += amostra * ganhoEsq
                    dir[i] += amostra * ganhoDir
                }

                posicao += incremento
                liberacao *= coeficiente
                i += 1
                if liberacao < 0.0005 { terminou = true; break }
            }

            voz.pointee.posicao = posicao
            voz.pointee.ganhoDeLiberacao = liberacao
            if terminou {
                voz.pointee.ativa = false
                voz.pointee.amostras = nil
            }
        }
    }
}
