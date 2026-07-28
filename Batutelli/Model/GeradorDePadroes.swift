//  GeradorDePadroes.swift
//  Batutelli Mobile
//
//  Sorteio de padrões, com as três operações do Batutelli VST:
//
//    ALEATORIO  caracter novo   — sorteia os parâmetros e gera um padrão
//    GERAR      mesmo caracter  — outro padrão, com os mesmos parâmetros
//    EVOLUIR    o groove anda   — mexe nos detalhes e mantém o esqueleto
//
//  O ponto difícil não é sortear, é sortear e sair groove. Um sorteio uniforme
//  produz ruído: bumbo em qualquer lugar, caixa fora do contratempo, nada com
//  que bater o pé. O que faz a diferença aqui são três decisões:
//
//  1. Cada track tem um PAPEL: um peso por passo, dizendo onde aquele
//     instrumento cai naturalmente. Bumbo pesa no 1 e no 9, caixa no 5 e no 13,
//     chimbal nas colcheias. O sorteio é enviesado por esses pesos.
//
//  2. O sorteio é SEM REPOSIÇÃO, com quantidade alvo. Em vez de jogar uma
//     moeda por passo (que faz a densidade variar demais entre um sorteio e
//     outro), cada track recebe um número de batidas e elas são distribuídas
//     proporcionalmente ao peso. Assim DENSIDADE quer dizer alguma coisa.
//
//  3. CAOS achata os pesos em vez de somar ruído. Elevar o peso a (1 - caos)
//     leva o perfil do papel até o uniforme de forma contínua: em 0 o
//     instrumento vai exatamente para o lugar dele, em 1 vai para qualquer
//     lugar — e todo o meio do caminho é utilizável.

import Foundation

// MARK: - Sorteio reproduzível

/// SplitMix64. Um gerador próprio, e não o do sistema, porque um padrão
/// precisa poder ser refeito a partir da semente — é o que permite testar o
/// algoritmo fora do app e reproduzir um sorteio que soou bem.
struct GeradorAleatorio {
    private var estado: UInt64

    init(semente: UInt64) { estado = semente }

    mutating func proximo() -> UInt64 {
        estado &+= 0x9E37_79B9_7F4A_7C15
        var z = estado
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Real em [0, 1).
    mutating func real() -> Double {
        Double(proximo() >> 11) * (1.0 / 9_007_199_254_740_992.0)
    }

    mutating func real(_ minimo: Double, _ maximo: Double) -> Double {
        minimo + real() * (maximo - minimo)
    }

    /// Inteiro em [0, n).
    mutating func inteiro(_ n: Int) -> Int {
        n <= 0 ? 0 : Int(proximo() % UInt64(n))
    }

    mutating func sorteia(_ probabilidade: Double) -> Bool {
        real() < probabilidade
    }

    mutating func umDe<T>(_ itens: [T]) -> T? {
        itens.isEmpty ? nil : itens[inteiro(itens.count)]
    }
}

// MARK: - Modelo de groove

/// Modelos de micro-timing, com os mesmos nomes do VST.
///
/// Como diz a própria tela do Batutelli, estes modelos são interpretação, não
/// medição de hardware: são curvas escolhidas de ouvido, não a transcrição do
/// comportamento de uma máquina específica.
enum ModeloDeGroove: String, CaseIterable, Codable {
    case reto = "RETO"
    case suave = "SUAVE"
    case firme = "FIRME"
    case minimal = "MINIMAL"

    /// Deslocamento fixo por posição no compasso, em fração de passo.
    func deslocamentoBase(passo: Int) -> Double {
        switch self {
        case .reto:
            return 0
        case .suave:
            // Semicolcheias um tico atrás: é o que dá a sensação de arrastado.
            return passo % 2 == 1 ? 0.055 : 0
        case .firme:
            return 0
        case .minimal:
            // Contratempo puxado para frente, empurrando a levada.
            return passo % 4 == 2 ? -0.045 : 0
        }
    }

    /// Quanto o DRIFT rende neste modelo. FIRME é quase quantizado.
    var fatorDeDrift: Double {
        switch self {
        case .reto: return 1.0
        case .suave: return 1.0
        case .firme: return 0.22
        case .minimal: return 0.65
        }
    }

    /// FIRME também separa mais forte de fraco, senão soa mecânico demais.
    var contrasteExtra: Double {
        self == .firme ? 0.18 : 0
    }
}

// MARK: - Caracter

/// O "caracter" de um groove: o conjunto de parâmetros de sorteio.
/// É o que ALEATORIO troca e o que GERAR mantém.
struct Caracter: Codable, Equatable {
    var densidade: Double = 0.50     // quantas batidas no total
    var caos: Double = 0.18          // quanto foge do lugar natural
    var randVel: Double = 0.30       // variação de velocidade
    var subBatidas: Double = 0.15    // chance de dividir o passo
    var acento: Double = 0.55        // contraste entre forte e fraco
    var swing: Double = 0.0          // 0 a 0,6 — atraso dos passos ímpares
    var drift: Double = 0.35         // tremor de micro-timing
    var evolucao: Double = 0.30      // quanto EVOLUIR mexe
    var modelo: ModeloDeGroove = .reto

    /// Caracter novo, dentro de limites que ainda produzem música.
    /// Sortear em 0..1 puro daria padrões inutilizáveis metade das vezes.
    static func sortear(_ rnd: inout GeradorAleatorio) -> Caracter {
        var c = Caracter()
        c.densidade = rnd.real(0.25, 0.85)
        c.caos = rnd.real(0.04, 0.55)
        c.randVel = rnd.real(0.10, 0.65)
        c.subBatidas = rnd.real(0.00, 0.50)
        c.acento = rnd.real(0.30, 0.90)
        // Metade dos grooves fica reto: swing em tudo cansa.
        c.swing = rnd.sorteia(0.5) ? 0 : rnd.real(0.10, 0.38)
        c.drift = rnd.real(0.10, 0.65)
        c.modelo = rnd.umDe(ModeloDeGroove.allCases) ?? .reto
        return c
    }
}

// MARK: - Papel de cada track

/// Onde cada instrumento cai naturalmente dentro do compasso.
struct PapelDaFaixa {
    /// Peso por passo, 0 a 1. É o viés do sorteio.
    let pesos: [Double]
    /// Batidas esperadas por compasso com DENSIDADE no meio.
    let batidasBase: Double
    /// Quanto esta track aceita sub-batidas. Bumbo quase nada, chimbal muito.
    let afinidadeSubBatida: Double
    /// Quanto o drift mexe nesta track. Bumbo firme, percussão solta.
    let humanizacao: Double
    /// Fração do peso máximo a partir da qual um passo conta como esqueleto.
    ///
    /// É por track, e não um número só para todas, por causa do chimbal: com
    /// um limiar único, o esqueleto do fechado (colcheias) engolia o do aberto
    /// (contratempos), e como o aberto ganha o choque, o fechado perdia
    /// esqueleto toda vez que os dois se cruzavam. Ajustando por papel, os
    /// dois esqueletos ficam em passos diferentes e não brigam.
    let limiarDeEsqueleto: Double

    var pesoMaximo: Double { pesos.max() ?? 1 }
}

enum PapeisDasFaixas {

    /// Na ordem do catálogo: BD1, BD2, SD, CP, CH, OH, TT, RS, PC, LP.
    static let todos: [PapelDaFaixa] = [

        // BD1 — âncora do compasso. Pesa no 1 e no 9.
        PapelDaFaixa(pesos: [1.00, 0.02, 0.10, 0.04, 0.30, 0.03, 0.14, 0.05,
                             0.80, 0.03, 0.12, 0.05, 0.26, 0.06, 0.18, 0.08],
                     batidasBase: 4.0, afinidadeSubBatida: 0.15, humanizacao: 0.35, limiarDeEsqueleto: 0.7),

        // BD2 — preenche os vãos do primeiro, quase nunca em cima dele.
        PapelDaFaixa(pesos: [0.05, 0.06, 0.18, 0.08, 0.10, 0.07, 0.22, 0.10,
                             0.08, 0.07, 0.20, 0.09, 0.12, 0.10, 0.26, 0.14],
                     batidasBase: 2.2, afinidadeSubBatida: 0.40, humanizacao: 0.50, limiarDeEsqueleto: 0.9),

        // SD — contratempo. 5 e 13 são quase obrigatórios.
        PapelDaFaixa(pesos: [0.02, 0.02, 0.05, 0.03, 1.00, 0.03, 0.08, 0.06,
                             0.04, 0.03, 0.07, 0.05, 0.95, 0.04, 0.12, 0.10],
                     batidasBase: 2.4, afinidadeSubBatida: 0.50, humanizacao: 0.45, limiarDeEsqueleto: 0.8),

        // CP — anda junto da caixa, reforçando.
        PapelDaFaixa(pesos: [0.02, 0.01, 0.03, 0.02, 0.70, 0.02, 0.05, 0.03,
                             0.03, 0.02, 0.04, 0.03, 0.68, 0.03, 0.06, 0.05],
                     batidasBase: 1.4, afinidadeSubBatida: 0.30, humanizacao: 0.55, limiarDeEsqueleto: 0.8),

        // CH — o motor. Colcheias fortes, semicolcheias médias.
        PapelDaFaixa(pesos: [0.90, 0.30, 0.70, 0.32, 0.85, 0.30, 0.70, 0.34,
                             0.88, 0.30, 0.70, 0.32, 0.85, 0.32, 0.72, 0.40],
                     batidasBase: 8.0, afinidadeSubBatida: 1.00, humanizacao: 0.70, limiarDeEsqueleto: 0.82),

        // OH — abre no contratempo, respirando entre os fechados.
        PapelDaFaixa(pesos: [0.05, 0.04, 0.35, 0.05, 0.06, 0.04, 0.40, 0.06,
                             0.05, 0.04, 0.35, 0.05, 0.06, 0.05, 0.45, 0.10],
                     batidasBase: 2.0, afinidadeSubBatida: 0.25, humanizacao: 0.65, limiarDeEsqueleto: 0.7),

        // TT — vive no fim do compasso, na virada.
        PapelDaFaixa(pesos: [0.03, 0.02, 0.04, 0.03, 0.03, 0.03, 0.06, 0.04,
                             0.04, 0.03, 0.08, 0.05, 0.05, 0.06, 0.22, 0.18],
                     batidasBase: 1.1, afinidadeSubBatida: 0.60, humanizacao: 0.60, limiarDeEsqueleto: 0.78),

        // RS — síncope solta, sem posição fixa.
        PapelDaFaixa(pesos: [0.06, 0.10, 0.14, 0.10, 0.06, 0.12, 0.16, 0.10,
                             0.06, 0.10, 0.15, 0.10, 0.07, 0.12, 0.18, 0.12],
                     batidasBase: 2.2, afinidadeSubBatida: 0.90, humanizacao: 0.80, limiarDeEsqueleto: 0.95),

        // PC — trama de fundo, mais densa que o aro.
        PapelDaFaixa(pesos: [0.10, 0.12, 0.18, 0.10, 0.10, 0.14, 0.20, 0.12,
                             0.10, 0.12, 0.18, 0.10, 0.12, 0.14, 0.22, 0.14],
                     batidasBase: 3.0, afinidadeSubBatida: 0.80, humanizacao: 0.85, limiarDeEsqueleto: 0.95),

        // LP — textura. Quase sempre só na cabeça do compasso.
        PapelDaFaixa(pesos: [0.35, 0.01, 0.02, 0.01, 0.02, 0.01, 0.03, 0.01,
                             0.06, 0.01, 0.02, 0.01, 0.03, 0.01, 0.05, 0.03],
                     batidasBase: 1.0, afinidadeSubBatida: 0.05, humanizacao: 0.40, limiarDeEsqueleto: 0.8),
    ]

    static func papel(_ faixa: Int) -> PapelDaFaixa {
        todos[min(max(faixa, 0), todos.count - 1)]
    }

    /// Um passo é "esqueleto" quando é uma das posições fortes do papel.
    /// EVOLUIR não encosta nessas — é o que faz o groove andar sem se perder.
    static func ehEsqueleto(faixa: Int, passo: Int) -> Bool {
        let p = papel(faixa)
        guard passo >= 0 && passo < p.pesos.count else { return false }
        return p.pesos[passo] >= p.limiarDeEsqueleto * p.pesoMaximo
    }
}

// MARK: - Gerador

enum GeradorDePadroes {

    private static var numeroDeFaixas: Int { Padrao.numeroDeFaixas }
    private static var numeroDePassos: Int { Padrao.numeroDePassos }

    // MARK: GERAR — mesmo caracter, outro padrão

    static func gerar(caracter c: Caracter, semente: UInt64) -> Padrao {
        var rnd = GeradorAleatorio(semente: semente)
        var padrao = Padrao()

        for faixa in 0..<numeroDeFaixas {
            let papel = PapeisDasFaixas.papel(faixa)
            let alvo = quantidadeAlvo(papel: papel, densidade: c.densidade)
            guard alvo > 0 else { continue }

            for passo in escolherPassos(papel: papel, quantidade: alvo,
                                        caos: c.caos, rnd: &rnd) {
                aplicarBatida(&padrao, faixa: faixa, passo: passo,
                              papel: papel, caracter: c, rnd: &rnd)
            }
        }

        evitarChoquesDeChimbal(&padrao)
        garantirAncora(&padrao, caracter: c, rnd: &rnd)
        return padrao
    }

    // MARK: EVOLUIR — o groove anda, o esqueleto fica

    static func evoluir(_ padrao: Padrao, caracter c: Caracter, semente: UInt64) -> Padrao {
        var rnd = GeradorAleatorio(semente: semente)
        var novo = padrao

        // A quantidade de mexidas sobe com EVOLUCAO. Em 0 ainda muda uma
        // coisa, senão o botão pareceria quebrado.
        let mexidas = max(1, Int((c.evolucao * 9).rounded()))

        for _ in 0..<mexidas {
            guard let faixa = escolherFaixaParaEvoluir(novo, rnd: &rnd) else { continue }
            let papel = PapeisDasFaixas.papel(faixa)

            let moveis = novo.batidasDaFaixa(faixa)
                .filter { !PapeisDasFaixas.ehEsqueleto(faixa: faixa, passo: $0) }
            let livres = (0..<numeroDePassos)
                .filter { !novo.ligado(faixa: faixa, passo: $0) }

            // Acrescentar e tirar não podem ter chance fixa. Com 22% de
            // acrescentar contra 16% de tirar, o passeio aleatório só subia:
            // evoluindo 200 vezes seguidas, um padrão de 26 batidas virava 80.
            // Comparar com o alvo da DENSIDADE faz a evolução orbitar a
            // densidade escolhida em vez de fugir dela.
            let alvoDaFaixa = quantidadeAlvo(papel: papel, densidade: c.densidade)
            let batidasAtuais = novo.batidasDaFaixa(faixa).count
            let chanceDeAcrescentar: Double
            if batidasAtuais < alvoDaFaixa {
                chanceDeAcrescentar = 0.74
            } else if batidasAtuais > alvoDaFaixa {
                chanceDeAcrescentar = 0.26
            } else {
                chanceDeAcrescentar = 0.5
            }

            let acao = rnd.real()
            switch acao {
            case ..<0.40:
                // Deslocar: a batida caminha um ou dois passos.
                guard let origem = rnd.umDe(moveis) else { break }
                // Algumas tentativas antes de desistir: com uma só, um destino
                // ocupado fazia a mexida virar nada, e EVOLUIR não respondia.
                var candidato: Int?
                for _ in 0..<4 {
                    let salto = rnd.sorteia(0.7) ? 1 : 2
                    let direcao = rnd.sorteia(0.5) ? salto : -salto
                    let alvo = ((origem + direcao) % numeroDePassos + numeroDePassos)
                        % numeroDePassos
                    if !novo.ligado(faixa: faixa, passo: alvo),
                       !PapeisDasFaixas.ehEsqueleto(faixa: faixa, passo: alvo) {
                        candidato = alvo
                        break
                    }
                }
                guard let destino = candidato else { break }
                let i = Padrao.indice(faixa: faixa, passo: origem)
                let velocidade = novo.velocidade[i]
                let sub = novo.subBatidas[i]
                novo.desligar(faixa: faixa, passo: origem)
                novo.ligar(faixa: faixa, passo: destino, velocidade: velocidade,
                           subBatidas: sub,
                           deslocamento: Float(deslocamentoDe(passo: destino, papel: papel,
                                                              caracter: c, rnd: &rnd)))

            case ..<0.78:
                if rnd.sorteia(chanceDeAcrescentar) {
                    // Acrescentar, preferindo onde o papel já pede.
                    guard let destino = escolherPassos(papel: papel, quantidade: 1,
                                                       caos: c.caos, rnd: &rnd,
                                                       apenas: livres).first else { break }
                    aplicarBatida(&novo, faixa: faixa, passo: destino,
                                  papel: papel, caracter: c, rnd: &rnd)
                } else {
                    // Tirar uma batida secundária.
                    guard let alvo = rnd.umDe(moveis) else { break }
                    novo.desligar(faixa: faixa, passo: alvo)
                }

            default:
                // Só mudar o peso ou a divisão de uma batida que já existe.
                guard let alvo = rnd.umDe(moveis.isEmpty
                                          ? novo.batidasDaFaixa(faixa) : moveis) else { break }
                let i = Padrao.indice(faixa: faixa, passo: alvo)
                if rnd.sorteia(0.5) {
                    novo.velocidade[i] = Float(min(max(
                        Double(novo.velocidade[i]) + rnd.real(-0.22, 0.22), 0.25), 1.0))
                } else {
                    novo.subBatidas[i] = Int32(sortearSubBatidas(
                        papel: papel, caracter: c, passo: alvo, rnd: &rnd))
                }
            }
        }

        evitarChoquesDeChimbal(&novo)
        garantirAncora(&novo, caracter: c, rnd: &rnd)

        // Rede de segurança: num padrão travado — track só com esqueleto e sem
        // passo livre — todas as mexidas podem cair em beco sem saída, e o
        // botão não faz nada. Media 3 em 400 antes disto. Mexer no peso de uma
        // batida existente é sempre possível e sempre audível.
        if novo == padrao, let faixa = escolherFaixaParaEvoluir(novo, rnd: &rnd),
           let passo = rnd.umDe(novo.batidasDaFaixa(faixa)) {
            let i = Padrao.indice(faixa: faixa, passo: passo)
            let atual = Double(novo.velocidade[i])
            // O sinal foge do limite: assim a mudança nunca é engolida pelo corte.
            let delta = atual > 0.6 ? -0.14 : 0.14
            novo.velocidade[i] = Float(min(max(atual + delta, 0.25), 1.0))
        }
        return novo
    }

    // MARK: ALEATORIO — caracter novo

    /// Devolve o caracter sorteado, o padrão e a escolha de sons por track.
    /// Trocar os sons faz parte do "caracter novo": o mesmo padrão com outro
    /// kit já é outro groove.
    static func aleatorio(semente: UInt64) -> (Caracter, Padrao, [Int]) {
        var rnd = GeradorAleatorio(semente: semente)
        var caracter = Caracter.sortear(&rnd)
        caracter.evolucao = rnd.real(0.20, 0.55)

        let sons = (0..<numeroDeFaixas).map { _ in rnd.inteiro(CatalogoDeSamples.sonsPorFaixa) }
        // Semente derivada: o padrão continua ligado à mesma semente de origem.
        let padrao = gerar(caracter: caracter, semente: semente &* 0x2545_F491_4F6C_DD1D &+ 1)
        return (caracter, padrao, sons)
    }

    // MARK: - Peças internas

    private static func quantidadeAlvo(papel: PapelDaFaixa, densidade: Double) -> Int {
        // Em densidade 0,5 a track fica na quantidade base; nos extremos vai a
        // ~35% e a ~165% dela.
        let fator = 0.35 + 1.3 * densidade
        let bruto = papel.batidasBase * fator
        return min(max(Int(bruto.rounded()), 0), numeroDePassos)
    }

    /// Sorteio proporcional ao peso, sem reposição (Efraimidis–Spirakis): a
    /// chave `u^(1/peso)` ordenada de forma decrescente dá exatamente isso, e
    /// numa passada só.
    private static func escolherPassos(papel: PapelDaFaixa, quantidade: Int,
                                       caos: Double, rnd: inout GeradorAleatorio,
                                       apenas: [Int]? = nil) -> [Int] {
        let candidatos = apenas ?? Array(0..<numeroDePassos)
        guard quantidade > 0, !candidatos.isEmpty else { return [] }

        var chaves: [(passo: Int, chave: Double)] = []
        chaves.reserveCapacity(candidatos.count)

        // O expoente é o que traduz CAOS. Em caos 0 vale `nitidez`, o que
        // separa bem o lugar natural do resto; em caos 1 vale 0, e aí todo
        // peso vira 1 e o sorteio fica uniforme.
        //
        // A nitidez precisa ser bem maior que 1. Este sorteio é proporcional
        // ao peso, e com os pesos crus a razão 1,00 : 0,12 do papel da caixa,
        // diluída entre quinze concorrentes, deixava a caixa fora do
        // contratempo em um terço dos sorteios — medido em Tools/testar_gerador.py.
        let nitidez = 2.6
        let expoente = nitidez * (1.0 - min(max(caos, 0), 1))

        for passo in candidatos {
            let bruto = passo < papel.pesos.count ? papel.pesos[passo] : 0.01
            let peso = pow(max(bruto, 0.01), expoente)
            let u = max(rnd.real(), 1e-12)
            chaves.append((passo, pow(u, 1.0 / peso)))
        }
        chaves.sort { $0.chave > $1.chave }
        return chaves.prefix(min(quantidade, candidatos.count)).map(\.passo)
    }

    private static func aplicarBatida(_ padrao: inout Padrao, faixa: Int, passo: Int,
                                      papel: PapelDaFaixa, caracter c: Caracter,
                                      rnd: inout GeradorAleatorio) {
        padrao.ligar(
            faixa: faixa, passo: passo,
            velocidade: Float(velocidadeDe(passo: passo, caracter: c, rnd: &rnd)),
            subBatidas: Int32(sortearSubBatidas(papel: papel, caracter: c,
                                                passo: passo, rnd: &rnd)),
            deslocamento: Float(deslocamentoDe(passo: passo, papel: papel,
                                               caracter: c, rnd: &rnd))
        )
    }

    /// Velocidade a partir da posição no compasso. ACENTO controla o quanto
    /// forte e fraco se separam; RND VEL espalha os valores em volta.
    private static func velocidadeDe(passo: Int, caracter c: Caracter,
                                     rnd: inout GeradorAleatorio) -> Double {
        let porPosicao = [1.00, 0.62, 0.78, 0.60]     // 1  e  &  a
        let base = porPosicao[passo % 4]
        let contraste = 0.35 + 0.65 * c.acento + c.modelo.contrasteExtra
        var v = 1.0 - (1.0 - base) * min(contraste, 1.0)
        v -= rnd.real() * c.randVel * 0.40
        return min(max(v, 0.22), 1.0)
    }

    private static func sortearSubBatidas(papel: PapelDaFaixa, caracter c: Caracter,
                                          passo: Int, rnd: inout GeradorAleatorio) -> Int {
        // Sub-batida cai melhor em posição fraca: numa forte ela atropela.
        let fraco = passo % 4 == 0 ? 0.35 : 1.0
        let probabilidade = c.subBatidas * papel.afinidadeSubBatida * 0.45 * fraco
        guard rnd.sorteia(probabilidade) else { return 1 }
        let sorte = rnd.real()
        if sorte < 0.60 { return 2 }
        if sorte < 0.88 { return 3 }
        return 4
    }

    private static func deslocamentoDe(passo: Int, papel: PapelDaFaixa,
                                       caracter c: Caracter,
                                       rnd: inout GeradorAleatorio) -> Double {
        let base = c.modelo.deslocamentoBase(passo: passo)
        let tremor = rnd.real(-1, 1) * c.drift * 0.09
            * papel.humanizacao * c.modelo.fatorDeDrift
        return min(max(base + tremor, -0.15), 0.15)
    }

    /// Chimbal aberto e fechado no mesmo passo é desperdício: um corta o
    /// outro, então o fechado nem chega a soar.
    ///
    /// Quem sai é o que NÃO é esqueleto. Desligar sempre o fechado parece
    /// natural — o aberto é mais chamativo —, mas isso apagava a colcheia
    /// forte do fechado quando o aberto caía por cima dela, e era assim que
    /// EVOLUIR conseguia comer o esqueleto (18 em 400, antes desta regra).
    private static func evitarChoquesDeChimbal(_ padrao: inout Padrao) {
        let ch = 4, oh = 5
        guard Padrao.numeroDeFaixas > oh else { return }
        for passo in 0..<numeroDePassos
        where padrao.ligado(faixa: ch, passo: passo) && padrao.ligado(faixa: oh, passo: passo) {
            let fechadoEhEsqueleto = PapeisDasFaixas.ehEsqueleto(faixa: ch, passo: passo)
            let abertoEhEsqueleto = PapeisDasFaixas.ehEsqueleto(faixa: oh, passo: passo)
            if fechadoEhEsqueleto && !abertoEhEsqueleto {
                padrao.desligar(faixa: oh, passo: passo)
            } else {
                // Empate ou aberto no lugar dele: o aberto fica.
                padrao.desligar(faixa: ch, passo: passo)
            }
        }
    }

    /// Sem nada no primeiro passo, o compasso perde o ponto de apoio e o
    /// ouvinte não acha onde é o "um". Se o sorteio deixou a cabeça vazia,
    /// põe o bumbo lá — a não ser em densidade muito baixa, onde o vazio é a
    /// intenção.
    private static func garantirAncora(_ padrao: inout Padrao, caracter c: Caracter,
                                       rnd: inout GeradorAleatorio) {
        guard c.densidade > 0.18 else { return }
        let cabecaOcupada = (0..<min(3, Padrao.numeroDeFaixas))
            .contains { padrao.ligado(faixa: $0, passo: 0) }
        guard !cabecaOcupada else { return }
        padrao.ligar(faixa: 0, passo: 0, velocidade: 1.0, subBatidas: 1,
                     deslocamento: Float(deslocamentoDe(passo: 0,
                                                        papel: PapeisDasFaixas.papel(0),
                                                        caracter: c, rnd: &rnd)))
    }

    /// Para evoluir, tracks com mais batidas têm mais chance de ser sorteadas
    /// — é onde há material para mexer.
    private static func escolherFaixaParaEvoluir(_ padrao: Padrao,
                                                 rnd: inout GeradorAleatorio) -> Int? {
        var pesos: [Double] = []
        var total = 0.0
        for faixa in 0..<numeroDeFaixas {
            let n = Double(padrao.batidasDaFaixa(faixa).count)
            let peso = n > 0 ? n : 0.35     // track vazia ainda pode receber algo
            pesos.append(peso)
            total += peso
        }
        guard total > 0 else { return nil }
        var alvo = rnd.real() * total
        for (faixa, peso) in pesos.enumerated() {
            alvo -= peso
            if alvo <= 0 { return faixa }
        }
        return numeroDeFaixas - 1
    }
}
