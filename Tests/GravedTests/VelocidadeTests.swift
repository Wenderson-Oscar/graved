import AppKit
import Testing
@testable import Graved
@testable import Nucleo

/// Ouvir mais rápido ou mais devagar.
@MainActor @Suite(.serialized, .sozinho) struct VelocidadeTests {
    let tela = TelaTests()

    /// Medido no relógio, todas ao mesmo tempo: a Apple só fala em 0,5× a 2×, e o app promete até 3×.
    @Test func tocaNaVelocidadePedida() async throws {
        defer { try? FileManager.default.removeItem(at: tela.pasta) }
        let g = try tela.arquivo(20, app: TelaTests.whats, inicio: Date()), relogio = ContinuousClock()
        #expect(Tocador.velocidades == [0.5, 0.9, 1, 1.5, 2, 2.5, 3])
        let tocadores = Tocador.velocidades.map { velocidade in
            let t = Tocador()
            t.mudo = true
            #expect(t.velocidade == 1) // a normal, até alguém escolher outra
            t.velocidade = velocidade
            t.carregar(g)
            t.tocar()
            return t
        }
        try await Task.sleep(for: .milliseconds(500))
        func agora() -> [(posicao: Double, hora: ContinuousClock.Instant)] { tocadores.map { ($0.posicao, relogio.now) } }
        let antes = agora()
        try await Task.sleep(for: .seconds(2.5))
        for (t, (a, d)) in zip(tocadores, zip(antes, agora())) {
            let medida = (d.posicao - a.posicao) / ((d.hora - a.hora) / .seconds(1))
            #expect(abs(medida / Double(t.velocidade) - 1) < 0.04, "pedida \(t.velocidade), medida \(medida)")
        }

        // Trocar no meio não pula nem para; chegando ao fim, para sozinho e no tempo certo.
        let t = tocadores[0], posicao = t.posicao
        t.velocidade = 3
        #expect(t.tocando && abs(t.posicao - posicao) < 0.1)
        t.irPara(17)
        let comeco = relogio.now
        try await ate("chegou ao fim") { !t.tocando }
        // 3 s de som em 1 s. Na velocidade de antes seriam 6, e na normal, 3. A folga é do fone Bluetooth, que avisa o fim uns 0,3 s depois.
        let levou = (relogio.now - comeco) / .seconds(1)
        #expect(abs(levou - 1) < 0.8, "levou \(levou) s")
        tocadores.forEach { $0.pausar() }
    }

    /// Parado, escolher a velocidade não faz tocar. A escolha vale para as próximas gravações e para a próxima vez que o app abrir.
    @Test func ficaParaAsProximas() throws {
        defer { try? FileManager.default.removeItem(at: tela.pasta) }
        let duas = try (0..<2).map { try tela.arquivo(5, app: TelaTests.whats, inicio: Date().addingTimeInterval(Double($0 * -60))) }
        // Na pasta temporária: em ~/Library/Preferences, o macOS regrava o arquivo depois que o teste o apaga.
        let preferencias = try #require(UserDefaults(suiteName: tela.pasta.appendingPathComponent("preferencias").path))
        func aoAbrir() -> Tocador { let t = Tocador(); t.mudo = true; t.lembrar(em: preferencias); return t }
        let t = aoAbrir()
        #expect(t.velocidade == 1)
        t.carregar(duas[0])
        for velocidade in Tocador.velocidades.reversed() {
            t.velocidade = velocidade
            #expect(!t.tocando && t.posicao == 0 && aoAbrir().velocidade == velocidade)
        }
        t.carregar(duas[1])
        #expect(t.velocidade == 0.5)
        preferencias.set(40, forKey: "velocidade") // uma que o app não oferece
        #expect(aoAbrir().velocidade == 1)
    }

    /// O menu ao lado dos botões, com o som tocando: troca na hora, sem tirar o teclado da lista nem mudar nada de lugar.
    @Test func escolherNaJanela() async throws {
        defer { try? FileManager.default.removeItem(at: tela.pasta) }
        let g = try tela.arquivo(40, app: TelaTests.whats, inicio: Date())
        let m = Modelo(biblioteca: Biblioteca(raiz: tela.pasta), fase: .ouvindo, gravacoes: [g]), t = JanelaDeTeste(m)
        defer { t.janela.close() }
        m.selecao = [g.id]
        try await t.ate("a lista aparece com o teclado nela") { t.lista != nil && t.janela.firstResponder === t.lista }
        let menu = try #require(JanelaDeTeste.vistas(t.janela.contentView, NSPopUpButton.self).first), lugar = menu.convert(menu.bounds, to: nil)
        try await t.ate("com uma gravação escolhida, dá para usar") { menu.isEnabled }
        #expect(menu.itemTitles == ["0.5×", "0.9×", "1×", "1.5×", "2×", "2.5×", "3×"] && menu.titleOfSelectedItem == "1×")
        let achado = t.janela.contentView?.hitTest(NSPoint(x: lugar.midX, y: lugar.midY))
        #expect(achado?.isDescendant(of: menu) == true) // o clique chega nele

        try await t.espaco()
        for (titulo, velocidade) in [("2.5×", Float(2.5)), ("0.9×", 0.9), ("3×", 3)] {
            let item = try #require(menu.item(withTitle: titulo))
            menu.menu?.performActionForItem(at: menu.index(of: item))
            try await t.esperar(0.2)
            #expect(m.tocador.velocidade == velocidade && m.tocador.tocando && menu.titleOfSelectedItem == titulo, "\(titulo)")
            #expect(menu.convert(menu.bounds, to: nil) == lugar && t.janela.firstResponder === t.lista, "\(titulo)")
        }
        try await t.espaco()
        #expect(!m.tocador.tocando)
        falar(.portugues)
        try await t.esperar()
        #expect(menu.itemTitles == ["0,5×", "0,9×", "1×", "1,5×", "2×", "2,5×", "3×"] && menu.titleOfSelectedItem == "3×")
    }
}
