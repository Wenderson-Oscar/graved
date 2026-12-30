import Foundation
import Testing
@testable import Nucleo

/// Uma gravação de qualquer tamanho, sem o som: basta para saber onde ela é guardada.
private func guardar(_ segundos: Double, em b: Biblioteca, continua: Bool? = nil, depois: Double = 0) throws -> Gravacao {
    let provisorio = b.rascunhos.appendingPathComponent("\(UUID().uuidString).m4a")
    try Data("som".utf8).write(to: provisorio)
    let inicio = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 14, minute: 32, second: 5))!.addingTimeInterval(depois)
    return try b.guardar(provisorio, ficha: Ficha(inicio: inicio, taxa: 16_000, app: "Zoom", pacote: nil, duracao: segundos, continua: continua))
}

/// Uma gravação curta de verdade, guardada como o app guarda.
private func gravar(em b: Biblioteca, app: String? = "WhatsApp", depois segundos: Double = 0) throws -> Gravacao {
    let inicio = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 14, minute: 32, second: 5))!.addingTimeInterval(segundos)
    let r = try Rascunho(em: b.rascunhos, ficha: Ficha(inicio: inicio, taxa: 16_000, app: app, pacote: nil))
    try r.escrever(Som.tom(2, taxa: 16_000, volume: 0.1))
    try r.fechar(manter: 1e9)
    return try #require(try Finalizador.salvar(r.url, em: b))
}

private func mudarNome(_ g: Gravacao, para nome: String) throws -> URL {
    let url = g.url.deletingLastPathComponent().appendingPathComponent(nome)
    try FileManager.default.moveItem(at: g.url, to: url)
    return url
}

@Test(arguments: ["Trabalho", "Trabalho/Reuniões de São João", "Ligações 29:12", "🎧 Áudios", "2026"])
func vaiParaAPastaEVoltaIgual(pasta: String) throws {
    let teste = try PastaDeTeste(), b = teste.biblioteca
    let g = try gravar(em: b), som = try Data(contentsOf: g.url)
    let la = try b.mover(g, para: pasta)
    #expect(la.url.lastPathComponent == "2026-12-29 14h32m05 WhatsApp.m4a") // fora da pasta do dia, o nome leva a data
    #expect(la.pasta == pasta && la.inicio == g.inicio && la.app == g.app && la.onda == g.onda && la.duracao == g.duracao)
    #expect(b.listar() == [la]) // o que a tela guarda é o mesmo que uma leitura nova traria
    #expect(try b.mover(la, para: pasta) == la) // já está lá
    let volta = try b.mover(la, para: nil)
    #expect(volta == g && b.listar() == [g])
    #expect(try Data(contentsOf: g.url) == som)
    let datas = try FileManager.default.attributesOfItem(atPath: g.url.path)
    #expect(abs((datas[.creationDate] as! Date).timeIntervalSince(g.inicio)) < 1)
}

@Test func nuncaEscrevePorCimaDeOutra() throws {
    let teste = try PastaDeTeste(), b = teste.biblioteca
    var conteudos: Set<Data> = []
    for i in 0..<3 {
        // Três com o mesmo nome, uma de cada vez na pasta do dia.
        let g = try gravar(em: b)
        try Data("som \(i)".utf8).write(to: g.url, options: []) // conteúdo diferente em cada uma
        try Ficha(inicio: g.inicio, taxa: 16_000, app: g.app, pacote: nil).gravar(em: g.url)
        conteudos.insert(try Data(contentsOf: g.url))
        _ = try b.mover(g, para: "Trabalho")
    }
    #expect(b.conteudo("Trabalho").audios.sorted() == ["2026-12-29 14h32m05 WhatsApp 2.m4a", "2026-12-29 14h32m05 WhatsApp 3.m4a", "2026-12-29 14h32m05 WhatsApp.m4a"])
    #expect(Set(try b.listar().map { try Data(contentsOf: $0.url) }) == conteudos)
    for g in b.listar() { _ = try b.mover(g, para: nil) } // e na volta também não
    #expect(Set(try b.listar().map { try Data(contentsOf: $0.url) }) == conteudos)
    #expect(b.conteudo("2026-12-29").audios.count == 3)
    // Desfazer com o lugar já ocupado avisa em vez de apagar o que está lá.
    let todas = b.listar()
    #expect(throws: (any Error).self) { try b.levar(todas[0].url, para: todas[1].url) }
    #expect(b.listar().count == 3)
}

@Test func nomeDadoPelaPessoaFicaComoEsta() throws {
    let teste = try PastaDeTeste(), b = teste.biblioteca
    _ = try mudarNome(gravar(em: b), para: "Entrevista com a Ana.m4a")
    let la = try b.mover(b.listar()[0], para: "Entrevistas")
    #expect(la.url.lastPathComponent == "Entrevista com a Ana.m4a")
    let volta = try b.mover(la, para: nil)
    #expect(volta.url.path.hasSuffix("/2026-12-29/Entrevista com a Ana.m4a")) // volta para o dia certo pela data guardada nela
}

@Test func semFichaContinuaCertaDentroDaPasta() throws {
    let teste = try PastaDeTeste(), b = teste.biblioteca
    let g = try b.mover(gravar(em: b), para: "Trabalho")
    #expect(removexattr(g.url.path, "gravador.ficha", 0) == 0)
    let lida = try #require(b.listar().first)
    #expect(lida.app == "WhatsApp" && lida.inicio == g.inicio && lida.pasta == "Trabalho")
    #expect(try b.mover(lida, para: nil).url.path.hasSuffix("/2026-12-29/14h32m05 WhatsApp.m4a"))
}

@Test func levaParaForaETrazDeVolta() throws {
    let teste = try PastaDeTeste(), fora = try PastaDeTeste(), b = teste.biblioteca
    let g = try gravar(em: b)
    let url = try b.moverParaFora(g, para: fora.url)
    #expect(url.lastPathComponent == "2026-12-29 14h32m05 WhatsApp.m4a" && b.listar().isEmpty)
    try b.levar(url, para: g.url)
    #expect(b.listar() == [g])
}

@Test func mostraSoAsPastasDaPessoa() throws {
    let teste = try PastaDeTeste(), b = teste.biblioteca, arquivos = FileManager.default
    let solta = try gravar(em: b)
    for id in ["Trabalho/Clientes/Ana", "Trabalho/Arquivo", "família", "Aula 10", "Aula 2", ".escondida", "2026-1-5"] { try b.criarPasta(id) }
    try arquivos.createSymbolicLink(at: b.local("Trabalho/volta"), withDestinationURL: b.raiz) // sem fim, se fosse seguido
    try Data().write(to: b.raiz.appendingPathComponent("lista de compras.txt"))
    func ids(_ pastas: [Pasta]) -> [String] { pastas.flatMap { [$0.id] + ids($0.subpastas) } }
    // Na ordem do Finder, e sem a do dia, que é automática.
    #expect(ids(b.pastas()) == ["2026-1-5", "Aula 2", "Aula 10", "família", "Trabalho", "Trabalho/Arquivo", "Trabalho/Clientes", "Trabalho/Clientes/Ana"])
    #expect(b.listar() == [solta])
    // Uma pasta que alguém criou dentro da do dia aparece, para dar para chegar nela.
    try b.criarPasta("2026-12-29/Manhã")
    let dentro = try b.mover(solta, para: "2026-12-29/Manhã")
    #expect(ids(b.pastas()).prefix(1) == ["2026-1-5"] && ids(b.pastas()).contains("2026-12-29/Manhã") && b.listar() == [dentro])
}

@Test func regrasDoNomeDaPasta() throws {
    let teste = try PastaDeTeste(), b = teste.biblioteca
    try b.criarPasta("Trabalho/Clientes")
    func recusa(_ nome: String, em mae: String? = nil, atual: String? = nil) -> NomeRecusado? {
        do { _ = try b.caminho(nome, em: mae, atual: atual); return nil } catch { return error as? NomeRecusado }
    }
    #expect(recusa("") == .vazio && recusa("  \n") == .vazio && recusa("...") == .vazio && recusa(".m4a") == .vazio)
    #expect(recusa("trabalho") == .repetido && recusa(" Trabalho ") == .repetido && recusa("CLIENTES", em: "Trabalho") == .repetido)
    #expect(recusa("Clientes") == nil && recusa("Trabalho", em: "Trabalho") == nil) // em outro lugar pode
    #expect(recusa("2026-12-30") == .doDia && recusa("2026-12-30", em: "Trabalho") == nil && recusa("30/12") == nil)
    #expect(recusa("TRABALHO", atual: "Trabalho") == nil && recusa("clientes", em: "Trabalho", atual: "Trabalho/Clientes") == nil) // só mudou a caixa
    #expect(try b.caminho("Ligações 29/12", em: "Trabalho") == "Trabalho/Ligações 29:12" && Pasta.nome("Trabalho/Ligações 29:12") == "Ligações 29/12")
    #expect(try b.caminho("../../fora", em: nil) == ":..:fora") // não sai da pasta das gravações
    #expect(try b.caminho(" a:b\tc\n", em: nil) == "a-b c" && b.caminho("Aula.m4a", em: nil) == "Aula")
    try b.levar(b.local("Trabalho"), para: b.local("TRABALHO"))
    #expect(b.pastas().map(\.id) == ["TRABALHO"] && b.pastas()[0].subpastas.map(\.id) == ["TRABALHO/Clientes"])
    #expect(Pasta.contem("Trabalho", "Trabalho/Clientes") && !Pasta.contem("Trabalho", "Trabalhos") && Pasta.mae("Trabalho/Clientes") == "Trabalho" && Pasta.mae("Trabalho") == nil)
}

@Test func pastaApagadaVoltaInteira() throws {
    let teste = try PastaDeTeste(), b = teste.biblioteca
    let g = try b.mover(gravar(em: b), para: "Trabalho/Clientes"), pastas = b.pastas()
    let lixeira = try b.apagar(b.local("Trabalho"))
    #expect(b.listar().isEmpty && b.pastas().isEmpty)
    try b.levar(lixeira, para: b.local("Trabalho"))
    #expect(b.listar() == [g] && b.pastas() == pastas)
}

// MARK: A pasta que recebe sozinha

@Test func longaVaiParaAPastaQueRecebe() throws {
    let teste = try PastaDeTeste(), b = teste.biblioteca
    for id in ["Conversas", "Trabalho/Reuniões"] { try b.criarPasta(id) }
    #expect(b.pastas().emFila.allSatisfy { $0.minimo == nil } && b.quemRecebe(1e9) == nil) // sem pedir, nenhuma recebe
    try b.mudarMinimo(de: "Conversas", para: 1)
    try b.mudarMinimo(de: "Trabalho/Reuniões", para: 30)
    #expect(b.pastas().emFila.map(\.minimo) == [1, nil, 30])
    let casos: [(segundos: Double, pasta: String?)] = [(3, nil), (59.9, nil), (60, "Conversas"), (1799.9, "Conversas"), (1800, "Trabalho/Reuniões"), (3600, "Trabalho/Reuniões")]
    for (i, caso) in casos.enumerated() {
        let g = try guardar(caso.segundos, em: b, depois: Double(-100 * i))
        #expect(g.pasta == caso.pasta && g.url.deletingLastPathComponent().path == b.local(caso.pasta ?? "2026-12-29").path, "\(caso.segundos) s")
    }
    #expect(b.conteudo("Conversas").audios.sorted().last == "2026-12-29 14h28m45 Zoom.m4a") // com a data no nome, como toda gravação guardada em pasta
    #expect(b.listar().map(\.pasta) == casos.map(\.pasta)) // o aviso de "salva" e uma leitura nova dizem o mesmo
    try b.mudarMinimo(de: "Conversas", para: nil)
    #expect(try guardar(60, em: b, depois: 100).pasta == nil && b.pastas().emFila.map(\.minimo) == [nil, nil, 30])
}

/// O resto de uma gravação que passou de 1 hora fica com o começo, por curto que seja.
@Test func continuacaoFicaComOComeco() throws {
    let teste = try PastaDeTeste(), b = teste.biblioteca
    try b.criarPasta("Longas"); try b.mudarMinimo(de: "Longas", para: 60)
    let partes = try [guardar(3600, em: b), guardar(3600, em: b, continua: true, depois: 3600), guardar(4, em: b, continua: true, depois: 7200), guardar(4, em: b, depois: 9000)]
    #expect(partes.map(\.pasta) == ["Longas", "Longas", "Longas", nil])
    #expect(partes.map(\.duracao) == [3600, 3600, 4, 4] && b.listar() == partes.reversed()) // na tela, a duração é a de cada arquivo
    let antiga = Data(#"{"inicio":0,"taxa":48000,"app":"Zoom","duracao":12,"onda":[1,2]}"#.utf8) // de antes desta novidade
    try Atributo.gravar(antiga, "gravador.ficha", em: partes[0].url)
    #expect(try #require(Ficha(de: partes[0].url)).continua == nil && b.ler(partes[0].url)?.duracaoDaConversa == 12)
}

/// O que a pasta recebe anda com ela, até pelo Finder.
@Test func oQueRecebeFicaNaPasta() throws {
    let teste = try PastaDeTeste(), b = teste.biblioteca, arquivos = FileManager.default
    try b.criarPasta("Trabalho/Reuniões"); try b.criarPasta("Outra")
    try b.mudarMinimo(de: "Trabalho/Reuniões", para: 5)
    try arquivos.moveItem(at: b.local("Trabalho/Reuniões"), to: b.local("Outra/Conversas"))
    #expect(try guardar(300, em: b).pasta == "Outra/Conversas")
    let lixeira = try b.apagar(b.local("Outra"))
    #expect(b.quemRecebe(1e9) == nil)
    #expect(try guardar(300, em: b, depois: 60).pasta == nil)
    try b.levar(lixeira, para: b.local("Outra"))
    #expect(b.quemRecebe(300) == "Outra/Conversas" && b.quemRecebe(299) == nil)
    // Um valor que não foi o app que escreveu não vale.
    for estranho in ["", "0", "61", "-5", "5.5", "cinco", "99999999999999999999"] {
        try Atributo.gravar(Data(estranho.utf8), "graved.minutos", em: b.local("Outra/Conversas"))
        #expect(b.quemRecebe(1e9) == nil, "\(estranho)")
    }
    try b.mudarMinimo(de: "Outra/Conversas", para: nil)
    try b.mudarMinimo(de: "Outra/Conversas", para: nil) // já não recebia
    #expect(throws: (any Error).self) { try b.mudarMinimo(de: "Não existe", para: 1) }
}

/// Se a pasta não aceita, a gravação fica na do dia: o que não pode é se perder.
@Test func pastaTrancadaNaoPerdeAGravacao() throws {
    let teste = try PastaDeTeste(), b = teste.biblioteca, arquivos = FileManager.default
    try b.criarPasta("Trancada"); try b.mudarMinimo(de: "Trancada", para: 1)
    try arquivos.setAttributes([.posixPermissions: 0o500], ofItemAtPath: b.local("Trancada").path)
    let g = try guardar(90, em: b)
    #expect(g.pasta == nil && g.url.path.hasSuffix("/2026-12-29/14h32m05 Zoom.m4a") && b.listar() == [g])
    try arquivos.setAttributes([.posixPermissions: 0o700], ofItemAtPath: b.local("Trancada").path)
    // Duas com o mesmo nome convivem; a mesma, salva de novo depois de uma queda, fica uma vez só.
    let la = try guardar(90, em: b, depois: 60), outra = try guardar(90, em: b, depois: 60.4), deNovo = try guardar(90, em: b, depois: 60)
    #expect([la, outra].map(\.url.lastPathComponent) == ["2026-12-29 14h33m05 Zoom.m4a", "2026-12-29 14h33m05 Zoom 2.m4a"] && deNovo == la && b.listar().count == 3)
}
