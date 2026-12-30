import AVFoundation
import os

/// O gravador: escolhe o microfone, ouve, decide o que guardar e salva.
public final class Motor {
    public enum Fase: Equatable {
        case pausado
        /// O aviso do macOS está na tela, esperando resposta.
        case pedindoPermissao
        case semPermissao
        case semMicrofone
        /// Disco quase cheio ou pasta que não aceita gravação.
        case semDisco
        /// Microfone fechado até algum app usar (modo "só com app").
        case esperandoApp
        case ouvindo
        case gravando(app: String?, pacote: String?, desde: Date)
    }

    public enum Aviso {
        case fase(Fase)
        case salvando(Int)
        case salva(Gravacao)
    }

    /// Só mensagens técnicas, em inglês: outros programas leem o registro do macOS, então nada de nome de app nem de arquivo.
    private static let registro = Logger(subsystem: "local.graved", category: "motor")
    private static func codigo(_ erro: Error) -> String { "\((erro as NSError).domain) \((erro as NSError).code)" }
    private static let espacoMinimo: Int64 = 2_000_000_000

    private let biblioteca: Biblioteca
    private let avisar: (Aviso) -> Void
    private let fila = DispatchQueue(label: "graved.motor", qos: .userInitiated)
    private let filaDeSalvar = DispatchQueue(label: "graved.salvar", qos: .utility)

    // Relógio que continua andando com o Mac em repouso. Os testes usam um de mentira.
    var agora: () -> Double = { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9 }
    var data: () -> Date = { Date() }
    /// Falso quando o Mac está com outra conta na frente (troca rápida de usuário).
    var naFrente: () -> Bool = { (CGSessionCopyCurrentDictionary() as? [String: Any])?[kCGSessionOnConsoleKey as String] as? Bool ?? true }

    private let microfone = Microfone()
    private var temporizador: DispatchSourceTimer?
    private var vigias: [Vigia] = []
    private var atividade: NSObjectProtocol?
    private var ligado = false
    private var permitido = false
    private var conferencias = 0
    private var discoFalhou = false
    private var ligacao = 0 // aumenta a cada troca de microfone; som atrasado do anterior é ignorado

    private var idsVistos: [AudioObjectID] = []
    private var dispositivos: [Dispositivo] = []
    private var apps: [AppNoMicrofone] = []
    private var segmentador = Segmentador()
    private var detector: DetectorDeVoz?
    private var proximo = 0.0 // quando começa o próximo bloco
    private var ultimoSom = 0.0
    private var ignorarVoz = false

    private var rascunho: Rascunho?
    private var inicioDoRascunho = 0.0
    private var gravando: Fase?
    private var fase: Fase?
    private var salvando = 0

    public init(biblioteca: Biblioteca, avisar: @escaping (Aviso) -> Void) {
        self.biblioteca = biblioteca
        self.avisar = avisar
    }

    // MARK: Comandos

    /// Salva o que ficou para trás da última vez. Chamar uma vez, ao abrir o app.
    public func recuperar() {
        fila.async { [self] in
            do { try biblioteca.preparar() } catch { Self.registro.error("folder: \(Self.codigo(error), privacy: .public)") }
            biblioteca.pendentes().forEach(salvar)
        }
    }

    public func ligar() {
        fila.async { [self] in
            guard !ligado else { return }
            ligado = true
            conferencias = 0
            atividade = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Listening to the microphone")
            let novo = DispatchSource.makeTimerSource(queue: fila)
            novo.schedule(deadline: .now(), repeating: 1, leeway: .milliseconds(100))
            novo.setEventHandler { [weak self] in self?.conferir() }
            novo.resume()
            temporizador = novo
        }
    }

    public func pausar() {
        fila.async { [self] in parar(); mudar(.pausado) }
    }

    /// Grava só enquanto algum app usa o microfone.
    public func usarSoComApp(_ sim: Bool) {
        fila.async { [self] in
            segmentador.regras.soComApp = sim
            if sim, segmentador.gravando, segmentador.app == nil { executar(segmentador.encerrar()) }
            if ligado { conferir() }
        }
    }

    /// Enquanto uma gravação toca no alto-falante, a voz ouvida é dela: não vira outra gravação.
    public func ignorarVoz(_ sim: Bool) {
        fila.async { self.ignorarVoz = sim }
    }

    /// Para tudo e avisa quando terminou de salvar.
    public func encerrar(_ pronto: @escaping () -> Void) {
        fila.async { [self] in
            parar()
            filaDeSalvar.async(execute: pronto)
        }
    }

    private func parar() {
        ligado = false
        temporizador?.cancel()
        temporizador = nil
        vigias = []
        idsVistos = []
        fecharMicrofone()
        apps = []
        if let atividade { ProcessInfo.processInfo.endActivity(atividade) }
        atividade = nil
    }

    // MARK: Qual microfone, qual app

    private func conferir() {
        guard ligado else { return }
        guard naFrente() else {
            // Quem fala perto do Mac agora é outra pessoa, na conta dela.
            fecharMicrofone()
            return mudar(.esperandoApp)
        }
        if !permitido {
            // Sem permissão o macOS entrega silêncio, sem erro nenhum.
            let resposta = AVCaptureDevice.authorizationStatus(for: .audio)
            permitido = resposta == .authorized
            guard permitido else { return mudar(resposta == .notDetermined ? .pedindoPermissao : .semPermissao) }
        }
        if conferencias % 10 == 0 { discoFalhou = !discoAceitaGravar() } // a cada 10 s
        conferencias += 1
        guard !discoFalhou else {
            fecharMicrofone()
            return mudar(.semDisco)
        }

        // O app que já está sendo gravado vem primeiro: a gravação não pula de um para outro.
        let atual = segmentador.app
        apps = AppNoMicrofone.agora().sorted { a, b in a.nome == atual && b.nome != atual }
        let ids = Dispositivo.ids()
        if ids != idsVistos {
            idsVistos = ids
            dispositivos = Dispositivo.todos()
            vigiar(dispositivos.map(\.id))
        }

        if segmentador.regras.soComApp, apps.isEmpty, !segmentador.gravando {
            fecharMicrofone()
            return mudar(.esperandoApp)
        }
        guard let escolhido = Dispositivo.escolher(emUso: apps.flatMap(\.microfones), temApp: !apps.isEmpty,
                                                       padrao: Dispositivo.padrao(), entre: dispositivos) else {
            fecharMicrofone()
            return mudar(.semMicrofone)
        }
        let trocou = escolhido.id != microfone.dispositivo?.id || Microfone.taxaAtual(escolhido.id) != microfone.taxa
        if trocou || agora() - ultimoSom > 3 {
            fecharMicrofone()
            podeDormir(true)
            do {
                ligacao += 1
                let esta = ligacao
                try microfone.ligar(escolhido) { [weak self] amostras, taxa in
                    // A hora vale na captura: com o Mac sobrecarregado, o bloco pode esperar na fila.
                    guard let self else { return }
                    let quando = self.agora()
                    self.fila.async {
                        guard self.ligacao == esta, self.microfone.dispositivo != nil else { return }
                        self.chegou(amostras, taxa: taxa, quando: quando)
                    }
                }
                ultimoSom = agora()
                Self.registro.notice("\(escolhido.embutido ? "built-in" : "external", privacy: .public) microphone at \(Int(self.microfone.taxa)) Hz")
            } catch {
                Self.registro.error("microphone did not open: \((error as? Microfone.Falha)?.codigo ?? 0)")
                return mudar(.semMicrofone)
            }
        }
        publicar()
    }

    private func discoAceitaGravar() -> Bool {
        do { try biblioteca.preparar() } catch { return false }
        return biblioteca.espacoLivre() >= Self.espacoMinimo && FileManager.default.isWritableFile(atPath: biblioteca.rascunhos.path)
    }

    /// Reage na hora em que um app abre um microfone que estava fechado, sem esperar a próxima volta.
    /// (No que já está aberto não precisa: os segundos guardados cobrem o atraso.)
    private func vigiar(_ ids: [AudioObjectID]) {
        vigias = ids.map { id in
            Vigia(id, kAudioDevicePropertyDeviceIsRunningSomewhere, na: fila) { [weak self] in
                self?.conferir()
                self?.fila.asyncAfter(deadline: .now() + 0.1) { self?.conferir() }
            }
        }
    }

    private func fecharMicrofone() {
        microfone.desligar()
        executar(segmentador.encerrar())
        detector = nil
    }

    // MARK: Som

    func chegou(_ amostras: [Float], taxa: Double, quando: Double) {
        ultimoSom = quando
        let real = ultimoSom - Double(amostras.count) / taxa
        let diferenca = real - proximo
        if detector?.taxa != taxa || abs(diferenca) > 2 {
            // Primeira vez, outro microfone ou volta do repouso.
            executar(segmentador.encerrar())
            detector = try? DetectorDeVoz(taxa: taxa, inicio: real)
            proximo = real
        } else if !segmentador.gravando, abs(diferenca) > 0.25 {
            segmentador.deslocar(diferenca)
            detector?.deslocar(diferenca)
            proximo = real
        }
        let bloco = Bloco(inicio: proximo, taxa: taxa, amostras: amostras)
        proximo = bloco.fim
        let voz = detector?.ouvir(bloco)
        executar(segmentador.receber(bloco, apps: apps.map(\.nome), voz: ignorarVoz ? nil : voz))
        publicar()
    }

    private func executar(_ acoes: [Segmentador.Acao]) {
        for acao in acoes {
            do {
                switch acao {
                case let .abrir(inicio, app, continua):
                    try biblioteca.preparar() // a pasta pode ter sido apagada no Finder
                    let pacote = apps.first { $0.nome == app }?.pacote
                    let quando = data().addingTimeInterval(inicio - agora())
                    rascunho = try Rascunho(em: biblioteca.rascunhos, ficha: Ficha(inicio: quando, taxa: detector?.taxa ?? 48_000, app: app, pacote: pacote, continua: continua ? true : nil))
                    inicioDoRascunho = inicio
                    gravando = .gravando(app: app, pacote: pacote, desde: quando)
                    podeDormir(false)
                case let .escrever(bloco):
                    try rascunho?.escrever(bloco.amostras)
                case let .fechar(ate, guardar):
                    gravando = nil
                    podeDormir(true)
                    guard let pronto = rascunho else { continue }
                    rascunho = nil
                    try pronto.fechar(manter: ate - inicioDoRascunho)
                    if guardar { salvar(pronto.url) } else { try FileManager.default.removeItem(at: pronto.url) }
                }
            } catch {
                Self.registro.error("recording: \(Self.codigo(error), privacy: .public)")
                discoFalhou = true
                conferencias = 1 // mostra o problema e tenta de novo em 10 s
            }
        }
    }

    /// Ouvindo, o Mac pode entrar em repouso normalmente. Gravando, não: cortaria a conversa.
    private func podeDormir(_ sim: Bool) {
        Hal.mudar(Hal.sistema, kAudioHardwarePropertySleepingIsAllowed, para: UInt32(sim ? 1 : 0))
    }

    private func salvar(_ rascunho: URL) {
        salvando += 1
        avisar(.salvando(salvando))
        filaDeSalvar.async { [self] in
            let gravacao: Gravacao? = autoreleasepool {
                do { return try Finalizador.salvar(rascunho, em: biblioteca) } catch {
                    // O rascunho continua no disco e é tentado de novo quando o app abrir.
                    Self.registro.error("saving: \(Self.codigo(error), privacy: .public)")
                    return nil
                }
            }
            fila.async { [self] in
                salvando -= 1
                if let gravacao { avisar(.salva(gravacao)) }
                avisar(.salvando(salvando))
            }
        }
    }

    // MARK: Avisos

    private func publicar() {
        mudar(gravando ?? .ouvindo)
    }

    private func mudar(_ nova: Fase) {
        guard nova != fase else { return }
        fase = nova
        avisar(.fase(nova))
    }

    /// Espera tudo que já foi pedido terminar (testes).
    func esperar() {
        fila.sync {}
        filaDeSalvar.sync {}
        fila.sync {}
    }

    func naFila(_ trabalho: (Motor) -> Void) { fila.sync { trabalho(self) } }
    func tamanhoMaximo(_ segundos: Double) { segmentador.regras.maximo = segundos }
    func fingirApps(_ novos: [AppNoMicrofone]) { fila.sync { apps = novos } }
}
