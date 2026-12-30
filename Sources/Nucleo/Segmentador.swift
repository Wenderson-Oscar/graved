import Foundation

/// Um pedaço curto de som (cerca de 0,1 s) vindo do microfone.
struct Bloco: Equatable {
    var inicio: Double // segundos, no relógio do macOS
    let taxa: Double // amostras por segundo
    let amostras: [Float]
    var duracao: Double { Double(amostras.count) / taxa }
    var fim: Double { inicio + duracao }
}

/// Decide onde cada gravação começa e termina. Só regra, sem áudio nem arquivo.
///
/// - Um app usando o microfone: grava tudo, do começo ao fim do uso, com ou sem voz.
/// - Nenhum app usando: grava enquanto houver voz e encerra depois de um silêncio.
struct Segmentador {
    struct Regras {
        /// Silêncio que encerra uma gravação feita sem app.
        var esperaDaVoz = 30.0
        /// Tempo que espera o app voltar (ditados seguidos, ligação que reconecta).
        var esperaDoApp = 5.0
        /// Quanto guarda de antes, para não cortar o começo da frase.
        var antes = 2.0
        /// Quanto sobra depois da última voz.
        var depois = 2.0
        /// Gravação longa continua num arquivo novo, sem perder nada entre um e outro.
        var maximo = 3600.0
        /// Ligado: voz sem nenhum app usando o microfone não abre gravação.
        var soComApp = false
    }

    enum Acao: Equatable {
        /// `continua`: é o resto da anterior, que chegou ao tamanho máximo.
        case abrir(inicio: Double, app: String?, continua: Bool = false)
        case escrever(Bloco)
        case fechar(ate: Double, guardar: Bool)
    }

    private struct Aberta {
        let inicio: Double
        let app: String?
        /// Última vez que valeu a pena gravar: o app em uso ou a voz ouvida.
        var interesse: Double
        let interesseInicial: Double
        var ouviuVoz = false
    }

    var regras = Regras()
    private var aberta: Aberta?
    private var memoria: [Bloco] = []

    var gravando: Bool { aberta != nil }
    /// App da gravação aberta (nil também quando é gravação sem app).
    var app: String? { aberta?.app }

    mutating func receber(_ bloco: Bloco, apps: [String], voz: ClosedRange<Double>?) -> [Acao] {
        memoria.append(bloco)
        memoria.removeAll { $0.fim <= bloco.fim - regras.antes - 4 }
        var acoes: [Acao] = []

        if let atual = aberta {
            let continua = atual.app.map(apps.contains) ?? false
            if !continua, let novo = apps.first {
                // Um app abriu o microfone: a gravação dele é separada.
                let corte = max(atual.inicio, bloco.inicio - regras.antes)
                acoes += fechar(ate: corte) + abrir(novo, desde: corte, interesse: bloco.inicio)
            } else if atual.app != nil, apps.isEmpty, !regras.soComApp, let voz, voz.lowerBound > atual.interesse + 0.5 {
                // O app soltou o microfone e a conversa continuou fora dele.
                let corte = max(atual.interesse, voz.lowerBound - regras.antes)
                acoes += fechar(ate: corte) + abrir(nil, desde: corte, interesse: voz.upperBound)
            } else {
                acoes.append(.escrever(bloco))
            }
        } else if let app = apps.first {
            acoes += abrir(app, desde: bloco.inicio - regras.antes, interesse: bloco.inicio)
        } else if let voz, !regras.soComApp {
            acoes += abrir(nil, desde: voz.lowerBound - regras.antes, interesse: voz.upperBound)
        }

        guard var atual = aberta else { return acoes }
        if voz != nil { atual.ouviuVoz = true }
        if let app = atual.app {
            if apps.contains(app) { atual.interesse = bloco.fim }
        } else if let voz {
            atual.interesse = max(atual.interesse, voz.upperBound)
        }
        aberta = atual

        let espera = atual.app == nil ? regras.esperaDaVoz : regras.esperaDoApp
        if bloco.fim - atual.interesse >= espera {
            acoes += fechar(ate: bloco.fim)
        } else if bloco.fim - atual.inicio >= regras.maximo {
            acoes.append(.fechar(ate: bloco.fim, guardar: true))
            aberta = Aberta(inicio: bloco.fim, app: atual.app, interesse: atual.interesse, interesseInicial: atual.interesse, ouviuVoz: true)
            acoes.append(.abrir(inicio: bloco.fim, app: atual.app, continua: true))
        }
        return acoes
    }

    /// Encerra agora (pausa, troca de microfone, repouso do Mac).
    mutating func encerrar() -> [Acao] {
        let fim = memoria.last?.fim ?? 0
        memoria = []
        return aberta == nil ? [] : fechar(ate: fim)
    }

    /// Acerta o relógio. Só vale sem gravação aberta.
    mutating func deslocar(_ segundos: Double) {
        for i in memoria.indices { memoria[i].inicio += segundos }
    }

    private mutating func abrir(_ app: String?, desde: Double, interesse: Double) -> [Acao] {
        let guardados = memoria.filter { $0.fim > desde + 0.001 }
        guard let primeiro = guardados.first else { return [] }
        aberta = Aberta(inicio: primeiro.inicio, app: app, interesse: interesse, interesseInicial: interesse)
        return [.abrir(inicio: primeiro.inicio, app: app)] + guardados.map(Acao.escrever)
    }

    private mutating func fechar(ate limite: Double) -> [Acao] {
        guard let atual = aberta else { return [] }
        aberta = nil
        // Um app que só encostou no microfone, sem ninguém falar, não é uma gravação.
        let encostou = atual.app != nil && !atual.ouviuVoz && atual.interesse - atual.interesseInicial < 1.5
        return [.fechar(ate: min(limite, atual.interesse + regras.depois), guardar: !encostou)]
    }
}
