import AppKit
import Testing
@testable import Graved
@testable import Nucleo

/// Sorteio que se repete igual: uma falha pode ser refeita com a mesma semente.
private struct Sorteio: RandomNumberGenerator {
    var estado: UInt64
    mutating func next() -> UInt64 {
        estado &+= 0x9E37_79B9_7F4A_7C15
        var z = estado
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// O que a pessoa faz com as pastas, conferido sempre contra o que está no disco.
@MainActor @Suite(.serialized, .sozinho) final class PastasNoModeloTests {
    let raiz = FileManager.default.temporaryDirectory.appendingPathComponent("graved-modelo-\(UUID().uuidString)")
    let b: Biblioteca
    let agora = Date(timeIntervalSince1970: 1_798_560_000)

    init() throws {
        b = Biblioteca(raiz: raiz)
        try b.preparar()
    }

    deinit { try? FileManager.default.removeItem(at: raiz) }

    /// Só a ficha, sem som: basta para tudo que não é tocar.
    func semSom(_ app: String, _ minutos: Double, duracao: Double = 60, continua: Bool? = nil) throws -> Gravacao {
        let provisorio = b.rascunhos.appendingPathComponent("\(UUID().uuidString).m4a")
        try Data(app.utf8).write(to: provisorio)
        return try b.guardar(provisorio, ficha: Ficha(inicio: agora.addingTimeInterval(-60 * minutos), taxa: 16_000, app: app, pacote: nil, duracao: duracao, continua: continua))
    }

    /// Com som de verdade, para tocar.
    func comSom(_ app: String, _ minutos: Double) throws -> Gravacao {
        let r = try Rascunho(em: b.rascunhos, ficha: Ficha(inicio: agora.addingTimeInterval(-60 * minutos), taxa: 16_000, app: app, pacote: nil))
        try r.escrever((0..<16_000 * 20).map { 0.1 * sin(Float($0) * 0.08) })
        try r.fechar(manter: 1e9)
        return try #require(try Finalizador.salvar(r.url, em: b))
    }

    func modelo() -> Modelo {
        let m = Modelo(biblioteca: b, fase: .ouvindo, gravacoes: b.listar())
        m.tocador.mudo = true
        return m
    }

    /// A tela diz o mesmo que o disco, e nada que está escolhido fica fora da vista.
    func conferir(_ m: Modelo, _ caso: Comment, haviaEscolhida: Bool = true) {
        #expect(m.gravacoes == b.listar(), caso)
        #expect(m.pastas == b.pastas(), caso)
        let visiveis = m.dias.flatMap(\.gravacoes)
        #expect(visiveis == m.gravacoes.filter { g in
            let noLugar = switch m.lugar { case .todas: true; case .semPasta: g.pasta == nil; case let .pasta(id): g.pasta == id }
            return noLugar && (m.filtro == .tudo || m.filtro == .app(g.app))
        }, caso)
        #expect(m.selecao.isSubset(of: Set(visiveis.map(\.id))), caso)
        #expect(!haviaEscolhida || !m.selecao.isEmpty || visiveis.isEmpty || m.tocador.tocando, caso)
        #expect(m.contagem[.todas] == m.gravacoes.count, caso)
        #expect((m.contagem[.semPasta] ?? 0) + m.todasAsPastas.reduce(0) { $0 + (m.contagem[.pasta($1.id)] ?? 0) } == m.gravacoes.count, caso)
        if case let .pasta(id) = m.lugar { #expect(m.todasAsPastas.contains { $0.id == id }, caso) }
        if let atual = m.tocador.gravacao { #expect(m.gravacoes.contains(atual), caso) }
    }

    @Test func moverEDesfazer() throws {
        let g = try (0..<4).map { try semSom("App \($0)", Double($0)) }
        try b.criarPasta("Trabalho")
        let m = modelo()
        m.lugar = .semPasta
        m.selecao = [g[1].id]
        m.mover(m.selecao, para: "Trabalho")
        conferir(m, "movida")
        #expect(m.dias.flatMap(\.gravacoes) == [g[0], g[2], g[3]] && m.selecao == [g[2].id]) // a de baixo fica no lugar, para seguir arrumando
        #expect(m.feito?.texto == "Recording moved to Trabalho" && m.contagem[.pasta("Trabalho")] == 1)
        m.desfazer()
        conferir(m, "desfeito")
        #expect(m.gravacoes == g && m.selecao == [g[1].id] && m.feito == nil)

        m.lugar = .todas
        m.selecao = [g[0].id, g[3].id]
        m.mover(m.selecao, para: "Trabalho")
        conferir(m, "duas de uma vez")
        #expect(m.feito?.texto == "2 recordings moved to Trabalho" && m.selecao.count == 2) // em "All" elas continuam à vista
        m.mover(m.selecao, para: nil)
        conferir(m, "de volta")
        #expect(m.gravacoes == g && m.feito?.texto == "2 recordings moved to No Folder")
        m.mover(m.selecao, para: nil) // já estão lá: nada acontece
        #expect(m.feito?.texto == "2 recordings moved to No Folder")
    }

    @Test func mudarDePastaNaoInterrompeOSom() async throws {
        let g = [try comSom("Zoom", 0), try comSom("WhatsApp", 5)]
        try b.criarPasta("Trabalho/Clientes")
        let m = modelo()
        m.ouvir(g[1])
        func continua(_ caso: Comment) async throws {
            conferir(m, caso)
            let antes = m.tocador.posicao
            try await ate(caso) { m.tocador.posicao > antes }
            #expect(m.tocador.tocando && m.tocador.gravacao?.app == "WhatsApp", caso)
        }
        m.mover([g[1].id], para: "Trabalho/Clientes")
        try await continua("a que toca mudou de pasta")
        m.lugar = .semPasta // ela não está aqui
        try await continua("olhando outra pasta")
        #expect(m.selecao.isEmpty)
        try m.renomear("Trabalho", para: "Serviço")
        try await continua("a pasta dela mudou de nome")
        m.lugar = .todas
        m.mover([g[0].id], para: "Serviço")
        try await continua("mexendo em outra")
        m.desfazer()
        try await continua("desfazendo a outra")
        m.apagar(pasta: "Serviço", comGravacoes: false)
        try await continua("a pasta dela saiu")
        m.desfazer()
        try await continua("a pasta dela voltou")
        m.apagar(pasta: "Serviço", comGravacoes: true)
        #expect(!m.tocador.tocando && m.tocador.gravacao?.app != "WhatsApp") // foi para a Lixeira: aí para
        m.desfazer()
        conferir(m, "tudo de volta")
    }

    @Test func soApagaOQueEstaAVista() throws {
        let g = try (0..<3).map { try semSom("App \($0)", Double($0)) }
        try b.criarPasta("Trabalho")
        let m = modelo()
        m.mover([g[1].id], para: "Trabalho")
        m.selecao = Set(m.gravacoes.map(\.id))
        m.lugar = .pasta("Trabalho")
        #expect(m.selecao.count == 1)
        m.apagar(m.selecao)
        conferir(m, "apagada")
        #expect(m.gravacoes == [g[0], g[2]] && m.lugar == .pasta("Trabalho") && m.selecao.isEmpty)
        m.desfazer()
        conferir(m, "de volta")
        #expect(m.gravacoes.count == 3 && m.selecao.count == 1)
    }

    @Test func renomearComAPastaAberta() throws {
        for (i, app) in ["Zoom", "WhatsApp", "Zoom"].enumerated() { _ = try semSom(app, Double(i)) }
        try b.criarPasta("Trabalho/Clientes")
        let m = modelo()
        m.mover(Set(m.gravacoes.map(\.id)), para: "Trabalho/Clientes")
        m.lugar = .pasta("Trabalho/Clientes")
        m.filtro = .app("Zoom")
        m.selecao = Set(m.dias.flatMap(\.gravacoes).map(\.id))
        m.recolhidas = ["Trabalho"]
        try m.renomear("Trabalho", para: "Serviço 12/2026")
        conferir(m, "outro nome")
        #expect(m.lugar == .pasta("Serviço 12:2026/Clientes") && m.filtro == .app("Zoom") && m.selecao.count == 2 && m.recolhidas == ["Serviço 12:2026"])
        try m.renomear("Serviço 12:2026", para: "serviço 12/2026") // só a caixa
        conferir(m, "só a caixa")
        #expect(throws: NomeRecusado.self) { try m.renomear("serviço 12:2026/Clientes", para: " ") }
        #expect(m.feito == nil) // o Desfazer de antes apontava para o nome antigo
    }

    @Test func apagarPastaDosDoisJeitos() throws {
        let g = try (0..<4).map { try semSom("App \($0)", Double($0)) }
        try b.criarPasta("Trabalho/Clientes"); try b.criarPasta("Vazia")
        let m = modelo()
        m.mover([g[0].id, g[1].id], para: "Trabalho/Clientes")
        m.mover([g[2].id], para: "Trabalho")
        let antes = m.gravacoes, pastas = m.pastas
        #expect(m.dentro(de: "Trabalho").count == 3)

        m.pedirParaApagar(pasta: "Vazia") // sem nada dentro, vai direto
        conferir(m, "vazia")
        #expect(m.pastaParaApagar == nil && m.feito?.texto == "Folder Vazia moved to Trash" && m.pastas.map(\.id) == ["Trabalho"])
        m.desfazer()
        conferir(m, "vazia de volta")
        #expect(m.pastas == pastas)

        for comGravacoes in [false, true] {
            m.lugar = .pasta("Trabalho/Clientes")
            m.pedirParaApagar(pasta: "Trabalho")
            #expect(m.pastaParaApagar == "Trabalho") // com gravações dentro, pergunta
            m.pastaParaApagar = nil
            m.apagar(pasta: "Trabalho", comGravacoes: comGravacoes)
            conferir(m, "apagada, com gravações: \(comGravacoes)")
            #expect(m.lugar == .todas && m.gravacoes.count == (comGravacoes ? 1 : 4) && m.gravacoes.allSatisfy { $0.pasta == nil })
            m.desfazer()
            conferir(m, "desfeita, com gravações: \(comGravacoes)")
            #expect(m.gravacoes == antes && m.pastas == pastas)
        }
        m.lugar = .pasta("Trabalho/Clientes")
        m.apagar(pasta: "Trabalho/Clientes", comGravacoes: false)
        #expect(m.lugar == .pasta("Trabalho")) // a de fora continua existindo: fica nela
        m.desfazer()
        conferir(m, "subpasta de volta")
    }

    @Test func criarJaGuardando() throws {
        let g = try (0..<3).map { try semSom("App \($0)", Double($0)) }
        let m = modelo()
        try m.criarPasta("Trabalho", em: nil, levando: [g[0].id, g[2].id])
        conferir(m, "criada com duas")
        #expect(m.contagem[.pasta("Trabalho")] == 2 && m.feito?.texto == "2 recordings moved to Trabalho")
        m.recolhidas = ["Trabalho"]
        try m.criarPasta("Clientes", em: "Trabalho")
        conferir(m, "subpasta")
        #expect(m.recolhidas.isEmpty) // abre a de fora para a nova aparecer
        #expect(throws: NomeRecusado.self) { try m.criarPasta("clientes", em: "Trabalho", levando: [g[1].id]) }
        #expect(throws: (any Error).self) { try m.criarPasta(String(repeating: "a", count: 400), em: nil, levando: [g[1].id]) }
        conferir(m, "nomes recusados não mudam nada")
        #expect(m.contagem[.semPasta] == 1)
    }

    /// A pasta passa a receber as novas, traz as antigas se a pessoa pedir, e cada tamanho é de uma pasta só.
    @Test func pastaQueRecebeSozinha() throws {
        let duracoes: [Double] = [10, 59, 60, 600, 1800, 3600]
        for (i, d) in duracoes.enumerated() { _ = try semSom("App \(i)", Double(i * 100), duracao: d) }
        _ = try semSom("App 5", 440, duracao: 3, continua: true) // o resto da de 1 hora
        let m = modelo()
        m.selecao = [m.gravacoes[0].id]
        #expect(m.semPasta(aPartirDe: 1, para: nil).count == 5 && m.semPasta(aPartirDe: 11, para: nil).count == 3 && m.semPasta(aPartirDe: 60, para: nil).count == 2)
        try m.criarPasta("Conversas", em: nil, recebendo: 1)
        conferir(m, "criada, sem trazer nada")
        #expect(m.pastas[0].minimo == 1 && m.contagem[.semPasta] == 7 && m.feito == nil)

        // Uma nova acaba de ser gravada: já chega na pasta. Uma curta, não.
        for (duracao, pasta) in [(90.0, "Conversas"), (9, nil)] as [(Double, String?)] {
            let nova = try semSom("Nova \(duracao)", -duracao, duracao: duracao)
            m.receber(.salva(nova))
            conferir(m, "chegou uma de \(duracao) s")
            #expect(nova.pasta == pasta && m.gravacoes.contains(nova))
        }

        // Outra pasta pede mais minutos: as mais longas passam a ser dela, também entre as que já existem.
        try m.criarPasta("Reuniões", em: nil, recebendo: 30, levando: m.semPasta(aPartirDe: 30, para: nil))
        conferir(m, "criada, trazendo as longas")
        #expect(m.feito?.texto == "3 recordings moved to Reuniões" && m.teto(de: 1, fora: "Conversas") == 30 && m.teto(de: 30, fora: "Reuniões") == nil)
        m.desfazer()
        conferir(m, "desfeito: as gravações voltam, a regra fica")
        #expect(m.contagem[.semPasta] == 8 && m.pastas.map(\.minimo) == [1, 30] && m.semPasta(aPartirDe: 1, para: "Conversas").count == 2)
        #expect(try semSom("Longa", -100, duracao: 1800).pasta == "Reuniões")
        m.receber(.salva(b.listar()[0]))

        // O mesmo tamanho em outra pasta: a de antes deixa de receber.
        #expect(m.quemPede(30, fora: "Conversas")?.id == "Reuniões" && m.quemPede(30, fora: "Reuniões") == nil)
        m.mudarMinimo(de: "Conversas", para: 30, trazendo: m.semPasta(aPartirDe: 30, para: "Conversas"))
        conferir(m, "trocou de dona")
        #expect(m.pastas.map(\.minimo) == [30, nil] && m.contagem[.pasta("Conversas")] == 4)
        m.mudarMinimo(de: "Conversas", para: nil)
        #expect(m.pastas.map(\.minimo) == [nil, nil] && b.quemRecebe(1e9) == nil)

        // Pasta trancada no Finder: avisa e não muda nada, nem quando é outra que toma o tamanho dela.
        m.mudarMinimo(de: "Conversas", para: 2)
        #expect(chflags(b.local("Conversas").path, UInt32(UF_IMMUTABLE)) == 0)
        for (pasta, minimo) in [("Conversas", 9), ("Reuniões", 2)] {
            m.mudarMinimo(de: pasta, para: minimo, trazendo: m.semPasta(aPartirDe: 1, para: nil))
            #expect(m.feito?.texto == "macOS didn’t allow changing Conversas" && m.pastas.map(\.minimo) == [2, nil])
            conferir(m, "trancada, \(pasta)")
        }
        #expect(chflags(b.local("Conversas").path, 0) == 0)
    }

    /// O que a tela promete é o que a gravação faz: com regras e tamanhos ao acaso, as que ela diz que viriam são as que chegam.
    @Test(arguments: 1...8) func promessaIgualAoQueAcontece(semente: Int) throws {
        var sorte = Sorteio(estado: UInt64(semente))
        let nomes = ["A", "B", "B/C", "D"]
        for nome in nomes { try b.criarPasta(nome) }
        let m = modelo()
        for _ in 0..<6 { m.mudarMinimo(de: nomes.randomElement(using: &sorte)!, para: Bool.random(using: &sorte) ? Int.random(in: 1...60, using: &sorte) : nil) }
        let minimos = m.todasAsPastas.compactMap(\.minimo)
        #expect(Set(minimos).count == minimos.count) // nunca duas pastas pedindo o mesmo
        var duracoes = (0..<20).map { _ in Double.random(in: 1...3600, using: &sorte) } + minimos.flatMap { [Double($0 * 60), Double($0 * 60) - 0.01] }
        duracoes.shuffle(using: &sorte)
        let chegaram = try duracoes.enumerated().map { try semSom("App", Double($0.offset), duracao: $0.element, continua: $0.element < 100 ? true : nil) }
        // As mesmas gravações, como se nenhuma pasta tivesse recebido.
        let soltas = Modelo(biblioteca: b, fase: .ouvindo, gravacoes: chegaram.map { $0.em($0.url, pasta: nil) })
        for pasta in soltas.todasAsPastas {
            let prometidas = pasta.minimo.map { soltas.semPasta(aPartirDe: $0, para: pasta.id) } ?? []
            #expect(prometidas == Set(chegaram.filter { $0.pasta == pasta.id }.map(\.id)), "semente \(semente), pasta \(pasta.id), regras \(minimos)")
        }
    }

    @Test func outroLugarDoMac() async throws {
        let g = try (0..<2).map { try semSom("App \($0)", Double($0)) }
        let fora = raiz.appendingPathExtension("fora")
        defer { try? FileManager.default.removeItem(at: fora) }
        let m = modelo()
        m.moverParaFora([g[0].id], para: fora)
        conferir(m, "saiu")
        #expect(m.gravacoes == [g[1]] && m.selecao == [g[1].id])
        #expect(m.feito?.texto == "Recording moved to \(fora.lastPathComponent)")
        #expect(try FileManager.default.contentsOfDirectory(atPath: fora.path).count == 1)
        m.desfazer() // com a leitura do disco ainda em curso
        try await ate("leu") { !m.lendo }
        conferir(m, "voltou")
        #expect(m.gravacoes == g)
        #expect(try FileManager.default.contentsOfDirectory(atPath: fora.path).isEmpty)
    }

    @Test func pastaMexidaPeloFinder() async throws {
        let g = try (0..<2).map { try semSom("App \($0)", Double($0)) }
        try b.criarPasta("Trabalho")
        let m = modelo()
        m.mover([g[0].id], para: "Trabalho")
        m.lugar = .pasta("Trabalho")
        try FileManager.default.removeItem(at: b.local("Trabalho"))
        m.recarregar() // a janela voltou para a frente
        try await ate("leu") { !m.lendo }
        conferir(m, "sumiu")
        #expect(m.lugar == .todas && m.gravacoes == [g[1]])
        m.desfazer() // o arquivo não existe mais: diz isso e não inventa nada
        try await ate("leu") { !m.lendo }
        conferir(m, "nada para desfazer")
        #expect(m.feito?.texto == "Couldn’t undo" && m.feito?.desfazer == nil)
        try FileManager.default.createDirectory(at: b.local("Do Finder/Outra"), withIntermediateDirectories: true)
        m.recarregar()
        try await ate("leu") { !m.lendo }
        conferir(m, "apareceu")
        #expect(m.todasAsPastas.map(\.id) == ["Do Finder", "Do Finder/Outra"])
        m.mover([g[1].id], para: "Do Finder/Outra")
        m.mover([m.gravacoes[0].id], para: nil)
        try FileManager.default.removeItem(at: b.local("Do Finder"))
        m.recarregar()
        try await ate("leu") { !m.lendo }
        #expect(m.pastas.isEmpty)
        m.desfazer() // a pasta em que ela estava some no Finder, e o desfazer a refaz
        conferir(m, "refeita")
        #expect(m.gravacoes[0].pasta == "Do Finder/Outra" && m.todasAsPastas.count == 2)

        // Desfazer uma mudança de pasta que o Finder já desfez de outro jeito também avisa.
        m.mover(pasta: "Do Finder/Outra", para: nil)
        try FileManager.default.moveItem(at: b.local("Outra"), to: b.local("Do Finder/Outro nome"))
        m.desfazer()
        #expect(m.feito?.texto == "Couldn’t undo")
        m.recarregar()
        try await ate("leu") { !m.lendo }
        conferir(m, "do jeito que o Finder deixou")
        #expect(m.gravacoes[0].pasta == "Do Finder/Outro nome")
    }

    @Test func soltarEmCimaDeUmaPasta() throws {
        let g = try (0..<2).map { try semSom("App \($0)", Double($0)) }
        try b.criarPasta("Trabalho/Clientes"); try b.criarPasta("Família")
        let m = modelo()
        #expect(!m.soltaram([URL(fileURLWithPath: "/etc/hosts"), FileManager.default.homeDirectoryForCurrentUser], em: "Família")) // só o que é do Graved
        #expect(m.soltaram([g[0].url], em: "Família") && m.gravacoes[0].pasta == "Família")
        #expect(m.soltaram([b.local("Família")], em: "Trabalho") && m.feito?.texto == "Família is now in Trabalho")
        conferir(m, "pasta dentro de outra")
        #expect(m.gravacoes[0].pasta == "Trabalho/Família")
        m.desfazer()
        conferir(m, "desfeito")
        #expect(m.gravacoes[0].pasta == "Família")
        _ = m.soltaram([b.local("Trabalho")], em: "Trabalho/Clientes") // dentro dela mesma não dá
        _ = m.soltaram([b.local("Trabalho")], em: "Trabalho")
        _ = m.soltaram([b.local("Família")], em: nil) // já está fora de todas
        conferir(m, "sem efeito")
        #expect(m.pastas.map(\.id) == ["Família", "Trabalho"])
        #expect(m.soltaram([b.local("Trabalho/Clientes")], em: nil) && m.feito?.texto == "Clientes is no longer in Trabalho")
        try m.criarPasta("Clientes", em: "Família")
        m.mover(pasta: "Clientes", para: "Família")
        #expect(m.feito?.texto == "There’s already a folder named Clientes there")
        conferir(m, "nome repetido")
    }

    /// Centenas de ações ao acaso. Depois de cada uma, tela e disco dizem o mesmo, e desfazer devolve tudo.
    @Test(arguments: 1...6) func acoesAoAcaso(semente: Int) throws {
        var sorte = Sorteio(estado: UInt64(semente))
        for i in 0..<14 { _ = try semSom(["Zoom", "WhatsApp", "Wispr Flow"][i % 3], Double(i * 200)) } // em dois dias
        let m = modelo(), nomes = ["Trabalho", "Família", "Clientes", "10/12", "É só isso"]
        for passo in 0..<90 {
            let pastas = m.todasAsPastas.map(\.id), umaPasta = pastas.randomElement(using: &sorte), antes = (m.gravacoes, m.pastas)
            let destino = Bool.random(using: &sorte) ? umaPasta : nil
            var acao = "", desfaz = false
            m.selecao = Set(m.dias.flatMap(\.gravacoes).map(\.id).filter { _ in Int.random(in: 0..<3, using: &sorte) == 0 })
            let havia = !m.selecao.isEmpty
            switch Int.random(in: 0..<12, using: &sorte) {
            case 0...2:
                acao = "mover \(m.selecao.count) para \(destino ?? "nenhuma")"
                desfaz = m.gravacoes.contains { m.selecao.contains($0.id) && $0.pasta != destino }
                m.mover(m.selecao, para: destino)
            case 3, 4:
                let nome = nomes.randomElement(using: &sorte)!
                acao = "criar \(nome) em \(destino ?? "nenhuma")"
                if (destino ?? "").count < 40 { try? m.criarPasta(nome, em: destino, levando: Bool.random(using: &sorte) ? m.selecao : []) }
            case 5:
                guard let umaPasta else { continue }
                let nome = nomes.randomElement(using: &sorte)!
                acao = "renomear \(umaPasta) para \(nome)"
                try? m.renomear(umaPasta, para: nome)
            case 6:
                guard let umaPasta else { continue }
                acao = "pasta \(umaPasta) para \(destino ?? "nenhuma")"
                m.mover(pasta: umaPasta, para: pastas.randomElement(using: &sorte))
                desfaz = m.pastas != antes.1
            case 7:
                guard let umaPasta else { continue }
                acao = "apagar pasta \(umaPasta)"
                m.apagar(pasta: umaPasta, comGravacoes: Bool.random(using: &sorte))
                conferir(m, "semente \(semente), passo \(passo): \(acao)", haviaEscolhida: havia)
                m.desfazer() // sempre: a Lixeira é a de quem está usando o Mac
                #expect(m.gravacoes == antes.0 && m.pastas == antes.1, "semente \(semente), passo \(passo): desfazer \(acao)")
            case 8:
                acao = "apagar \(m.selecao.count)"
                m.apagar(m.selecao)
                conferir(m, "semente \(semente), passo \(passo): \(acao)", haviaEscolhida: havia)
                guard havia else { continue } // nada foi apagado: desfazer voltaria a ação anterior
                m.desfazer()
                #expect(m.gravacoes == antes.0, "semente \(semente), passo \(passo): desfazer \(acao)")
            case 9:
                guard let umaPasta else { continue }
                let minimo = Bool.random(using: &sorte) ? Int.random(in: 1...3, using: &sorte) : nil
                acao = "\(umaPasta) recebe a partir de \(minimo ?? 0)"
                m.mudarMinimo(de: umaPasta, para: minimo)
                let minimos = m.todasAsPastas.compactMap(\.minimo)
                #expect(m.todasAsPastas.first { $0.id == umaPasta }?.minimo == minimo && Set(minimos).count == minimos.count, "semente \(semente), passo \(passo): \(acao)")
            case 10:
                m.lugar = umaPasta.map(Modelo.Lugar.pasta) ?? .semPasta
                acao = "olhar \(m.lugar)"
            default:
                m.lugar = Bool.random(using: &sorte) ? .todas : m.lugar
                m.filtro = m.apps.randomElement(using: &sorte).map(Modelo.Filtro.app) ?? .tudo
                acao = "filtrar \(m.filtro)"
            }
            conferir(m, "semente \(semente), passo \(passo): \(acao)", haviaEscolhida: havia)
            if desfaz, Bool.random(using: &sorte) {
                m.desfazer()
                conferir(m, "semente \(semente), passo \(passo): desfazer \(acao)", haviaEscolhida: havia)
                #expect(m.gravacoes == antes.0, "semente \(semente), passo \(passo): desfazer \(acao)")
            }
            #expect(m.gravacoes.count == 14)
        }
    }
}
