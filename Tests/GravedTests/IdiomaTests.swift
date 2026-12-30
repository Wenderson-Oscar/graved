import AppKit
import Testing
@testable import Graved
@testable import Nucleo

/// Inglês ou português: o que vem ao instalar, a troca na hora e o que fica guardado.
@MainActor @Suite(.serialized, .sozinho) struct IdiomaTests {
    let tela = TelaTests()

    /// Recém-instalado vem em inglês, seja qual for o idioma do Mac. Depois vale a última escolha, feita aqui ou em Ajustes do Sistema.
    @Test func escolhaFicaGuardada() throws {
        // Na pasta temporária: em ~/Library/Preferences, o macOS regrava o arquivo depois que o teste o apaga.
        try FileManager.default.createDirectory(at: tela.pasta, withIntermediateDirectories: true)
        let app = tela.pasta.appendingPathComponent("preferencias").path, preferencias = try #require(UserDefaults(suiteName: app))
        defer {
            Idioma.preferencias = nil
            try? FileManager.default.removeItem(at: tela.pasta)
        }
        func guardado() -> [String]? { preferencias.persistentDomain(forName: app)?["AppleLanguages"] as? [String] }

        Idioma.atual = .portugues
        Idioma.ler(preferencias, de: app)
        #expect(Idioma.atual == .ingles && guardado() == ["en"])
        Idioma.portugues.escolher()
        #expect(guardado() == ["pt-BR"])
        for (nosAjustes, esperado) in [(["pt-BR", "en-BR"], Idioma.portugues), (["en-GB", "pt-BR"], .ingles), (["pt-PT"], .portugues), (["fr"], .ingles)] {
            preferencias.set(nosAjustes, forKey: "AppleLanguages")
            Idioma.ler(preferencias, de: app)
            #expect(Idioma.atual == esperado && guardado() == nosAjustes, "\(nosAjustes)")
        }
    }

    /// Gravar conversas sem nenhum app em uso é escolha de quem instala: vem desmarcado, no menu e na janela.
    @Test func recemInstaladoSoGravaApps() throws {
        #expect(UserDefaults.standard.object(forKey: "soComApp") == nil)
        let m = Modelo(biblioteca: Biblioteca(raiz: tela.pasta)), menu = NSMenu()
        #expect(m.soComApp)
        Delegado(modelo: m).menuNeedsUpdate(menu)
        #expect(try #require(menu.item(withTitle: "Also Record Nearby Conversations")).state == .off)
    }

    /// Um clique no pé das pastas e a janela aberta, os avisos e os menus mudam, sem reabrir nada nem perder a escolha de quem estava usando.
    @Test func trocarNaHora() async throws {
        defer { try? FileManager.default.removeItem(at: tela.pasta) }
        let (biblioteca, lista) = try tela.comPastas()
        let m = Modelo(biblioteca: biblioteca, fase: .gravando(app: "WhatsApp", pacote: nil, desde: lista[0].inicio), gravacoes: lista), t = JanelaDeTeste(m)
        defer { t.janela.close() }
        t.janela.setContentSize(t.janela.contentMinSize) // o pior caso: os botões do topo mudam de largura e têm que continuar cabendo
        var barra: [String] = []
        t.delegado.acompanhar { barra = t.delegado.menuPrincipal().items.map(\.title) }
        func menuDoIcone() -> NSMenu { let menu = NSMenu(); t.delegado.menuNeedsUpdate(menu); return menu }

        m.filtro = .app(nil)
        m.selecao = [lista[3].id]
        m.mover([lista[0].id], para: "Work")
        try await t.esperar()
        #expect(t.janela.title == "Recordings" && t.janela.subtitle == "2 recordings · 6.8 MB" && m.feito?.texto == "Recording moved to Work")
        #expect(barra == ["Graved", "File", "Edit", "Window"])
        #expect(menuDoIcone().items.map(\.title) == ["Recording WhatsApp since 2:32\u{202F}PM", "", "Show Recordings", "Pause Recording", "", "Also Record Nearby Conversations", "Open at Login", "Language", "", "Quit Graved"])

        let escolha = try #require(JanelaDeTeste.vistas(t.janela.contentView, NSSegmentedControl.self).first)
        #expect((0..<escolha.segmentCount).map { escolha.label(forSegment: $0) } == ["English", "Português"] && escolha.selectedSegment == 0)
        func conferirBotoes() {
            let botoes = t.janela.toolbar?.items.compactMap(\.view) ?? []
            #expect(botoes.count == 2 && botoes.allSatisfy { $0.window != nil && $0.convert($0.bounds, to: nil).maxX <= t.janela.frame.width })
        }
        conferirBotoes()
        escolha.selectedSegment = 1
        escolha.sendAction(escolha.action, to: escolha.target)
        Textos.mac = { Locale(identifier: "pt_BR") }
        try await t.esperar()
        #expect(Idioma.atual == .portugues && escolha.selectedSegment == 1)
        #expect(t.janela.title == "Gravações" && t.janela.subtitle == "2 gravações · 6,8 MB" && m.feito?.texto == "Gravação movida para Work")
        #expect(barra == ["Graved", "Arquivo", "Editar", "Janela"])
        #expect(menuDoIcone().items.map(\.title) == ["Gravando WhatsApp desde 14:32", "", "Ouvir gravações", "Pausar gravação", "", "Gravar também conversas por perto", "Abrir ao ligar o Mac", "Idioma", "", "Sair do Graved"])
        #expect(m.filtro == .app(nil) && m.selecao == [lista[3].id] && m.dias.flatMap(\.gravacoes).map(\.titulo) == ["Ambiente", "Ambiente"]) // nada do que a pessoa fez se perde
        conferirBotoes()
        try TelaTests.guardar(t.janela, "trocado-na-hora")
        m.desfazer()
        #expect(m.gravacoes == lista)

        // De volta, agora pelo menu do ícone.
        let idiomas = try #require(menuDoIcone().item(withTitle: "Idioma")?.submenu)
        #expect(idiomas.items.map(\.title) == ["English", "Português"] && idiomas.items.map(\.state) == [.off, .on])
        idiomas.performActionForItem(at: 0)
        try await t.esperar()
        #expect(Idioma.atual == .ingles && escolha.selectedSegment == 0 && t.janela.title == "Recordings" && barra[1] == "File")
        conferirBotoes()
    }
}
