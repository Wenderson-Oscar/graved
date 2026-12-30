import AppKit
import Testing
@testable import Graved
@testable import Nucleo

/// As pastas usadas pela janela, do jeito que uma pessoa usa.
@MainActor @Suite(.serialized, .sozinho) struct PastasNaJanelaTests {
    let tela = TelaTests()
    var b: Biblioteca { Biblioteca(raiz: tela.pasta) }

    /// Três gravações soltas e as pastas pedidas.
    func abrir(_ pastas: String...) async throws -> JanelaDeTeste {
        let agora = Date()
        let tres = try (0..<3).map { try tela.arquivo(5, app: [TelaTests.whats, TelaTests.face, TelaTests.wispr][$0], inicio: agora.addingTimeInterval(Double(-60 * $0) - 5)) }
        for id in pastas { try b.criarPasta(id) }
        let t = JanelaDeTeste(Modelo(biblioteca: b, fase: .ouvindo, gravacoes: tres))
        try await t.ate("a lista aparece com o teclado nela") { t.lista != nil && t.janela.firstResponder === t.lista }
        return t
    }

    func ondeEsta(_ m: Modelo) -> [String?] { m.gravacoes.map(\.pasta) }

    @Test func arrastarGravacoesEPastas() async throws {
        defer { try? FileManager.default.removeItem(at: tela.pasta) }
        let t = try await abrir("Reuniões", "Trabalho/Clientes"), m = t.modelo
        defer { t.janela.close() }
        m.selecao = [m.gravacoes[0].id, m.gravacoes[2].id]
        try await t.ate("duas escolhidas") { t.lista?.selectedRowIndexes.count == 2 }

        // As duas escolhidas, soltas bem na beirada de cima da linha.
        #expect(try await t.arrastar(t.lista!.selectedRowIndexes, de: t.lista!, ate: t.ponto(t.pastas, t.linha("Reuniões"), altura: 1)) {
            try TelaTests.guardar(t.janela, "arrastando")
        })
        #expect(ondeEsta(m) == ["Reuniões", nil, "Reuniões"] && m.gravacoes == b.listar())
        #expect(m.feito?.texto == "2 recordings moved to Reuniões")
        m.desfazer()
        #expect(ondeEsta(m) == [nil, nil, nil] && m.gravacoes == b.listar())

        // Uma que não estava escolhida, numa subpasta, na beirada de baixo.
        try await t.esperar()
        let segunda = try #require((0..<t.lista!.numberOfRows).filter { t.lista!.rect(ofRow: $0).height == t.lista!.rect(ofRow: t.lista!.selectedRow).height }.dropFirst().first)
        #expect(try await t.arrastar([segunda], de: t.lista!, ate: t.ponto(t.pastas, t.linha("Trabalho/Clientes"), altura: 0)))
        #expect(ondeEsta(m) == [nil, "Trabalho/Clientes", nil])

        // Uma pasta para dentro de outra, e de volta para fora.
        #expect(try await t.arrastar([t.linha("Trabalho/Clientes")], de: t.pastas, ate: t.ponto(t.pastas, t.linha("Reuniões"))))
        #expect(ondeEsta(m) == [nil, "Reuniões/Clientes", nil] && m.todasAsPastas.map(\.id) == ["Reuniões", "Reuniões/Clientes", "Trabalho"])
        #expect(try await t.arrastar([t.linha("Reuniões/Clientes")], de: t.pastas, ate: t.ponto(t.pastas, t.linha(nil))))
        #expect(ondeEsta(m) == [nil, "Clientes", nil] && m.gravacoes == b.listar())

        // De dentro da pasta para "No Folder". Em "All" não se solta nada.
        m.lugar = .pasta("Clientes")
        try await t.ate("só a da pasta") { t.lista?.selectedRowIndexes.count == 1 && t.lista!.numberOfRows == 2 }
        #expect(try await !t.arrastar(t.lista!.selectedRowIndexes, de: t.lista!, ate: t.ponto(t.pastas, 0)))
        #expect(try await t.arrastar(t.lista!.selectedRowIndexes, de: t.lista!, ate: t.ponto(t.pastas, t.linha(nil))))
        #expect(ondeEsta(m) == [nil, nil, nil] && m.gravacoes == b.listar())
    }

    /// Da primeira pasta à subpasta, só com o menu, o teclado e a janelinha do nome.
    @Test func criarEGuardarPeloMenu() async throws {
        defer { try? FileManager.default.removeItem(at: tela.pasta) }
        let t = try await abrir(), m = t.modelo
        defer { t.janela.close() }
        #expect(t.pastas.numberOfRows == 1) // sem pastas, só "All"
        m.selecao = [m.gravacoes[0].id, m.gravacoes[1].id]
        try await t.ate("duas escolhidas") { t.lista?.selectedRowIndexes.count == 2 }
        try await t.escolher(["Move to", "New Folder…"], em: t.lista!, linha: t.lista!.selectedRow)
        try await t.ate("pede o nome") { t.janela.attachedSheet != nil }
        var folha = try #require(t.janela.attachedSheet)
        try await t.enter(em: folha) // sem nome ainda: não cria nada
        #expect(m.pastas.isEmpty && t.janela.attachedSheet != nil)
        for letra in "Dia a dia" { try await t.digitar(String(letra), em: folha) } // com espaços, que na lista tocariam o som
        #expect(!m.tocador.tocando)
        try await t.enter(em: folha)
        try await t.ate("fecha a janelinha") { t.janela.attachedSheet == nil }
        #expect(ondeEsta(m) == ["Dia a dia", "Dia a dia", nil] && m.gravacoes == b.listar() && m.feito?.texto == "2 recordings moved to Dia a dia")

        try await t.escolher(["New Subfolder…"], em: t.pastas, linha: t.linha("Dia a dia"))
        try await t.ate("pede o nome da subpasta") { t.janela.attachedSheet != nil }
        folha = try #require(t.janela.attachedSheet)
        try await t.digitar("Zoom", em: folha)
        try await t.enter(em: folha)
        try await t.ate("subpasta criada") { t.janela.attachedSheet == nil && m.todasAsPastas.map(\.id) == ["Dia a dia", "Dia a dia/Zoom"] }

        try await t.escolher(["Move to", "Dia a dia › Zoom"], em: t.lista!, linha: t.lista!.selectedRow)
        #expect(ondeEsta(m) == ["Dia a dia/Zoom", "Dia a dia/Zoom", nil] && m.gravacoes == b.listar())

        try await t.escolher(["Rename…"], em: t.pastas, linha: t.linha("Dia a dia"))
        try await t.ate("pede o nome novo") { t.janela.attachedSheet != nil }
        folha = try #require(t.janela.attachedSheet)
        try await t.esc(em: folha) // desistir não muda nada
        try await t.ate("desistiu") { t.janela.attachedSheet == nil }
        #expect(m.todasAsPastas.map(\.id) == ["Dia a dia", "Dia a dia/Zoom"])

        // Desfazer pelo menu Edit vale enquanto o aviso está na tela.
        m.mover([m.gravacoes[2].id], para: "Dia a dia")
        try await t.esperar(0.1)
        let menu = t.delegado.menuPrincipal(), desfazer = try #require(menu.item(withTitle: "Edit")?.submenu?.item(withTitle: "Undo"))
        #expect(t.janela.validateMenuItem(desfazer))
        NSApp.sendAction(desfazer.action!, to: t.janela, from: desfazer)
        #expect(ondeEsta(m) == ["Dia a dia/Zoom", "Dia a dia/Zoom", nil] && m.feito == nil && !t.janela.validateMenuItem(desfazer))
        #expect(menu.item(withTitle: "Edit")?.submenu?.items.contains { $0.keyEquivalent == "v" && $0.action == #selector(NSText.paste(_:)) } == true) // ⌘V e ditado no nome

        let nova = try #require(menu.item(withTitle: "File")?.submenu?.item(withTitle: "New Folder…"))
        #expect(nova.keyEquivalent == "N" && t.janela.delegate?.responds(to: nova.action) == true) // ⇧⌘N chega aqui pela janela
        NSApp.sendAction(nova.action!, to: t.janela.delegate, from: nova)
        try await t.ate("pede o nome pelo menu File") { t.janela.attachedSheet != nil }
        try await t.esc(em: t.janela.attachedSheet)
        try await t.ate("desistiu da nova") { t.janela.attachedSheet == nil && m.pedidoDePasta == nil }
    }

    /// A pasta que recebe sozinha: criar, passar para outra, mudar o tamanho e desligar, com os botões e o teclado da janelinha.
    @Test func pastaQueRecebePelaJanela() async throws {
        defer { try? FileManager.default.removeItem(at: tela.pasta) }
        let longa = try tela.arquivo(61, app: TelaTests.whats, inicio: Date().addingTimeInterval(-900))
        let t = try await abrir("Reuniões"), m = t.modelo
        defer { t.janela.close() }
        m.recarregar()
        try await t.ate("uma longa e três curtas") { m.gravacoes.count == 4 }
        func folha(_ caso: Comment) async throws -> NSWindow {
            try await t.ate(caso) { t.janela.attachedSheet != nil }
            try await t.esperar()
            return try #require(t.janela.attachedSheet)
        }
        func confirmar(_ caso: Comment, _ regras: [String: Int]) async throws {
            try await t.enter(em: t.janela.attachedSheet)
            try await t.ate(caso) { t.janela.attachedSheet == nil }
            #expect(Dictionary(uniqueKeysWithValues: b.pastas().emFila.compactMap { p in p.minimo.map { (p.id, $0) } }) == regras && m.pastas == b.pastas(), caso)
        }
        func quais(_ pasta: String) -> [Double] { m.gravacoes.filter { $0.pasta == pasta }.map { $0.duracao.rounded() } }

        // Nova pasta que recebe a partir de 1 minuto, o tamanho que já vem escrito, e traz a longa de antes.
        try await t.escolher(["New Subfolder…"], em: t.pastas, linha: t.linha("Reuniões"))
        var f = try await folha("pede o nome")
        try await t.digitar("Longas", em: f)
        #expect(JanelaDeTeste.botoes(f).map(\.isEnabled) == [true, false]) // sem marcar a primeira, não há o que trazer
        for caixa in JanelaDeTeste.botoes(f) { try await t.clicar(caixa) }
        try await confirmar("criada", ["Reuniões/Longas": 1])
        #expect(quais("Reuniões/Longas") == [61] && m.feito?.texto == "Recording moved to Longas")
        m.desfazer() // a gravação volta; a pasta continua recebendo
        #expect(m.gravacoes.contains(longa) && m.pastas == b.pastas() && m.todasAsPastas[1].minimo == 1)

        // Acabaram de ser gravadas: a longa chega na pasta, a curta não.
        for segundos in [62.0, 4] { m.receber(.salva(try tela.arquivo(segundos, app: TelaTests.face, inicio: Date().addingTimeInterval(-segundos)))) }
        #expect(quais("Reuniões/Longas") == [62] && m.gravacoes.count == 6 && m.gravacoes == b.listar())

        // Outra pasta pede o mesmo tamanho: o número já vem marcado, é só digitar por cima.
        try await t.escolher(["Receive Recordings Automatically…"], em: t.pastas, linha: t.linha("Reuniões"))
        f = try await folha("pergunta o tamanho")
        for errado in ["0", "61", "1,5"] {
            try await t.digitar(errado, em: f)
            try await t.enter(em: f) // não serve: a janelinha espera um número que sirva
            #expect(t.janela.attachedSheet != nil && m.todasAsPastas.map(\.minimo) == [nil, 1], "\(errado)")
            f.firstResponder?.tryToPerform(#selector(NSText.selectAll(_:)), with: nil)
        }
        try await t.digitar("1", em: f)
        try TelaTests.guardar(f, "recebe-troca")
        try await confirmar("trocou de dona", ["Reuniões": 1])

        // Pelo link de dentro da pasta: as setinhas mudam o tamanho, sem sair do que serve.
        m.lugar = .pasta("Reuniões")
        try await t.esperar()
        let link = { try #require(JanelaDeTeste.botoes(t.janela).first { "\(type(of: $0))".contains("AppKitButton") }) }
        try await t.clicar(link())
        f = try await folha("abre pelo link")
        let setinhas = try #require(JanelaDeTeste.vistas(f.contentView, NSStepper.self).first)
        for (passo, fica) in [(-1, "1"), (1, "2"), (1, "3"), (-1, "2")] {
            setinhas.integerValue += passo
            setinhas.sendAction(setinhas.action, to: setinhas.target)
            try await t.esperar(0.1)
            #expect((f.firstResponder as? NSTextView)?.string == fica)
        }
        try await confirmar("mudou o tamanho", ["Reuniões": 2])

        // Desmarcar desliga.
        try await t.clicar(link())
        f = try await folha("abre com o tamanho de agora")
        #expect((f.firstResponder as? NSTextView)?.string == "2")
        try await t.clicar(JanelaDeTeste.botoes(f)[0])
        try await confirmar("desligou", [:])
    }

    @Test func tecladoNaBarraDePastas() async throws {
        defer { try? FileManager.default.removeItem(at: tela.pasta) }
        let t = try await abrir("Cheia", "Vazia"), m = t.modelo
        defer { t.janela.close() }
        m.mover([m.gravacoes[0].id], para: "Cheia")
        m.lugar = .pasta("Vazia")
        try await t.ate("vazia") { t.lista == nil }
        t.janela.makeFirstResponder(t.pastas)
        try await t.esperar()
        m.lugar = .pasta("Cheia") // o mesmo que a seta para cima
        try await t.ate("cheia") { t.lista != nil }
        try await t.esperar()
        #expect(t.janela.firstResponder === t.pastas) // a lista que aparece não toma o teclado de quem anda pelas pastas
        try await t.paraBaixo()
        #expect(m.lugar == .pasta("Vazia"))
        m.lugar = .pasta("Cheia")
        try await t.esperar()
        try await t.espaco()
        #expect(m.tocador.tocando) // espaço toca e pausa em qualquer coluna
        try await t.espaco()
        #expect(!m.tocador.tocando)
        m.lugar = .pasta("Vazia")
        try await t.esperar()
        try await t.apagar()
        #expect(m.pastas.map(\.id) == ["Cheia"] && m.lugar == .todas && m.feito?.texto == "Folder Vazia moved to Trash")
        m.desfazer()
        #expect(m.pastas.map(\.id) == ["Cheia", "Vazia"])
        m.lugar = .pasta("Cheia")
        try await t.esperar()
        try await t.apagar()
        try await t.ate("com gravações dentro, pergunta") { t.janela.attachedSheet != nil }
        try await t.esc(em: t.janela.attachedSheet)
        try await t.ate("desistiu") { t.janela.attachedSheet == nil }
        #expect(m.pastas.count == 2 && m.pastaParaApagar == nil)
    }
}
