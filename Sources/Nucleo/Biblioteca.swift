import AVFoundation

/// Uma gravação pronta para ouvir.
public struct Gravacao: Identifiable, Hashable {
    public let url: URL
    /// App que usava o microfone. Nil quando ninguém usava (conversa perto do Mac).
    public let app: String?
    public let pacote: String?
    public let inicio: Date
    public let duracao: Double
    /// A mesma duração. Na continuação de uma gravação que passou de 1 hora, soma a hora de antes.
    public let duracaoDaConversa: Double
    public let onda: [UInt8]
    public let bytes: Int
    /// Pasta de quem usa onde ela foi guardada. Nil enquanto está na pasta automática do dia.
    public let pasta: String?

    public var id: URL { url }

    public init(url: URL, app: String?, pacote: String?, inicio: Date, duracao: Double, duracaoDaConversa: Double? = nil, onda: [UInt8], bytes: Int, pasta: String? = nil) {
        self.url = url
        self.app = app
        self.pacote = pacote
        self.inicio = inicio
        self.duracao = duracao
        self.duracaoDaConversa = duracaoDaConversa ?? duracao
        self.onda = onda
        self.bytes = bytes
        self.pasta = pasta
    }

    /// A mesma gravação, em outro lugar.
    public func em(_ url: URL, pasta: String?) -> Gravacao {
        Gravacao(url: url, app: app, pacote: pacote, inicio: inicio, duracao: duracao, duracaoDaConversa: duracaoDaConversa, onda: onda, bytes: bytes, pasta: pasta)
    }
}

/// A pasta das gravações: uma subpasta por dia, mais as que a pessoa criar. Arquivos .m4a comuns.
public struct Biblioteca {
    private static let semApp = (ingles: "Nearby", portugues: "Ambiente")
    /// Como se chama, na tela e no arquivo, uma gravação sem app.
    public static var nomeSemApp: String { t(semApp.ingles, semApp.portugues) }
    public static let padrao = Biblioteca(raiz: FileManager.default.urls(for: .musicDirectory, in: .userDomainMask)[0].appendingPathComponent("Graved"))

    public let raiz: URL
    var rascunhos: URL { raiz.appendingPathComponent(".em-andamento") }
    private var arquivos: FileManager { .default }

    public init(raiz: URL) { self.raiz = raiz }

    /// Cria as pastas, fechadas para outros usuários do Mac.
    public func preparar() throws {
        if !arquivos.fileExists(atPath: raiz.path) {
            try arquivos.createDirectory(at: raiz, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            // Se a pasta Música é dividida com outra conta, esta herda o acesso dela. Só ao criar: depois, quem divide é a pessoa.
            if let ninguem = acl_init(0) {
                acl_set_file(raiz.path, ACL_TYPE_EXTENDED, ninguem)
                acl_free(UnsafeMutableRawPointer(ninguem))
            }
        }
        try arquivos.createDirectory(at: rascunhos, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try arquivos.setAttributes([.posixPermissions: 0o700], ofItemAtPath: raiz.path)
    }

    /// Rascunhos que ficaram para trás quando o app fechou no meio.
    func pendentes() -> [URL] {
        let itens = (try? arquivos.contentsOfDirectory(at: rascunhos, includingPropertiesForKeys: nil)) ?? []
        return itens.filter { $0.pathExtension == Rascunho.extensao }.sorted { $0.path < $1.path }
    }

    public func espacoLivre() -> Int64 {
        let valores = try? raiz.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return valores?.volumeAvailableCapacityForImportantUsage ?? .max
    }

    // MARK: Guardar e listar

    private static func formato(_ texto: String) -> DateFormatter {
        let formato = DateFormatter()
        formato.locale = Locale(identifier: "en_US_POSIX")
        formato.dateFormat = texto
        return formato
    }
    static let dia = formato("yyyy-MM-dd")
    private static let hora = formato("HH'h'mm'm'ss")
    private static let diaEHora = formato("yyyy-MM-dd HH'h'mm'm'ss")

    /// O formato aceita "2026-1-5"; as pastas automáticas são sempre "2026-01-05".
    static func eDia(_ nome: String) -> Bool { dia.date(from: nome).map(dia.string) == nome }
    static func eHora(_ nome: String) -> Bool { hora.date(from: nome).map(hora.string) == nome }

    /// Separa "2026-12-29 14h32m05 WhatsApp" em dia e resto. Dentro da pasta do dia, o dia é o nome dela.
    static func partes(_ url: URL) -> (dia: String?, resto: String) {
        let nome = url.deletingPathExtension().lastPathComponent
        let comeco = String(nome.prefix(10)), resto = nome.dropFirst(10)
        if resto.first == " ", eDia(comeco) { return (comeco, String(resto.dropFirst())) }
        let mae = url.deletingLastPathComponent().lastPathComponent
        return (eDia(mae) ? mae : nil, nome)
    }

    /// Ex.: 2026-12-29/14h32m05 WhatsApp.m4a, ou Reuniões/2026-12-29 14h32m05 WhatsApp.m4a se a pasta recebe as deste tamanho.
    func guardar(_ provisorio: URL, ficha: Ficha) throws -> Gravacao {
        try ficha.gravar(em: provisorio)
        try arquivos.setAttributes([.creationDate: ficha.inicio, .modificationDate: ficha.inicio.addingTimeInterval(ficha.duracao)],
                                   ofItemAtPath: provisorio.path)
        let dia = Self.dia.string(from: ficha.inicio)
        let nome = Self.hora.string(from: ficha.inicio) + " " + String((ficha.app ?? Self.nomeSemApp).prefix(60))
        // Se a pasta não aceitar (trancada, ou apagada neste instante), a gravação fica na do dia. Perder é que não pode.
        if let pasta = quemRecebe(ficha.duracaoDaConversa), let gravacao = try? colocar(provisorio, ficha, em: local(pasta), nome: dia + " " + nome, pasta: pasta) {
            return gravacao
        }
        let doDia = raiz.appendingPathComponent(dia)
        try arquivos.createDirectory(at: doDia, withIntermediateDirectories: true)
        return try colocar(provisorio, ficha, em: doDia, nome: nome, pasta: nil)
    }

    private func colocar(_ provisorio: URL, _ ficha: Ficha, em local: URL, nome: String, pasta: String?) throws -> Gravacao {
        var destino = local.appendingPathComponent(nome + ".m4a")
        var n = 2
        while arquivos.fileExists(atPath: destino.path) {
            // Mesmo começo: é a mesma gravação, de uma tentativa que caiu no meio. Fica a nova.
            if Ficha(de: destino)?.inicio == ficha.inicio {
                try arquivos.removeItem(at: destino)
                break
            }
            destino = local.appendingPathComponent("\(nome) \(n).m4a")
            n += 1
        }
        try arquivos.moveItem(at: provisorio, to: destino)
        guard let gravacao = ler(destino, pasta: pasta) else { throw CocoaError(.fileReadUnknown) }
        return gravacao
    }

    /// Todas as gravações, em qualquer pasta, da mais nova para a mais antiga.
    public func listar() -> [Gravacao] {
        func todas(em pasta: String?) -> [Gravacao] {
            let aqui = conteudo(pasta), url = local(pasta)
            let dona = pasta.flatMap { Self.eDia($0) ? nil : $0 }
            return aqui.audios.compactMap { ler(url.appendingPathComponent($0), pasta: dona) }
                + aqui.pastas.flatMap { todas(em: Self.juntar(pasta, $0)) }
        }
        return todas(em: nil).sorted { $0.inicio > $1.inicio }
    }

    /// Os nomes do que há numa pasta, sem os escondidos. Atalhos não contam: um que apontasse para cima não acabaria nunca.
    func conteudo(_ pasta: String?) -> (audios: [String], pastas: [String]) {
        let url = local(pasta)
        let nomes = ((try? arquivos.contentsOfDirectory(atPath: url.path)) ?? []).filter { !$0.hasPrefix(".") }
        return (nomes.filter { $0.hasSuffix(".m4a") }, nomes.filter {
            !$0.hasSuffix(".m4a") && (try? url.appendingPathComponent($0).resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
        })
    }

    func ler(_ url: URL, pasta: String? = nil) -> Gravacao? {
        // Só arquivo comum: abrir um canal entre programas com nome de gravação esperaria para sempre.
        guard let valores = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]), valores.isRegularFile == true else { return nil }
        let bytes = valores.fileSize ?? 0
        if let ficha = Ficha(de: url) {
            return Gravacao(url: url, app: ficha.app, pacote: ficha.pacote, inicio: ficha.inicio, duracao: ficha.duracao, duracaoDaConversa: ficha.duracaoDaConversa,
                            onda: ficha.onda, bytes: bytes, pasta: pasta)
        }
        // Sem ficha (arquivo que passou por outro serviço): usa o nome e o próprio áudio.
        guard let audio = try? AVAudioFile(forReading: url) else { return nil }
        let duracao = Double(audio.length) / audio.processingFormat.sampleRate
        guard (0...1e9).contains(duracao) else { return nil } // com defeito: um tempo sem fim derrubaria o app toda vez que ele abrisse
        let (dia, resto) = Self.partes(url)
        let horaENome = resto.split(separator: " ", maxSplits: 1).map(String.init)
        let inicio = dia.flatMap { Self.diaEHora.date(from: $0 + " " + (horaENome.first ?? "")) }
        let criado = (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate
        let nome = inicio == nil ? url.deletingPathExtension().lastPathComponent : horaENome.last
        return Gravacao(url: url, app: nome == Self.semApp.ingles || nome == Self.semApp.portugues ? nil : nome, pacote: nil, inicio: inicio ?? criado ?? .distantPast,
                        duracao: duracao, onda: [], bytes: bytes, pasta: pasta)
    }

    // MARK: Apagar e desfazer

    /// Manda uma gravação ou uma pasta para a Lixeira e diz onde ficou, para poder desfazer.
    public func apagar(_ url: URL, tentativas: Int = 10) throws -> URL {
        var lixeira: NSURL?
        do {
            try arquivos.trashItem(at: url, resultingItemURL: &lixeira)
        } catch where tentativas > 1 && (error as NSError).underlyingErrors.contains(where: { ($0 as NSError).code == fBsyErr }) {
            usleep(20_000) // outro programa está usando a Lixeira neste instante
            return try apagar(url, tentativas: tentativas - 1)
        }
        return (lixeira as URL?) ?? url
    }

    /// Leva um arquivo ou uma pasta para um lugar exato: o de antes, ao desfazer, ou o novo, ao mudar a pasta de nome.
    public func levar(_ agora: URL, para destino: URL) throws {
        try arquivos.createDirectory(at: destino.deletingLastPathComponent(), withIntermediateDirectories: true)
        try arquivos.moveItem(at: agora, to: destino)
    }
}
