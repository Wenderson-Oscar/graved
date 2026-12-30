import Testing
@testable import Nucleo

/// Blocos de 0,1 s com uma amostra a cada 0,01 s: rápido e fácil de conferir.
private struct Roteiro {
    var s = Segmentador()
    var t = 0.0
    var acoes: [Segmentador.Acao] = []

    mutating func passar(_ segundos: Double, apps: [String] = [], voz: Bool = false) {
        for _ in 0..<Int((segundos * 10).rounded()) {
            let bloco = Bloco(inicio: t, taxa: 100, amostras: [Float](repeating: 0.1, count: 10))
            t = bloco.fim
            // O detector responde olhando 1,5 s para trás.
            acoes += s.receber(bloco, apps: apps, voz: voz ? max(0, t - 1.5)...t : nil)
        }
    }

    /// (início, fim, app, guardar) de cada gravação.
    var gravacoes: [(de: Double, ate: Double, app: String?, guardar: Bool)] {
        var lista: [(Double, Double, String?, Bool)] = []
        var aberta: (Double, String?)?
        for acao in acoes {
            switch acao {
            case let .abrir(inicio, app, _): aberta = (inicio, app)
            case let .fechar(ate, guardar):
                if let a = aberta { lista.append((a.0, ate, a.1, guardar)) }
                aberta = nil
            case .escrever: break
            }
        }
        return lista.map { (de: $0.0, ate: $0.1, app: $0.2, guardar: $0.3) }
    }
}

private func perto(_ a: Double, _ b: Double, _ folga: Double = 0.25) -> Bool { abs(a - b) <= folga }

@Test func silencioNaoGrava() {
    var r = Roteiro()
    r.passar(120)
    #expect(r.acoes.isEmpty)
}

@Test func vozSemAppGuardaOComecoECortaOSilencio() {
    var r = Roteiro()
    r.passar(10)
    r.passar(5, voz: true)
    r.passar(40)
    #expect(r.gravacoes.count == 1)
    let g = r.gravacoes[0]
    #expect(g.app == nil && g.guardar)
    #expect(g.de <= 8.6 && g.de >= 6) // guarda pelo menos 2 s antes da voz ouvida
    #expect(perto(g.ate, 17)) // 15 + 2
}

@Test func pausaCurtaNaConversaNaoDivide() {
    var r = Roteiro()
    r.passar(5, voz: true); r.passar(25); r.passar(5, voz: true); r.passar(40)
    #expect(r.gravacoes.count == 1)
}

@Test func appGravaMesmoSemVoz() {
    var r = Roteiro()
    r.passar(10)
    r.passar(60, apps: ["WhatsApp"])
    r.passar(20)
    #expect(r.gravacoes.count == 1)
    let g = r.gravacoes[0]
    #expect(g.app == "WhatsApp" && g.guardar)
    #expect(perto(g.de, 8) && perto(g.ate, 72))
}

@Test func appQueSoEncostouNoMicrofoneNaoFica() {
    var r = Roteiro()
    r.passar(10); r.passar(0.8, apps: ["Ajustes"]); r.passar(10)
    #expect(r.gravacoes.map(\.guardar) == [false])
    r = Roteiro()
    r.passar(10); r.passar(0.8, apps: ["Wispr Flow"], voz: true); r.passar(10)
    #expect(r.gravacoes.map(\.guardar) == [true]) // curto, mas com voz
}

@Test func ditadosSeguidosFicamJuntosESeparamDepoisDeCincoSegundos() {
    var r = Roteiro()
    r.passar(3, apps: ["Wispr Flow"], voz: true); r.passar(3); r.passar(3, apps: ["Wispr Flow"], voz: true); r.passar(6)
    r.passar(3, apps: ["Wispr Flow"], voz: true); r.passar(6)
    #expect(r.gravacoes.count == 2)
}

@Test func ligacaoNoMeioDaConversaViraOutraGravacaoSemBuraco() {
    var r = Roteiro()
    r.passar(20, voz: true)
    r.passar(30, apps: ["WhatsApp"], voz: true)
    r.passar(20, voz: true)
    r.passar(40)
    let g = r.gravacoes
    #expect(g.map(\.app) == [nil, "WhatsApp", nil])
    #expect(g.map(\.guardar) == [true, true, true])
    #expect(g[1].de <= g[0].ate + 0.11) // sem buraco na ida
    #expect(g[2].de <= g[1].ate + 0.11) // nem na volta
}

@Test func umAppNaoInterrompeOOutro() {
    var r = Roteiro()
    r.passar(10, apps: ["WhatsApp"]); r.passar(5, apps: ["Wispr Flow", "WhatsApp"]); r.passar(10, apps: ["WhatsApp"]); r.passar(10)
    #expect(r.gravacoes.map(\.app) == ["WhatsApp"])
}

@Test func soComAppIgnoraVozSolta() {
    var r = Roteiro()
    r.s.regras.soComApp = true
    r.passar(30, voz: true); r.passar(10, apps: ["Zoom"], voz: true); r.passar(30, voz: true)
    #expect(r.gravacoes.map(\.app) == ["Zoom"])
}

@Test func gravacaoLongaContinuaNoArquivoSeguinteSemPerderNada() {
    var r = Roteiro()
    r.s.regras.maximo = 60
    r.passar(150, apps: ["Zoom"])
    r.passar(10)
    let g = r.gravacoes
    #expect(g.count == 3)
    let emendas = [abs(g[0].ate - g[1].de), abs(g[1].ate - g[2].de)]
    #expect(emendas.max()! < 0.001)
    #expect(r.acoes.compactMap { if case let .abrir(_, _, continua) = $0 { continua } else { nil } } == [false, true, true]) // para as partes ficarem juntas
    // Todo bloco foi escrito uma vez só.
    let escritos = r.acoes.compactMap { if case let .escrever(b) = $0 { b.inicio } else { nil } }
    #expect(Set(escritos).count == escritos.count)
}

@Test func encerrarFechaNaHora() {
    var r = Roteiro()
    r.passar(20, apps: ["Zoom"])
    r.acoes += r.s.encerrar()
    #expect(r.gravacoes.count == 1 && !r.s.gravando)
    #expect(r.s.encerrar().isEmpty)
}
