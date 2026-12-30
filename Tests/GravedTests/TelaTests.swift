import AppKit
import SwiftUI
import Testing
@testable import Graved
@testable import Nucleo

/// Desenha a janela de verdade, fora da tela, e guarda as fotos em .build/fotos para conferir a olho.
@MainActor @Suite(.serialized, .sozinho) struct TelaTests {
    let pasta = FileManager.default.temporaryDirectory.appendingPathComponent("graved-tela-\(UUID().uuidString)")
    static let fotos = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(".build/fotos")

    static let whats = ("WhatsApp", "net.whatsapp.WhatsApp"), wispr = ("Wispr Flow", "com.electron.wispr-flow")
    static let face = ("FaceTime", "com.apple.FaceTime"), chrome = ("Google Chrome", "com.google.Chrome")

    /// Um áudio de verdade (tom com pausas), para o tocador ter o que abrir.
    func arquivo(_ segundos: Double, app: (String, String)?, inicio: Date) throws -> Gravacao {
        let biblioteca = Biblioteca(raiz: pasta)
        try biblioteca.preparar()
        let r = try Rascunho(em: biblioteca.rascunhos, ficha: Ficha(inicio: inicio, taxa: 16_000, app: app?.0, pacote: app?.1))
        try r.escrever((0..<Int(segundos * 16_000)).map { i in
            let t = Double(i) / 16_000
            let ritmo = max(0, sin(t * 2.3) * 0.6 + sin(t * 7.1) * 0.5) * (sin(t * 0.35) > -0.5 ? 1 : 0.02)
            return Float(ritmo * 0.2 * sin(t * 2 * .pi * 180))
        })
        try r.fechar(manter: 1e9)
        return try #require(try Finalizador.salvar(r.url, em: biblioteca))
    }

    func exemplos() throws -> [Gravacao] {
        let calendario = Calendar.current
        let hoje = calendario.startOfDay(for: Date())
        func em(_ dias: Int, _ h: Int, _ m: Int) -> Date { calendario.date(byAdding: .minute, value: h * 60 + m, to: calendario.date(byAdding: .day, value: -dias, to: hoje)!)! }
        func falsa(_ app: (String, String)?, _ data: Date, _ duracao: Double) -> Gravacao {
            Gravacao(url: pasta.appendingPathComponent("\(data.timeIntervalSince1970).m4a"), app: app?.0, pacote: app?.1, inicio: data, duracao: duracao, onda: [], bytes: Int(duracao * 8000))
        }
        return [
            try arquivo(95, app: Self.whats, inicio: em(0, 14, 32)),
            falsa(Self.wispr, em(0, 14, 10), 38), falsa(Self.wispr, em(0, 11, 47), 64), falsa(nil, em(0, 11, 5), 754), falsa(Self.chrome, em(0, 9, 0), 3725),
            falsa(Self.whats, em(1, 21, 14), 1262), falsa(Self.wispr, em(1, 17, 3), 12), falsa(nil, em(1, 16, 20), 95),
            falsa(Self.face, em(4, 20, 2), 2470), falsa(Self.wispr, em(4, 10, 41), 27),
        ]
    }

    func foto(_ nome: String, _ modelo: Modelo, escuro: Bool = false, tamanho: NSSize = NSSize(width: 760, height: 680), antes: () -> Void = {}) throws {
        _ = NSApplication.shared
        // Com as cores de quando a janela está em uso.
        let sim: @convention(block) (NSWindow) -> Bool = { _ in true }
        try fingindo(NSWindow.self, ["isKeyWindow", "isMainWindow", "hasKeyAppearance", "hasMainAppearance"], sim) {
            let janela = Janela.criar(modelo, delegado: nil)
            defer { janela.close() }
            janela.appearance = NSAppearance(named: escuro ? .darkAqua : .aqua)
            janela.setContentSize(tamanho)
            janela.setFrameOrigin(NSPoint(x: -5000, y: -5000))
            janela.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            antes()
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            try Self.guardar(janela.attachedSheet ?? janela, "\(nome)-\(Idioma.atual.rawValue)")
        }
    }

    /// A janela como o macOS a mostra, com sombra e o vidro da barra lateral. Um app pode fotografar as próprias janelas sem permissão.
    static func guardar(_ janela: NSWindow, _ nome: String) throws {
        typealias Foto = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        let funcao = try #require(dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"))
        let soEsta: UInt32 = 1 << 3
        let foto = try #require(unsafeBitCast(funcao, to: Foto.self)(.null, soEsta, UInt32(janela.windowNumber), 0)).takeRetainedValue()
        // Em sRGB: do jeito que vem, a foto carrega o perfil do monitor, com modelo e número de série.
        let imagem = try #require(NSBitmapImageRep(cgImage: foto).converting(to: .sRGB, renderingIntent: .default))
        try FileManager.default.createDirectory(at: fotos, withIntermediateDirectories: true)
        try #require(imagem.representation(using: .png, properties: [:])).write(to: fotos.appendingPathComponent(nome + ".png"))
    }

    @Test(arguments: Idioma.allCases) func fotosDaJanela(idioma: Idioma) throws {
        defer { try? FileManager.default.removeItem(at: pasta) }
        falar(idioma)
        let biblioteca = Biblioteca(raiz: pasta)
        let lista = try exemplos()
        for escuro in [false, true] {
            let sufixo = escuro ? "escuro" : "claro"
            let gravando = Modelo(biblioteca: biblioteca, fase: .gravando(app: "WhatsApp", pacote: Self.whats.1, desde: Date().addingTimeInterval(-133)), gravacoes: lista)
            try foto("gravando-\(sufixo)", gravando, escuro: escuro) {
                gravando.selecao = [lista[0].id]
                gravando.tocador.irPara(31)
            }
        }
        try foto("vazio-claro", Modelo(biblioteca: biblioteca, fase: .esperandoApp, gravacoes: []))
        try foto("pedindo-escuro", Modelo(biblioteca: biblioteca, fase: .pedindoPermissao, gravacoes: []), escuro: true)
        try foto("sem-permissao-claro", Modelo(biblioteca: biblioteca, fase: .semPermissao, gravacoes: []))
        try foto("pausado-escuro-pequeno", Modelo(biblioteca: biblioteca, fase: .pausado, gravacoes: lista), escuro: true, tamanho: NSSize(width: 688, height: 480))
        let salvando = Modelo(biblioteca: biblioteca, fase: .ouvindo, gravacoes: lista, salvando: 1)
        try foto("apagada-claro", salvando) { salvando.selecao = [lista[0].id]; salvando.apagar([lista[0].id]) }
        #expect(salvando.gravacoes.count == lista.count - 1)
        #expect(salvando.selecao == [lista[1].id]) // a vizinha
        salvando.desfazer()
        #expect(salvando.gravacoes == lista)
        #expect(salvando.selecao == [lista[0].id])
    }

    /// As pastas das fotos, com o nome que a pessoa daria no idioma dela.
    var trabalho: String { t("Work", "Trabalho") }
    var reunioes: String { t("Work/Meetings", "Trabalho/Reuniões") }
    var clientes: String { t("Work/Clients", "Trabalho/Clientes") }
    var familia: String { t("Family", "Família") }
    var ligacoes: String { t("Calls 12:29", "Ligações 29:12") }

    /// As mesmas gravações, com algumas já guardadas.
    func comPastas() throws -> (biblioteca: Biblioteca, gravacoes: [Gravacao]) {
        let biblioteca = Biblioteca(raiz: pasta), padaria = clientes + t("/Sun Bakery", "/Padaria Sol")
        for id in [padaria, reunioes, familia, ligacoes] { try biblioteca.criarPasta(id) }
        try biblioteca.mudarMinimo(de: reunioes, para: 30) // as longas já chegam arrumadas
        let donas = [1: trabalho, 2: padaria, 4: reunioes, 5: familia, 8: familia]
        return (biblioteca, try exemplos().enumerated().map { i, g in g.em(g.url, pasta: donas[i]) })
    }

    @Test(arguments: Idioma.allCases) func fotosDasPastas(idioma: Idioma) throws {
        defer { try? FileManager.default.removeItem(at: pasta) }
        falar(idioma)
        let (biblioteca, lista) = try comPastas()
        for escuro in [false, true] {
            // A do README: o app como vem instalado, que só grava quando um app usa o microfone.
            let soApps = lista.map { g in
                g.app != nil ? g : Gravacao(url: g.url, app: Self.face.0, pacote: Self.face.1, inicio: g.inicio, duracao: g.duracao, onda: g.onda, bytes: g.bytes, pasta: g.pasta)
            }
            let m = Modelo(biblioteca: biblioteca, fase: .esperandoApp, gravacoes: soApps)
            m.selecao = [lista[0].id]
            try foto("readme-\(escuro ? "escuro" : "claro")", m, escuro: escuro) { m.tocador.irPara(31) }
            m.lugar = .pasta(familia)
            try foto("pastas-familia-\(escuro ? "escuro" : "claro")", m, escuro: escuro)
        }
        let m = Modelo(biblioteca: biblioteca, fase: .gravando(app: "WhatsApp", pacote: Self.whats.1, desde: Date().addingTimeInterval(-133)), gravacoes: lista)
        m.lugar = .pasta(ligacoes)
        try foto("pasta-vazia-pequena", m, tamanho: NSSize(width: 688, height: 480))
        m.lugar = .pasta(clientes)
        try foto("pasta-so-com-subpastas", m, escuro: true)
        try foto("nome-novo", m, escuro: true) { m.pedidoDePasta = .init(mae: trabalho, levando: Set(lista.prefix(3).map(\.id))) }
        m.pedidoDePasta = nil
        try foto("apagar-pasta", m) { m.pedirParaApagar(pasta: trabalho) }
    }

    /// A pasta que recebe sozinha, as janelinhas dela e a velocidade. O claro em um idioma e o escuro no outro.
    @Test(arguments: Idioma.allCases) func fotosDoQueRecebe(idioma: Idioma) throws {
        defer { try? FileManager.default.removeItem(at: pasta) }
        falar(idioma)
        let escuro = idioma == .portugues, (biblioteca, exemplos) = try comPastas(), real = exemplos[0]
        // Com mais de 1 hora, o relógio do tocador ocupa o máximo. E numa pasta que recebe só até outra pedir mais.
        let longa = Gravacao(url: real.url, app: real.app, pacote: real.pacote, inicio: real.inicio, duracao: 3725, onda: real.onda, bytes: real.bytes, pasta: familia)
        try biblioteca.mudarMinimo(de: familia, para: 5)
        let m = Modelo(biblioteca: biblioteca, fase: .esperandoApp, gravacoes: [longa] + exemplos.dropFirst())
        m.lugar = .pasta(familia)
        m.selecao = [longa.id]
        try foto("recebe", m, escuro: escuro, tamanho: NSSize(width: 688, height: 480)) { m.tocador.velocidade = 1.5; m.tocador.irPara(31) }
        try foto("recebe-pasta-nova", m, escuro: escuro) { m.pedidoDePasta = .init() }
        m.pedidoDePasta = nil
        try foto("recebe-alterar", m, escuro: escuro) { m.pedidoDePasta = .init(receber: m.todasAsPastas.first { $0.id == familia }) }
    }

    @Test func teclasDaJanela() async throws {
        defer { try? FileManager.default.removeItem(at: pasta) }
        let m = Modelo(biblioteca: Biblioteca(raiz: pasta), fase: .ouvindo, gravacoes: [])
        let agora = Date()
        let duas = try [arquivo(40, app: Self.whats, inicio: agora.addingTimeInterval(-100)), arquivo(40, app: Self.face, inicio: agora.addingTimeInterval(-900))]
        let t = JanelaDeTeste(m)
        defer { t.janela.close() }
        m.recarregar()
        try await t.ate("já abre com a mais nova pronta") { m.gravacoes == duas && m.selecao == [duas[0].id] }
        try await t.ate("o teclado já vale na lista, sem clicar antes") { t.lista != nil && t.janela.firstResponder === t.lista }

        // Outra gravação fica pronta: entra na lista sem tocar nada nem mudar a escolhida.
        let nova = try arquivo(3, app: nil, inicio: agora.addingTimeInterval(-10))
        m.receber(.salva(nova))
        try await t.esperar()
        #expect(m.gravacoes == [nova] + duas && m.selecao == [duas[0].id] && !m.tocador.tocando && m.tocador.posicao == 0)
        try FileManager.default.removeItem(at: nova.url)
        m.recarregar()
        try await t.ate("sumiu") { m.gravacoes == duas }

        try await t.espaco()
        #expect(m.tocador.tocando && m.tocador.posicao > 0.1)
        try await t.direita()
        #expect(m.tocador.posicao > 15)
        try await t.esquerda()
        #expect(m.tocador.posicao < 5)
        try await t.paraBaixo()
        #expect(m.tocador.gravacao == duas[1] && m.tocador.tocando) // continua ouvindo na próxima
        try await t.espaco()
        #expect(!m.tocador.tocando)
        try await t.apagar()
        #expect(m.gravacoes == [duas[0]] && m.selecao == [duas[0].id])
        m.desfazer()
        #expect(m.gravacoes == duas && FileManager.default.fileExists(atPath: duas[1].url.path))
    }

    /// Fechar a janela no meio de uma gravação para o som no mesmo ponto, e abrir de novo não volta a tocar sozinho.
    @Test func fecharAJanelaParaOSom() async throws {
        defer { try? FileManager.default.removeItem(at: pasta) }
        let m = Modelo(biblioteca: Biblioteca(raiz: pasta), fase: .ouvindo, gravacoes: [])
        m.tocador.mudo = true
        let g = try arquivo(40, app: Self.whats, inicio: Date().addingTimeInterval(-100))
        m.receber(.salva(g))
        var avisos: [Bool] = []
        m.tocador.aoTocar = { avisos.append($0) }
        let delegado = Delegado(modelo: m), janela = Janela.criar(m, delegado: delegado)
        janela.setFrameOrigin(NSPoint(x: -5000, y: -5000))
        janela.orderFrontRegardless()
        m.ouvir(g)
        try await ate("tocando") { m.tocador.tocando && m.tocador.posicao > 0.1 }

        janela.performClose(nil) // o mesmo que o botão vermelho e o ⌘W
        #expect(!janela.isVisible && !m.tocador.tocando)
        let parou = m.tocador.posicao
        try await Task.sleep(for: .milliseconds(300))
        #expect(m.tocador.posicao == parou && m.tocador.gravacao == g)
        #expect(avisos == [true, false]) // o motor fica sabendo e volta a ouvir a sala
        janela.orderFrontRegardless()
        try await Task.sleep(for: .milliseconds(200))
        #expect(!m.tocador.tocando)
        janela.close()
    }

    /// Recuperar gravações com a janela abrindo: a leitura da pasta e o aviso de "salva" se cruzam.
    @Test func gravacaoSalvaDuranteALeituraApareceUmaVez() async throws {
        defer { try? FileManager.default.removeItem(at: pasta) }
        let m = Modelo(biblioteca: Biblioteca(raiz: pasta), fase: .ouvindo, gravacoes: [])
        let agora = Date()
        func conferir(_ esperadas: [Gravacao], _ caso: Comment) async throws {
            try await ate(caso) { !m.lendo }
            #expect(m.gravacoes == esperadas, caso)
            #expect(m.dias.flatMap(\.gravacoes) == esperadas, caso)
        }
        let a = try arquivo(3, app: Self.whats, inicio: agora.addingTimeInterval(-300))
        m.recarregar()
        m.receber(.salva(a)) // durante a leitura
        try await conferir([a], "durante a leitura")
        m.receber(.salva(a)) // depois de uma leitura que já trouxe o arquivo
        try await conferir([a], "depois da leitura")
        let b = try arquivo(3, app: Self.wispr, inicio: agora.addingTimeInterval(-200))
        m.receber(.salva(b))
        try await conferir([b, a], "sem leitura nenhuma")
        m.recarregar()
        m.apagar([b.id]) // apagar durante a leitura não pode trazer de volta
        try await conferir([a], "apagada durante a leitura")
        m.recarregar()
        m.desfazer()
        try await conferir([b, a], "desfeita durante a leitura")
    }

    /// Em qualquer pasta, com nomes compridos e nos extremos de largura: todos os botões do topo à vista, nada cortado
    /// nas bordas, as pastas sempre no lugar e a barra do topo com a mesma altura (a lista não pula).
    @Test(arguments: Idioma.allCases) func nadaSaiDoLugarAoMudarDeTamanho(idioma: Idioma) async throws {
        defer { try? FileManager.default.removeItem(at: pasta) }
        falar(idioma)
        let longa = "Reuniões de acompanhamento do projeto novo com a equipe toda", teams = "Microsoft Teams (trabalho ou escola)"
        let (biblioteca, exemplos) = try comPastas()
        try biblioteca.criarPasta(longa)
        let lista = exemplos.enumerated().map { i, g in
            i != 1 ? g : Gravacao(url: g.url, app: teams, pacote: nil, inicio: g.inicio, duracao: g.duracao, onda: g.onda, bytes: g.bytes, pasta: longa)
        }
        let casos: [(gravacoes: [Gravacao], lugar: Modelo.Lugar, filtro: Modelo.Filtro)] = [
            ([], .todas, .tudo), (lista.filter { $0.app == nil }, .todas, .tudo), (lista, .todas, .tudo), (lista, .pasta(clientes), .tudo), (lista, .pasta(longa), .app(teams)),
        ]
        var alturas: Set<Double> = []
        for caso in casos {
            let m = Modelo(biblioteca: biblioteca, fase: .ouvindo, gravacoes: caso.gravacoes)
            m.lugar = caso.lugar
            m.filtro = caso.filtro
            let t = JanelaDeTeste(m), divisao = try #require(JanelaDeTeste.vistas(t.janela.contentView, NSSplitView.self).first)
            defer { t.janela.close() }
            func conferir(_ passo: String, pastas: ClosedRange<Double>) async throws {
                try await t.esperar(0.25)
                let quando: Comment = "\(passo), em \(caso.lugar)", largura = t.janela.frame.width
                let botoes = t.janela.toolbar?.items.compactMap(\.view) ?? []
                #expect(botoes.count == 2 && botoes.allSatisfy { $0.window != nil && $0.convert($0.bounds, to: nil).maxX <= largura }, quando)
                let barra = t.pastas.convert(t.pastas.bounds, to: nil)
                #expect(barra.minX == 8 && pastas.contains(barra.width), quando)
                if let lista = t.lista { #expect(lista.convert(lista.bounds, to: nil).maxX == largura, quando) }
                alturas.insert(t.janela.frame.height - t.janela.contentLayoutRect.height)
            }
            func estreitar() { t.janela.setContentSize(t.janela.contentMinSize) }
            try await conferir("ao abrir", pastas: 210...210)
            estreitar()
            try await conferir("janela no mínimo", pastas: 210...210)
            divisao.setPosition(900, ofDividerAt: 0)
            try await t.esperar(0.1)
            estreitar()
            try await conferir("pastas no máximo", pastas: 320...320)
            divisao.setPosition(0, ofDividerAt: 0)
            try await t.esperar(0.1)
            estreitar()
            try await conferir("pastas no mínimo", pastas: 170...170)
            if caso.lugar == .pasta(longa) { try Self.guardar(t.janela, "menor-tamanho-\(idioma.rawValue)") }
            t.janela.setContentSize(NSSize(width: 1100, height: 700))
            try await conferir("janela grande", pastas: 170...170)
        }
        #expect(alturas.count == 1, "alturas: \(alturas)")
    }

    @Test func filtroPorApp() throws {
        defer { try? FileManager.default.removeItem(at: pasta) }
        let m = Modelo(biblioteca: Biblioteca(raiz: pasta), fase: .ouvindo, gravacoes: try exemplos())
        #expect(m.apps.first == "Wispr Flow" && m.apps.contains(nil))
        #expect(m.dias.map(\.gravacoes.count) == [5, 3, 2])
        m.filtro = .app("WhatsApp")
        #expect(m.dias.map(\.gravacoes.count) == [1, 1])
    }

    /// Um áudio com defeito, mesmo com a ficha do Graved, só avisa que não abriu. A posição dele não é um número, e mostrá-la derrubaria o app.
    @Test func arquivoComDefeitoSoAvisa() throws {
        defer { try? FileManager.default.removeItem(at: pasta) }
        let g = try arquivo(2, app: Self.whats, inicio: Date())
        // Um .wav comum, mas que diz ter zero amostras por segundo, com e sem som dentro. Vai por cima do áudio, e a ficha continua no arquivo.
        for bytes in [64, 0] {
            var defeito = Data("RIFF".utf8)
            defeito += [UInt8(36 + bytes), 0, 0, 0]
            defeito += "WAVEfmt ".utf8
            defeito += [16, 0, 0, 0, 1, 0, 1, 0] + [0, 0, 0, 0, 0, 0, 0, 0] + [2, 0, 16, 0] // os zeros do meio são a taxa
            defeito += "data".utf8
            defeito += [UInt8(bytes), 0, 0, 0] + [UInt8](repeating: 0, count: bytes)
            try defeito.write(to: g.url)
            #expect(Biblioteca(raiz: pasta).listar().map(\.app) == ["WhatsApp"])
            let t = Tocador()
            t.carregar(g)
            #expect(t.falhou && t.posicao == 0, "\(bytes) bytes de som; falhou: \(t.falhou), posição: \(t.posicao)")
        }
    }

    @Test func listaGrandeAbreRapido() throws {
        let agora = Date()
        let muitas = (0..<10_000).map { i in
            Gravacao(url: pasta.appendingPathComponent("\(i).m4a"), app: "App \(i % 5)", pacote: nil, inicio: agora.addingTimeInterval(Double(-i) * 1800), duracao: 60, onda: [], bytes: 1,
                     pasta: i % 3 == 0 ? nil : "Pasta \(i % 20)")
        }
        let relogio = ContinuousClock()
        var m: Modelo?
        let agrupar = relogio.measure { m = Modelo(biblioteca: Biblioteca(raiz: pasta), fase: .ouvindo, gravacoes: muitas) }
        let abrir = try relogio.measure { try foto("dez-mil", m!) }
        let trocar = relogio.measure { for i in 0..<10 { m!.lugar = i % 2 == 0 ? .pasta("Pasta 3") : .todas } } / 10
        print("10 mil gravações: agrupar \(agrupar), abrir a janela \(abrir) (0,8 s é espera do teste), trocar de pasta \(trocar)")
        #expect(abrir < .seconds(3) && trocar < .milliseconds(100))
    }
}

/// A cor tem que estar na própria imagem: pintada por fora, a barra do macOS 26 mostra preto.
@MainActor @Test func corDoIconeEmCadaEstado() throws {
    func cor(_ fase: Motor.Fase) throws -> (r: Double, g: Double, b: Double) {
        let dados = try #require(fase.icone.tiffRepresentation)
        let desenho = try #require(NSBitmapImageRep(data: dados))
        var soma = (r: 0.0, g: 0.0, b: 0.0), pontos = 0.0
        for x in 0..<desenho.pixelsWide {
            for y in 0..<desenho.pixelsHigh {
                guard let c = desenho.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let peso = c.alphaComponent // o traço fino do anel quase não tem ponto totalmente opaco
                soma = (soma.r + c.redComponent * peso, soma.g + c.greenComponent * peso, soma.b + c.blueComponent * peso)
                pontos += peso
            }
        }
        try #require(pontos > 20)
        return (soma.r / pontos, soma.g / pontos, soma.b / pontos)
    }
    let gravando = try cor(.gravando(app: nil, pacote: nil, desde: Date())), ouvindo = try cor(.ouvindo), problema = try cor(.semDisco)
    #expect(gravando.r > gravando.g + 0.3 && gravando.r > gravando.b + 0.3) // vermelho
    #expect(ouvindo.g > ouvindo.r + 0.3 && ouvindo.g > ouvindo.b + 0.3) // verde
    #expect(problema.r > problema.g + 0.1 && problema.g > problema.b + 0.1) // laranja
    #expect(Motor.Fase.pausado.icone.isTemplate) // sem cor: o macOS escolhe branco ou preto
}

@MainActor @Test(.sozinho) func textosDeDataEDuracao() {
    #expect(Textos.duracao(0.4) == "1 s" && Textos.duracao(6.8) == "6 s" && Textos.duracao(45) == "45 s" && Textos.duracao(125) == "2 min 05 s")
    #expect(Textos.duracao(120) == "2 min" && Textos.duracao(754) == "12 min" && Textos.duracao(3725) == "1 h 02 min")
    #expect(Textos.relogio(42) == "0:42" && Textos.relogio(3725) == "1:02:05")
    let hoje = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 14, minute: 5))!
    func menos(_ d: Int) -> Date { Calendar.current.date(byAdding: .day, value: -d, to: hoje)! }
    let dias = [0, 1, 7, 400].map(menos)

    #expect(dias.map { Textos.dia($0, hoje: hoje) } == ["Today", "Yesterday", "Tuesday, December 22", "Monday, November 24, 2025"])
    let cedo = Calendar.current.date(byAdding: .hour, value: -5, to: hoje)!
    #expect([cedo, hoje].map(Textos.hora) == ["9:05\u{202F}AM", "2:05\u{202F}PM"] && Textos.horasMaisLargas == ["12:00\u{202F}AM", "12:00\u{202F}PM"] && Textos.tamanho(67_812_345) == "67.8 MB")
    falar(.portugues)
    #expect(dias.map { Textos.dia($0, hoje: hoje) } == ["Hoje", "Ontem", "Terça-feira, 22 de dezembro", "Segunda-feira, 24 de novembro de 2025"])
    #expect([cedo, hoje].map(Textos.hora) == ["09:05", "14:05"] && Textos.horasMaisLargas == ["00:00", "12:00"] && Textos.tamanho(67_812_345) == "67,8 MB")

    // O relógio e a ordem da data são os do Mac, em qualquer idioma: o do Brasil pode estar em inglês, e o dos Estados Unidos em 24 horas.
    Idioma.ingles.escolher()
    #expect(Textos.hora(hoje) == "14:05" && Textos.dia(menos(7), hoje: hoje) == "Tuesday, 22 December")
    Textos.mac = { Locale(identifier: "en_US@hours=h23") }
    #expect(Textos.hora(hoje) == "14:05")
    Idioma.portugues.escolher()
    Textos.mac = { Locale(identifier: "en_US") }
    #expect(Textos.hora(hoje) == "2:05\u{202F}PM")
}
