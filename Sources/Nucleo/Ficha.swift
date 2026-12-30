import Foundation

/// O que o app lembra de cada gravação. Vai grudada no próprio arquivo de áudio
/// (atributo estendido): não existe um banco de dados que possa se perder dele.
struct Ficha: Codable, Equatable {
    var inicio: Date
    var taxa: Double
    var app: String?
    var pacote: String?
    var duracao = 0.0
    /// Desenho do som, de 0 a 100, para a tela.
    var onda: [UInt8] = []
    /// É a continuação de uma gravação que passou de 1 hora.
    var continua: Bool?

    /// O que conta para escolher a pasta: a continuação, por curta que seja, leva a hora de antes e fica junto do começo.
    var duracaoDaConversa: Double { duracao + (continua == true ? 3600 : 0) }
}

extension Ficha {
    /// Nome de quando o app se chamava Gravador. Não muda: é o que está grudado nas gravações que já existem.
    private static let atributo = "gravador.ficha"

    init?(de url: URL) {
        // O arquivo pode ter vindo de outra pessoa: números absurdos derrubariam o app toda vez que ele abrisse.
        guard let dados = Atributo.ler(Self.atributo, de: url), let ficha = try? JSONDecoder().decode(Ficha.self, from: dados),
              (1_000...1_000_000).contains(ficha.taxa), (0...1e9).contains(ficha.duracao) else { return nil }
        self = ficha
        app = ficha.app.map(AppNoMicrofone.limpar)
    }

    func gravar(em url: URL) throws {
        try Atributo.gravar(JSONEncoder().encode(self), Self.atributo, em: url)
    }
}
