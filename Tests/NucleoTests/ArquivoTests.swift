import AVFoundation
import Foundation
import Testing
@testable import Nucleo

private func rascunho(_ som: [Float], taxa: Double, em b: Biblioteca, app: String? = "WhatsApp", inicio: Date = Date(timeIntervalSince1970: 1_798_560_000)) throws -> URL {
    let r = try Rascunho(em: b.rascunhos, ficha: Ficha(inicio: inicio, taxa: taxa, app: app, pacote: "net.whatsapp.WhatsApp"))
    for i in stride(from: 0, to: som.count, by: 4096) { try r.escrever(Array(som[i..<min(som.count, i + 4096)])) }
    try r.fechar(manter: .greatestFiniteMagnitude / 1e300)
    return r.url
}

@Test(arguments: [8_000.0, 11_025, 12_000, 16_000, 22_050, 24_000, 32_000, 44_100, 48_000])
func salvaEmQualquerTaxa(taxa: Double) throws {
    let pasta = try PastaDeTeste()
    let fala = try Som.fala(taxa: taxa)
    let url = try rascunho(fala, taxa: taxa, em: pasta.biblioteca)
    let g = try #require(try Finalizador.salvar(url, em: pasta.biblioteca))
    let volta = try Som.ler(g.url)
    #expect(abs(Double(volta.count) / taxa - g.duracao) < 0.15)
    #expect(Som.decibeis(volta) > -32)
    #expect(try AVAudioPlayer(contentsOf: g.url).duration > 3)
    #expect(g.onda.count > 50 && g.onda.max()! > 50)
    #expect(!FileManager.default.fileExists(atPath: url.path)) // o rascunho sai
    #expect(try FileManager.default.contentsOfDirectory(atPath: pasta.biblioteca.rascunhos.path).isEmpty)
}

@Test(arguments: [Float(1), 0.1, 0.01, 0.002])
func falaBaixaFicaAudivel(escala: Float) throws {
    let pasta = try PastaDeTeste()
    let fala = try Som.fala(taxa: 48_000).map { $0 * escala }
    let g = try #require(try Finalizador.salvar(rascunho(fala, taxa: 48_000, em: pasta.biblioteca), em: pasta.biblioteca))
    let volta = try Som.ler(g.url)
    #expect(Som.decibeis(volta) > -36 && Som.decibeis(volta) < -12)
    #expect(volta.map(abs).max()! <= 1.05)
}

@Test func somAltoNoMeioDoBaixoNaoEstoura() throws {
    // Ligação deixa o microfone 40 dB mais baixo; quando ela acaba, ele volta ao normal.
    let fala = try Som.fala(taxa: 48_000)
    let som = fala.map { $0 * 0.01 } + fala.map { $0 * 0.01 } + fala
    let medidas = som.withUnsafeBufferPointer { Finalizador.medir($0, quadros: 2400) }
    let ganhos = Finalizador.volume(medidas)
    #expect(ganhos.max()! > 20)
    for (m, g) in zip(medidas, ganhos) where g > 1 { #expect(m.pico * g <= 0.86) }
}

@Test func silencioAbsolutoECurtoDemaisNaoViramArquivo() throws {
    let pasta = try PastaDeTeste()
    #expect(try Finalizador.salvar(rascunho([Float](repeating: 0, count: 480_000), taxa: 48_000, em: pasta.biblioteca), em: pasta.biblioteca) == nil)
    #expect(try Finalizador.salvar(rascunho(Som.tom(0.5, taxa: 48_000, volume: 0.3), taxa: 48_000, em: pasta.biblioteca), em: pasta.biblioteca) == nil)
    #expect(pasta.biblioteca.pendentes().isEmpty && pasta.biblioteca.listar().isEmpty)
}

@Test func nomePastaDataEFicha() throws {
    let pasta = try PastaDeTeste()
    let inicio = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 14, minute: 32, second: 5))!
    let g = try #require(try Finalizador.salvar(rascunho(Som.tom(3, taxa: 48_000, volume: 0.1), taxa: 48_000, em: pasta.biblioteca, inicio: inicio), em: pasta.biblioteca))
    #expect(g.url.path.hasSuffix("/2026-12-29/14h32m05 WhatsApp.m4a"))
    #expect(g.inicio == inicio && g.app == "WhatsApp" && g.pacote == "net.whatsapp.WhatsApp")
    let datas = try FileManager.default.attributesOfItem(atPath: g.url.path)
    #expect(abs((datas[.creationDate] as! Date).timeIntervalSince(inicio)) < 1)
    #expect(try FileManager.default.attributesOfItem(atPath: pasta.url.path)[.posixPermissions] as? Int == 0o700)

    // Outra gravação no mesmo segundo não apaga a primeira.
    let outra = try #require(try Finalizador.salvar(rascunho(Som.tom(3, taxa: 48_000, volume: 0.1), taxa: 48_000, em: pasta.biblioteca, inicio: inicio.addingTimeInterval(0.4)), em: pasta.biblioteca))
    #expect(outra.url.lastPathComponent == "14h32m05 WhatsApp 2.m4a")
    #expect(pasta.biblioteca.listar().count == 2)

    // Arquivo que perdeu a ficha continua aparecendo certo.
    #expect(removexattr(g.url.path, "gravador.ficha", 0) == 0)
    let lida = try #require(pasta.biblioteca.ler(g.url))
    #expect(lida.app == "WhatsApp" && lida.inicio == inicio && abs(lida.duracao - 3) < 0.15)
}

/// Quem perdeu a ficha continua sem app, gravado em um idioma ou no outro.
@Test func semAppNosDoisIdiomas() throws {
    let pasta = try PastaDeTeste()
    let g = try #require(try Finalizador.salvar(rascunho(Som.tom(2, taxa: 48_000, volume: 0.1), taxa: 48_000, em: pasta.biblioteca, app: nil), em: pasta.biblioteca))
    #expect(g.app == nil)
    for (nome, app) in [("Nearby", nil), ("Ambiente", nil), ("Zoom", "Zoom")] {
        let copia = g.url.deletingLastPathComponent().appendingPathComponent("23h59m59 \(nome).m4a")
        try FileManager.default.copyItem(at: g.url, to: copia)
        #expect(removexattr(copia.path, "gravador.ficha", 0) == 0)
        let lida = try #require(pasta.biblioteca.ler(copia))
        #expect(lida.app == app, "\(nome)")
    }
}

@Test func arquivoDeForaComFichaAbsurda() throws {
    let pasta = try PastaDeTeste()
    let g = try #require(try Finalizador.salvar(rascunho(Som.tom(2, taxa: 48_000, volume: 0.1), taxa: 48_000, em: pasta.biblioteca), em: pasta.biblioteca))
    for (duracao, taxa) in [(1e300, 48_000), (-1e300, 48_000), (-1, 48_000), (2, 0), (2, -48_000), (2, 1e300)] {
        try Ficha(inicio: g.inicio, taxa: taxa, app: "Falso", pacote: nil, duracao: duracao).gravar(em: g.url)
        let lida = try #require(pasta.biblioteca.ler(g.url)) // vale o que está no áudio, não o que a ficha diz
        #expect(lida.app == "WhatsApp" && abs(lida.duracao - 2) < 0.15, "duração \(duracao), taxa \(taxa)")
    }
    try Ficha(inicio: g.inicio, taxa: 48_000, app: "../\u{202E}Zo\nom", pacote: nil, duracao: 2).gravar(em: g.url)
    #expect(pasta.biblioteca.ler(g.url)?.app == "..Zoom")
}

/// A pasta é da pessoa e aceita qualquer coisa: um arquivo com defeito não pode derrubar nem travar o app.
@Test func arquivoComDefeitoNaoAtrapalhaALista() throws {
    let pasta = try PastaDeTeste()
    let g = try #require(try Finalizador.salvar(rascunho(Som.tom(2, taxa: 48_000, volume: 0.1), taxa: 48_000, em: pasta.biblioteca), em: pasta.biblioteca))
    // Um .wav comum, mas que diz ter zero amostras por segundo: duraria para sempre.
    var infinito = Data("RIFF".utf8)
    infinito += [100, 0, 0, 0]
    infinito += "WAVEfmt ".utf8
    infinito += [16, 0, 0, 0, 1, 0, 1, 0] + [0, 0, 0, 0, 0, 0, 0, 0] + [2, 0, 16, 0] // os zeros do meio são a taxa
    infinito += "data".utf8
    infinito += [64, 0, 0, 0] + [UInt8](repeating: 0, count: 64)
    try infinito.write(to: pasta.url.appendingPathComponent("infinito.m4a"))
    // Um canal entre programas: ler dele espera até alguém escrever do outro lado.
    let canal = pasta.url.appendingPathComponent("canal.m4a").path
    #expect(mkfifo(canal, 0o600) == 0)
    DispatchQueue.global().asyncAfter(deadline: .now() + 5) { close(open(canal, O_WRONLY | O_NONBLOCK)) } // solta quem ficou preso
    var lista: [Gravacao] = []
    let tempo = ContinuousClock().measure { lista = pasta.biblioteca.listar() }
    #expect(lista == [g] && tempo < .seconds(4))
}

/// Quem dividiu a pasta Música com outra conta do Mac não divide as gravações sem saber.
@Test func pastaNovaNasceFechadaParaOutrasContas() throws {
    let musica = FileManager.default.temporaryDirectory.appendingPathComponent("graved-teste-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: musica, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: musica) }
    func dividir(_ url: URL) throws {
        let chmod = try Process.run(URL(fileURLWithPath: "/bin/chmod"), arguments: ["+a", "everyone allow list,search,read,file_inherit,directory_inherit", url.path])
        chmod.waitUntilExit()
        #expect(chmod.terminationStatus == 0)
    }
    func dividida(_ url: URL) -> Bool {
        guard let lista = acl_get_file(url.path, ACL_TYPE_EXTENDED) else { return false }
        acl_free(UnsafeMutableRawPointer(lista))
        return true
    }
    try dividir(musica)
    let b = Biblioteca(raiz: musica.appendingPathComponent("Graved"))
    try b.preparar()
    #expect(!dividida(b.raiz) && !dividida(b.rascunhos))
    #expect(try FileManager.default.attributesOfItem(atPath: b.raiz.path)[.posixPermissions] as? Int == 0o700)
    // Já se a própria pessoa dividir a pasta das gravações, vale o que ela fez.
    try dividir(b.raiz)
    try b.preparar()
    #expect(dividida(b.raiz))
}

@Test func apagarEDesfazer() throws {
    let pasta = try PastaDeTeste()
    let g = try #require(try Finalizador.salvar(rascunho(Som.tom(2, taxa: 48_000, volume: 0.1), taxa: 48_000, em: pasta.biblioteca), em: pasta.biblioteca))
    let lixeira = try pasta.biblioteca.apagar(g.url)
    #expect(pasta.biblioteca.listar().isEmpty)
    try pasta.biblioteca.levar(lixeira, para: g.url)
    #expect(pasta.biblioteca.listar() == [g])
}

@Test func umaHoraDeSomSalvaRapido() throws {
    let pasta = try PastaDeTeste()
    let r = try Rascunho(em: pasta.biblioteca.rascunhos, ficha: Ficha(inicio: Date(), taxa: 48_000, app: "Zoom", pacote: nil))
    let minuto = Array(repeating: try Som.fala(taxa: 48_000), count: 10).flatMap { $0 }.prefix(48_000 * 60)
    for _ in 0..<60 { try r.escrever(Array(minuto)) }
    try r.fechar(manter: 1e9)
    let relogio = ContinuousClock()
    var g: Gravacao?
    let tempo = try relogio.measure { g = try Finalizador.salvar(r.url, em: pasta.biblioteca) }
    let gravacao = try #require(g)
    print("1 h de som: \(tempo) para salvar, \(gravacao.bytes / 1_000_000) MB, \(Int(gravacao.duracao)) s")
    #expect(gravacao.duracao > 3000 && gravacao.bytes < 40_000_000)
}
