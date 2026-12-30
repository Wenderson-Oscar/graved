import Foundation

/// Uma pasta criada por quem usa. É uma pasta comum do Mac, dentro da pasta das gravações.
public struct Pasta: Identifiable, Hashable {
    /// Caminho a partir da pasta das gravações: "Trabalho/Clientes".
    public let id: String
    public let subpastas: [Pasta]
    /// Recebe sozinha as gravações novas a partir deste tamanho, em minutos. Nil: só entra o que a pessoa colocar.
    public let minimo: Int?
    /// Até 60: depois de 1 hora, a gravação continua em outro arquivo.
    public static let minimos = 1...60

    public var nome: String { Self.nome(id) }

    /// "Trabalho/Clientes" → "Clientes". A barra que a pessoa digita vira dois-pontos no disco, como no Finder.
    public static func nome(_ id: String) -> String {
        (id.split(separator: "/").last.map(String.init) ?? id).replacingOccurrences(of: ":", with: "/")
    }

    /// "Trabalho/Clientes" → "Trabalho". Nil quando a pasta não está dentro de outra.
    public static func mae(_ id: String) -> String? {
        id.lastIndex(of: "/").map { String(id[..<$0]) }
    }

    /// Se `id` é a própria pasta ou está em qualquer nível dentro dela.
    public static func contem(_ pasta: String, _ id: String) -> Bool {
        id == pasta || id.hasPrefix(pasta + "/")
    }
}

extension [Pasta] {
    /// Todas, cada uma seguida das suas subpastas.
    public var emFila: [Pasta] { flatMap { [$0] + $0.subpastas.emFila } }
}

/// Por que um nome não serve para uma pasta.
public enum NomeRecusado: Error {
    case vazio, repetido
    /// Nome de data no primeiro nível: é o das pastas automáticas de cada dia.
    case doDia
}

extension Biblioteca {
    public func local(_ pasta: String?) -> URL {
        pasta.map { raiz.appendingPathComponent($0, isDirectory: true) } ?? raiz
    }

    /// As pastas de quem usa, com as subpastas dentro, na ordem do Finder.
    /// As de cada dia são automáticas e ficam de fora, a menos que alguém tenha criado outras dentro delas.
    public func pastas(em mae: String? = nil) -> [Pasta] {
        conteudo(mae).pastas.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.compactMap { nome in
            let id = Self.juntar(mae, nome)
            let pasta = Pasta(id: id, subpastas: pastas(em: id), minimo: minimo(de: id))
            return Self.eDia(id) && pasta.subpastas.isEmpty ? nil : pasta
        }
    }

    // MARK: Criar e mudar

    /// O caminho que a pasta teria, se o nome servir. `atual` é a pasta que está mudando de nome.
    public func caminho(_ nome: String, em mae: String?, atual: String? = nil) throws -> String {
        let semQuebras = String(String.UnicodeScalarView(nome.unicodeScalars.map { $0.properties.generalCategory == .control ? " " : $0 }))
        let limpo = semQuebras.replacingOccurrences(of: ":", with: "-").replacingOccurrences(of: "/", with: ":")
            .replacingOccurrences(of: #"(\.m4a\s*)+$"#, with: "", options: .regularExpression) // terminando assim, passaria por gravação
            .trimmingCharacters(in: .whitespaces)
            .drop { $0 == "." || $0 == " " } // começando com ponto, ficaria escondida
        guard !limpo.isEmpty else { throw NomeRecusado.vazio }
        let id = Self.juntar(mae, String(limpo))
        guard !Self.eDia(id) else { throw NomeRecusado.doDia }
        // Só trocar maiúscula por minúscula não é repetir.
        let mesma = atual.map { $0.compare(id, options: .caseInsensitive) == .orderedSame } ?? false
        guard mesma || !FileManager.default.fileExists(atPath: local(id).path) else { throw NomeRecusado.repetido }
        return id
    }

    public func criarPasta(_ id: String) throws {
        try FileManager.default.createDirectory(at: local(id), withIntermediateDirectories: true)
    }

    // MARK: Receber sozinha

    /// Grudado na própria pasta: continua valendo se ela mudar de nome ou de lugar, até pelo Finder, e vai com ela para a Lixeira.
    private static let atributo = "graved.minutos"

    public func mudarMinimo(de pasta: String, para minutos: Int?) throws {
        try Atributo.gravar(minutos.map { Data("\($0)".utf8) }, Self.atributo, em: local(pasta))
    }

    private func minimo(de pasta: String) -> Int? {
        guard let dados = Atributo.ler(Self.atributo, de: local(pasta)), let minutos = Int(String(decoding: dados, as: UTF8.self)) else { return nil }
        return Pasta.minimos.contains(minutos) ? minutos : nil
    }

    /// A pasta de uma gravação nova deste tamanho. Se mais de uma serve, a que pede mais minutos.
    func quemRecebe(_ segundos: Double) -> String? {
        pastas().emFila.filter { $0.minimo.map { segundos >= Double($0 * 60) } ?? false }.max { $0.minimo! < $1.minimo! }?.id
    }

    // MARK: Mover gravações

    /// Leva a gravação para uma pasta; nil devolve à do dia. Nunca escreve por cima de outra.
    public func mover(_ gravacao: Gravacao, para pasta: String?) throws -> Gravacao {
        guard gravacao.pasta != pasta else { return gravacao }
        let nome = nomeCompleto(gravacao)
        let url = if let pasta {
            try levar(gravacao.url, para: local(pasta), nome: nome.dia + nome.resto)
        } else {
            try levar(gravacao.url, para: raiz.appendingPathComponent(nome.data), nome: nome.resto)
        }
        return gravacao.em(url, pasta: pasta)
    }

    /// Leva a gravação para um lugar do Mac fora da pasta das gravações.
    public func moverParaFora(_ gravacao: Gravacao, para destino: URL) throws -> URL {
        let nome = nomeCompleto(gravacao)
        return try levar(gravacao.url, para: destino, nome: nome.dia + nome.resto)
    }

    /// Na pasta do dia o nome só tem a hora ("14h32m05 WhatsApp"). Fora dela leva a data junto,
    /// para continuar dizendo tudo sozinho. Nome dado por quem usa fica como está.
    private func nomeCompleto(_ gravacao: Gravacao) -> (data: String, dia: String, resto: String) {
        let partes = Self.partes(gravacao.url)
        let data = partes.dia ?? Self.dia.string(from: gravacao.inicio)
        guard Self.eHora(String(partes.resto.prefix(8))) else {
            return (data, "", gravacao.url.deletingPathExtension().lastPathComponent)
        }
        return (data, data + " ", partes.resto)
    }

    private func levar(_ url: URL, para pasta: URL, nome: String) throws -> URL {
        let arquivos = FileManager.default
        try arquivos.createDirectory(at: pasta, withIntermediateDirectories: true)
        var destino = pasta.appendingPathComponent(nome + ".m4a"), n = 2
        while arquivos.fileExists(atPath: destino.path) {
            destino = pasta.appendingPathComponent("\(nome) \(n).m4a")
            n += 1
        }
        try arquivos.moveItem(at: url, to: destino)
        return destino
    }

    static func juntar(_ mae: String?, _ nome: String) -> String { mae.map { "\($0)/\(nome)" } ?? nome }
}
