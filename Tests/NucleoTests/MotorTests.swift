import Foundation
import Testing
@testable import Nucleo

/// O caminho inteiro, do som ao arquivo pronto, com voz de verdade (sintetizada) e relógio simulado.
@Suite struct MotorTests {
    let pasta: PastaDeTeste
    let fala: [Float]
    var segundosDeFala: Double { Double(fala.count) / 48_000 }
    init() throws { pasta = try PastaDeTeste(); fala = try Som.fala(taxa: 48_000).map { $0 * 0.1 } }
    private func sala(_ s: Double) -> [Float] { Som.ruido(s, taxa: 48_000) }

    @Test func conversaSemApp() throws {
        let m = MotorDeTeste(pasta.biblioteca)
        m.tocar(sala(10)); m.tocar(fala); m.tocar(sala(40))
        let g = m.resultado()
        #expect(g.count == 1)
        #expect(g[0].app == nil && ["Nearby.m4a", "Ambiente.m4a"].contains(where: g[0].url.lastPathComponent.hasSuffix))
        #expect(g[0].duracao > segundosDeFala + 2 && g[0].duracao < segundosDeFala + 8)
        // A fala está inteira lá dentro: começa depois da folga e termina antes do fim.
        let som = try Som.ler(g[0].url)
        #expect(Som.decibeis(som.dropFirst(48_000 * 3).prefix(48_000 * 3)) > -32)
        #expect(m.fases.first == .ouvindo && m.fases.last == .ouvindo)
    }

    @Test func salaVaziaNaoGrava() {
        let m = MotorDeTeste(pasta.biblioteca)
        m.tocar(sala(120))
        #expect(m.resultado().isEmpty)
    }

    @Test func falaNoMeioDoBarulho() {
        let m = MotorDeTeste(pasta.biblioteca)
        let barulho = Som.ruido(fala.count.quociente(48_000) + 1, taxa: 48_000, volume: 0.017) // -40 dB
        m.tocar(Som.ruido(30, taxa: 48_000, volume: 0.017))
        m.tocar(zip(fala, barulho).map(+))
        m.tocar(Som.ruido(40, taxa: 48_000, volume: 0.017))
        let g = m.resultado()
        #expect(g.count == 1 && g[0].duracao < segundosDeFala + 9)
    }

    @Test func ligacaoNoWhatsApp() {
        let m = MotorDeTeste(pasta.biblioteca)
        m.tocar(sala(10)); m.usar("WhatsApp"); m.tocar(sala(5)); m.tocar(fala); m.tocar(sala(20)); m.usar(); m.tocar(sala(10))
        let g = m.resultado()
        #expect(g.map(\.app) == ["WhatsApp"] && g[0].pacote == "teste.WhatsApp")
        #expect(abs(g[0].duracao - (2 + 5 + segundosDeFala + 20 + 2)) < 1)
        #expect(m.fases.contains { if case .gravando("WhatsApp", _, _) = $0 { true } else { false } })
    }

    @Test func ligacaoComMicrofoneMuitoBaixo() throws {
        let m = MotorDeTeste(pasta.biblioteca)
        m.usar("WhatsApp")
        m.tocar(fala.map { $0 * 0.02 }) // cerca de -75 dB
        m.usar(); m.tocar(Som.ruido(10, taxa: 48_000, volume: 0.00002))
        let g = m.resultado()
        #expect(g.count == 1)
        #expect(Som.decibeis(try Som.ler(g[0].url)) > -38)
    }

    @Test func soComApp() {
        let m = MotorDeTeste(pasta.biblioteca, soComApp: true)
        m.tocar(fala); m.usar("Wispr Flow"); m.tocar(fala); m.usar(); m.tocar(fala)
        #expect(m.resultado().map(\.app) == ["Wispr Flow"])
    }

    @Test func appFechadoNoMeioNaoPerdeAGravacao() throws {
        do {
            let m = MotorDeTeste(pasta.biblioteca)
            m.usar("Zoom"); m.tocar(fala); m.motor.esperar()
            #expect(m.salvas.isEmpty)
        } // some sem se despedir, como numa queda
        #expect(pasta.biblioteca.pendentes().count == 1)
        let depois = MotorDeTeste(pasta.biblioteca)
        depois.motor.recuperar()
        let g = depois.resultado()
        #expect(g.map(\.app) == ["Zoom"] && abs(g[0].duracao - segundosDeFala) < 0.3)
        #expect(pasta.biblioteca.pendentes().isEmpty)
        #expect(pasta.biblioteca.listar() == g)
    }

    @Test func repousoDoMacSeparaAsGravacoes() {
        let m = MotorDeTeste(pasta.biblioteca)
        m.tocar(fala); m.dormir(3600); m.tocar(fala); m.tocar(sala(40))
        let g = m.resultado()
        #expect(g.count == 2)
        #expect(g[1].inicio.timeIntervalSince(g[0].inicio) > 3500)
    }

    @Test func trocaDeMicrofoneNoMeio() throws {
        let m = MotorDeTeste(pasta.biblioteca)
        m.usar("Zoom"); m.tocar(fala); m.tocar(try Som.fala(taxa: 16_000), taxa: 16_000); m.usar(); m.tocar(Som.ruido(10, taxa: 16_000), taxa: 16_000)
        let g = m.resultado()
        #expect(g.count == 2 && g.allSatisfy { $0.app == "Zoom" })
        #expect(abs(g[0].duracao - segundosDeFala) < 0.3)
    }

    @Test func vozDoAltoFalanteNaoRegrava() {
        let m = MotorDeTeste(pasta.biblioteca)
        m.motor.ignorarVoz(true); m.tocar(fala); m.tocar(sala(5)); m.motor.ignorarVoz(false)
        #expect(m.resultado().isEmpty)
    }

    @Test func pausarSalvaORetomarComecaOutra() {
        let m = MotorDeTeste(pasta.biblioteca)
        m.usar("WhatsApp"); m.tocar(fala); m.motor.pausar()
        #expect(m.resultado().count == 1 && m.fases.last == .pausado)
    }

    /// Na troca rápida de usuário o Graved continua aberto, mas a conversa é de outra pessoa.
    @Test func comOutraContaNaFrenteNaoGrava() {
        let m = MotorDeTeste(pasta.biblioteca)
        m.motor.naFrente = { false }
        m.usar("WhatsApp"); m.tocar(fala)
        m.motor.ligar(); m.motor.usarSoComApp(true) // confere na hora, sem esperar a volta de 1 s
        #expect(m.resultado().count == 1 && m.fases.last == .esperandoApp)
        m.motor.pausar(); m.motor.esperar()
    }

    @Test func pastaApagadaNoFinderVoltaSozinha() throws {
        let m = MotorDeTeste(pasta.biblioteca)
        m.tocar(sala(5))
        try FileManager.default.removeItem(at: pasta.url)
        m.usar("WhatsApp"); m.tocar(fala); m.usar(); m.tocar(sala(8))
        #expect(m.resultado().count == 1)
    }

    /// Do microfone até a pasta certa, com uma gravação que passa do tamanho máximo de um arquivo.
    @Test func longaVaiInteiraParaAPastaQueRecebe() throws {
        let b = pasta.biblioteca
        try b.criarPasta("Reuniões"); try b.mudarMinimo(de: "Reuniões", para: 1)
        let m = MotorDeTeste(b)
        m.motor.naFila { $0.tamanhoMaximo(60) }
        m.usar("Zoom"); m.tocar(fala); m.tocar(sala(90 - segundosDeFala)); m.tocar(fala); m.usar(); m.tocar(sala(10)) // mais de 1 min e meio: dois arquivos
        m.usar("Wispr Flow"); m.tocar(fala); m.usar(); m.tocar(sala(10)) // um ditado, curto
        let g = m.resultado()
        #expect(g.map(\.app) == ["Zoom", "Zoom", "Wispr Flow"] && g.map(\.pasta) == ["Reuniões", "Reuniões", nil])
        #expect(g[0].duracao >= 60 && g[1].duracao < 60 && abs(g[1].inicio.timeIntervalSince(g[0].inicio) - g[0].duracao) < 0.2) // uma começa onde a outra acaba
        #expect(b.listar() == g.reversed())
    }

    @Test func encerrarEsperaSalvar() async {
        let m = MotorDeTeste(pasta.biblioteca)
        m.usar("WhatsApp"); m.tocar(fala)
        await withCheckedContinuation { pronto in m.motor.encerrar { pronto.resume() } }
        #expect(pasta.biblioteca.listar().count == 1 && pasta.biblioteca.pendentes().isEmpty)
    }
}

private extension Int {
    func quociente(_ divisor: Double) -> Double { Double(self) / divisor }
}
