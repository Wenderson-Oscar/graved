import AppKit
import AVFoundation
import Nucleo
import Observation
import ServiceManagement

/// O que a tela mostra e o que ela pode pedir.
@MainActor @Observable
final class Modelo {
    struct Dia: Identifiable {
        let id: Date
        let gravacoes: [Gravacao]
    }

    enum Filtro: Hashable {
        case tudo
        /// Nil é a conversa sem app.
        case app(String?)
    }

    /// O que a lista mostra: tudo, o que ainda não tem pasta, ou uma pasta.
    enum Lugar: Hashable {
        case todas, semPasta
        case pasta(String)
    }

    /// A última ação, no aviso do pé da lista. Sem `desfazer`, é só um recado.
    struct Feito {
        fileprivate let escrever: () -> String
        let desfazer: (() -> Void)?
        /// Escrito na hora de mostrar: se o idioma mudar com o aviso na tela, ele muda junto.
        var texto: String { escrever() }
    }

    /// A janelinha da pasta: para criar uma, que já pode levar gravações, trocar o nome de uma ou dizer o que ela recebe sozinha.
    struct PedidoDePasta: Identifiable {
        let id = UUID()
        var renomear: String?
        var receber: Pasta?
        var mae: String?
        var levando: Set<URL> = []
    }

    private(set) var fase: Motor.Fase = .ouvindo
    private(set) var salvando = 0
    private(set) var gravacoes: [Gravacao] = [] { didSet { agrupar() } }
    private(set) var pastas: [Pasta] = []
    private(set) var contagem: [Lugar: Int] = [:]
    private(set) var dias: [Dia] = []
    private(set) var apps: [String?] = []
    private(set) var carregou = false
    private(set) var feito: Feito? {
        didSet {
            guard !desfazeres.isUndoing else { return } // veio do menu: ele mesmo tira da fila
            desfazeres.removeAllActions()
            if feito?.desfazer != nil { desfazeres.registerUndo(withTarget: self) { $0.desfazer() } }
        }
    }
    private(set) var abreAoLigar = false

    var lugar = Lugar.todas { didSet { if lugar != oldValue { agrupar(); conferirSelecao() } } }
    /// Pastas com as subpastas recolhidas na barra lateral.
    var recolhidas: Set<String> = []
    var pedidoDePasta: PedidoDePasta?
    /// Pasta com gravações dentro, esperando a pessoa dizer o que fazer com elas.
    var pastaParaApagar: String?

    var filtro = Filtro.tudo { didSet { if filtro != oldValue { agrupar(); conferirSelecao() } } }
    var selecao: Set<URL> = [] {
        didSet {
            guard selecao != oldValue, selecao.count == 1, let escolhida = gravacoes.first(where: { selecao.contains($0.id) }) else { return }
            tocador.carregar(escolhida)
        }
    }

    /// Vem ligado: gravar conversas por perto, sem nenhum app em uso, é a pessoa que escolhe.
    private(set) var soComApp = UserDefaults.standard.object(forKey: "soComApp") as? Bool ?? true
    let tocador = Tocador()

    @ObservationIgnored let biblioteca: Biblioteca
    @ObservationIgnored let desfazeres = UndoManager()
    @ObservationIgnored private var motor: Motor?
    @ObservationIgnored private var esconderAviso: Task<Void, Never>?
    @ObservationIgnored private(set) var lendo = false
    @ObservationIgnored private var lerDeNovo = false

    init(biblioteca: Biblioteca = .padrao) {
        self.biblioteca = biblioteca
    }

    /// Estado pronto, para desenhar a tela sem gravar nada (testes).
    init(biblioteca: Biblioteca, fase: Motor.Fase, gravacoes: [Gravacao], salvando: Int = 0) {
        self.biblioteca = biblioteca
        self.fase = fase
        self.salvando = salvando
        self.gravacoes = gravacoes
        pastas = biblioteca.pastas()
        carregou = true
        agrupar()
    }

    // MARK: Gravar

    func comecar() {
        let novo = Motor(biblioteca: biblioteca) { aviso in
            DispatchQueue.main.async { MainActor.assumeIsolated { [weak self] in self?.receber(aviso) } }
        }
        motor = novo
        novo.usarSoComApp(soComApp)
        novo.recuperar()
        novo.ligar()
        tocador.aoTocar = { [weak self] tocando in self?.avisarQueToca(tocando) }
        tocador.lembrar(em: .standard)
        abreAoLigar = SMAppService.mainApp.status == .enabled
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
        }
    }

    func receber(_ aviso: Motor.Aviso) {
        switch aviso {
        case let .fase(nova): fase = nova
        case let .salvando(quantas): salvando = quantas
        case let .salva(gravacao):
            pastaMudou()
            guard carregou, !lendo else { return } // a leitura em curso já vai trazer esta
            if let repetida = gravacoes.firstIndex(where: { $0.id == gravacao.id }) {
                gravacoes[repetida] = gravacao
            } else {
                gravacoes.insert(gravacao, at: gravacoes.firstIndex { $0.inicio < gravacao.inicio } ?? gravacoes.endIndex)
            }
            if selecao.isEmpty, tocador.gravacao == nil { conferirSelecao() }
        }
    }

    var pausado: Bool { fase == .pausado }

    func alternarPausa() {
        if pausado { motor?.ligar() } else { motor?.pausar() }
    }

    func alternarSoComApp() {
        soComApp.toggle()
        UserDefaults.standard.set(soComApp, forKey: "soComApp")
        motor?.usarSoComApp(soComApp)
    }

    func alternarAbrirAoLigar() {
        let servico = SMAppService.mainApp
        let ligar = servico.status != .enabled
        if ligar { try? servico.register() } else { try? servico.unregister() }
        abreAoLigar = servico.status == .enabled
        // O macOS não deixou mudar daqui: abre a tela dos Ajustes onde isso se resolve à mão.
        if abreAoLigar != ligar { SMAppService.openSystemSettingsLoginItems() }
    }

    func abrirAjustesDoMicrofone() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
    }

    func encerrar(_ pronto: @escaping @MainActor @Sendable () -> Void) {
        guard let motor else { return pronto() }
        motor.encerrar { DispatchQueue.main.async { pronto() } }
    }

    /// Tocando no alto-falante, o microfone ouve a própria gravação: não é para gravar de novo.
    private func avisarQueToca(_ tocando: Bool) {
        if tocando {
            motor?.ignorarVoz(Dispositivo.saidaNoAltoFalante())
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                guard let self, !self.tocador.tocando else { return }
                self.motor?.ignorarVoz(false)
            }
        }
    }

    // MARK: Ouvir

    /// Lê a pasta. Se ela mudar durante a leitura, lê outra vez antes de mostrar.
    func recarregar() {
        guard !lendo else { return pastaMudou() }
        lendo = true
        let biblioteca = biblioteca
        Task {
            var lidas: (gravacoes: [Gravacao], pastas: [Pasta])
            repeat {
                lerDeNovo = false
                lidas = await Task.detached(priority: .userInitiated) { (biblioteca.listar(), biblioteca.pastas()) }.value
            } while lerDeNovo
            lendo = false
            carregou = true
            if lidas.pastas != pastas { pastas = lidas.pastas }
            if lidas.gravacoes != gravacoes { gravacoes = lidas.gravacoes }
            if let atual = tocador.gravacao, !gravacoes.contains(where: { $0.id == atual.id }) { tocador.carregar(nil) }
            if case let .pasta(id) = lugar, !todasAsPastas.contains(where: { $0.id == id }) { lugar = .todas } // sumiu pelo Finder
            conferirSelecao()
        }
    }

    private func pastaMudou() { if lendo { lerDeNovo = true } }

    func ouvir(_ gravacao: Gravacao) {
        selecao = [gravacao.id]
        tocador.carregar(gravacao)
        tocador.tocar()
    }

    func mostrarNoFinder(_ ids: Set<URL>) {
        NSWorkspace.shared.activateFileViewerSelecting(Array(ids))
    }

    private func agrupar() {
        let calendario = Calendar.current
        var porLugar = [Lugar.todas: gravacoes.count], porApp: [String?: Int] = [:]
        var novos: [Dia] = []
        var dia: Date?
        var fimDoDia = Date.distantFuture
        var itens: [Gravacao] = []
        func fechar() { if let dia, !itens.isEmpty { novos.append(Dia(id: dia, gravacoes: itens)) } }
        for gravacao in gravacoes {
            let dela = gravacao.pasta.map(Lugar.pasta) ?? .semPasta
            porLugar[dela, default: 0] += 1
            guard lugar == .todas || lugar == dela else { continue }
            porApp[gravacao.app, default: 0] += 1
            if case let .app(nome) = filtro, nome != gravacao.app { continue }
            if dia == nil || gravacao.inicio < dia! || gravacao.inicio >= fimDoDia {
                fechar()
                dia = calendario.startOfDay(for: gravacao.inicio)
                fimDoDia = calendario.date(byAdding: .day, value: 1, to: dia!)!
                itens = []
            }
            itens.append(gravacao)
        }
        fechar()
        dias = novos
        contagem = porLugar
        apps = porApp.sorted { ($0.value, $1.key ?? "") > ($1.value, $0.key ?? "") }.map(\.key)
        if case let .app(nome) = filtro, !porApp.isEmpty, porApp[nome] == nil { filtro = .tudo }
    }

    // MARK: Escolher

    /// Só fica escolhido o que está à vista: assim, apagar ou mover nunca pega o que a pessoa não está vendo.
    /// Se não sobrou nada, escolhe a vizinha do que saiu ou a primeira da lista.
    private func conferirSelecao(ou vizinha: URL? = nil) {
        let visiveis = dias.flatMap(\.gravacoes).map(\.id)
        let ficam = selecao.intersection(visiveis)
        if ficam != selecao { selecao = ficam }
        guard selecao.isEmpty, !tocador.tocando else { return } // trocar de pasta não troca o que se está ouvindo
        if let vizinha, visiveis.contains(vizinha) { selecao = [vizinha] } else { selecao = Set(visiveis.prefix(1)) }
        if selecao.isEmpty { tocador.carregar(nil) }
    }

    /// A que fica no lugar destas quando elas saem da lista. Dá para arrumar ou apagar várias em seguida.
    private func vizinha(de ids: Set<URL>) -> URL? {
        let visiveis = dias.flatMap(\.gravacoes).map(\.id)
        guard let ultima = visiveis.lastIndex(where: ids.contains) else { return nil }
        return visiveis[ultima...].first { !ids.contains($0) } ?? visiveis[..<ultima].last { !ids.contains($0) }
    }

    // MARK: Apagar

    func apagar(_ ids: Set<URL>) {
        let alvos = gravacoes.filter { ids.contains($0.id) }
        guard !alvos.isEmpty else { return }
        soltar(ids)
        let feitas = alvos.compactMap { alvo in (try? biblioteca.apagar(alvo.url)).map { (antes: alvo, agora: $0) } }
        guard !feitas.isEmpty else { return recarregar() }
        tirar(feitas.map(\.antes))
        let n = feitas.count
        avisar(n == 1 ? t("Recording moved to Trash", "Gravação na Lixeira") : t("\(n) recordings moved to Trash", "\(n) gravações na Lixeira")) { self.devolver(feitas) }
    }

    /// O arquivo vai sair do Graved: para de tocar antes.
    private func soltar(_ ids: Set<URL>) {
        guard let atual = tocador.gravacao, ids.contains(atual.id) else { return }
        tocador.pausar()
        tocador.carregar(nil)
    }

    private func tirar(_ saidas: [Gravacao]) {
        pastaMudou()
        let ids = Set(saidas.map(\.id)), proxima = vizinha(de: ids)
        gravacoes.removeAll { ids.contains($0.id) }
        conferirSelecao(ou: proxima)
    }

    // MARK: Mover para pastas

    var todasAsPastas: [Pasta] { pastas.emFila }

    /// Leva gravações para uma pasta; nil tira da pasta em que estão.
    func mover(_ ids: Set<URL>, para pasta: String?) {
        let alvos = gravacoes.filter { ids.contains($0.id) && $0.pasta != pasta }
        guard !alvos.isEmpty else { return }
        let proxima = vizinha(de: ids)
        let trocas = alvos.compactMap { alvo in (try? biblioteca.mover(alvo, para: pasta)).map { (antes: alvo, agora: $0) } }
        acompanhar(trocas)
        conferirSelecao(ou: proxima)
        avisarMudanca(trocas.map { ($0.antes, $0.agora.url) }, de: alvos.count, para: pasta.map(Pasta.nome) ?? t("No Folder", "Sem pasta"))
    }

    /// Soltaram estes arquivos em cima de uma pasta. Só entra o que já é do Graved.
    func soltaram(_ urls: [URL], em pasta: String?) -> Bool {
        let caminhos = Set(urls.map(\.standardizedFileURL.path))
        let ids = Set(gravacoes.lazy.map(\.id).filter { caminhos.contains($0.standardizedFileURL.path) })
        let arrastadas = todasAsPastas.map(\.id).filter { caminhos.contains(biblioteca.local($0).standardizedFileURL.path) }
        mover(ids, para: pasta)
        for arrastada in arrastadas { mover(pasta: arrastada, para: pasta) }
        return !ids.isEmpty || !arrastadas.isEmpty
    }

    /// Leva gravações para uma pasta do Mac fora do Graved. Elas saem da lista.
    func moverParaFora(_ ids: Set<URL>, para destino: URL) {
        let alvos = gravacoes.filter { ids.contains($0.id) }
        guard !alvos.isEmpty else { return }
        soltar(ids)
        let trocas = alvos.compactMap { alvo in (try? biblioteca.moverParaFora(alvo, para: destino)).map { (antes: alvo, agora: $0) } }
        tirar(trocas.map(\.antes))
        avisarMudanca(trocas, de: alvos.count, para: FileManager.default.displayName(atPath: destino.path))
        recarregar() // se a pasta escolhida for uma de dentro do Graved, elas continuam na lista
    }

    func escolherLugarFora(_ ids: Set<URL>) {
        let painel = NSOpenPanel()
        painel.canChooseFiles = false
        painel.canChooseDirectories = true
        painel.canCreateDirectories = true
        painel.prompt = t("Move Here", "Mover para cá")
        painel.message = ids.count == 1
            ? t("The recording leaves Graved and stays in the folder you choose.", "A gravação sai do Graved e fica na pasta que você escolher.")
            : t("The \(ids.count) recordings leave Graved and stay in the folder you choose.", "As \(ids.count) gravações saem do Graved e ficam na pasta que você escolher.")
        if painel.runModal() == .OK, let destino = painel.url { moverParaFora(ids, para: destino) }
    }

    private func avisarMudanca(_ trocas: [(antes: Gravacao, agora: URL)], de total: Int, para nome: @autoclosure @escaping () -> String) {
        guard !trocas.isEmpty else { return avisar(t("macOS didn’t allow moving to \(nome())", "O macOS não deixou mover para \(nome())")) }
        let n = trocas.count, quantas = { n == total ? "\(n)" : t("\(n) of \(total)", "\(n) de \(total)") }
        avisar(total == 1 ? t("Recording moved to \(nome())", "Gravação movida para \(nome())")
            : t("\(quantas()) recordings moved to \(nome())", "\(quantas()) gravações movidas para \(nome())")) { self.devolver(trocas) }
    }

    /// Depois que arquivos mudam de lugar, a lista, a escolha e o tocador continuam com eles.
    private func acompanhar(_ trocas: [(antes: Gravacao, agora: Gravacao)]) {
        pastaMudou()
        pastas = biblioteca.pastas()
        let novas = Dictionary(trocas.map { ($0.antes.id, $0.agora) }) { $1 }
        if let nova = tocador.gravacao.flatMap({ novas[$0.id] }) { tocador.acompanhar(nova) }
        let escolhidas = Set(selecao.map { novas[$0]?.id ?? $0 })
        gravacoes = gravacoes.map { novas[$0.id] ?? $0 }
        selecao = escolhidas
    }

    // MARK: Cuidar das pastas

    func criarPasta(_ nome: String, em mae: String?, recebendo minimo: Int? = nil, levando ids: Set<URL> = []) throws {
        let nova = try biblioteca.caminho(nome, em: mae)
        try biblioteca.criarPasta(nova)
        mostrarDentro(de: mae)
        mudarMinimo(de: nova, para: minimo, trazendo: ids)
    }

    func renomear(_ pasta: String, para nome: String) throws {
        feito = nil // o desfazer guardado aponta para o nome antigo
        try mudar(pasta, para: biblioteca.caminho(nome, em: Pasta.mae(pasta), atual: pasta))
    }

    /// Coloca uma pasta dentro de outra; nil tira de dentro da que está.
    func mover(pasta: String, para mae: String?) {
        guard Pasta.mae(pasta) != mae, !(mae.map { Pasta.contem(pasta, $0) } ?? false) else { return }
        let nome = Pasta.nome(pasta)
        do {
            let nova = try biblioteca.caminho(nome, em: mae)
            try mudar(pasta, para: nova)
            mostrarDentro(de: mae)
            let onde = Pasta.nome(mae ?? Pasta.mae(pasta) ?? "")
            avisar(mae == nil ? t("\(nome) is no longer in \(onde)", "\(nome) saiu de \(onde)") : t("\(nome) is now in \(onde)", "\(nome) agora está em \(onde)")) {
                if (try? self.mudar(nova, para: pasta)) == nil { self.avisarQueNaoDesfez() }
            }
        } catch NomeRecusado.repetido {
            avisar(t("There’s already a folder named \(nome) there", "Já existe uma pasta \(nome) ali"))
        } catch {
            avisar(t("macOS didn’t allow moving \(nome)", "O macOS não deixou mover \(nome)"))
        }
    }

    /// Vazia, vai direto para a Lixeira. Com gravações, a pessoa escolhe o que acontece com elas.
    func pedirParaApagar(pasta: String) {
        if dentro(de: pasta).isEmpty { apagar(pasta: pasta, comGravacoes: true) } else { pastaParaApagar = pasta }
    }

    func apagar(pasta: String, comGravacoes: Bool) {
        let local = biblioteca.local(pasta), nome = Pasta.nome(pasta), dela = dentro(de: pasta)
        var fora: [(antes: Gravacao, agora: Gravacao)] = []
        if comGravacoes {
            soltar(Set(dela.map(\.id)))
        } else {
            fora = dela.compactMap { g in (try? biblioteca.mover(g, para: nil)).map { (antes: g, agora: $0) } }
            acompanhar(fora)
        }
        let voltar = { self.devolver(fora.map { ($0.antes, $0.agora.url) }) }
        guard comGravacoes || fora.count == dela.count, let lixeira = try? biblioteca.apagar(local) else {
            if !fora.isEmpty { voltar() }
            return avisar(t("macOS didn’t allow deleting \(nome)", "O macOS não deixou apagar \(nome)"))
        }
        if comGravacoes { tirar(dela) }
        pastas = biblioteca.pastas()
        if case let .pasta(id) = lugar, Pasta.contem(pasta, id) { lugar = Pasta.mae(pasta).map(Lugar.pasta) ?? .todas }
        avisar(t("Folder \(nome) moved to Trash", "Pasta \(nome) na Lixeira")) {
            guard (try? self.biblioteca.levar(lixeira, para: local)) != nil else { return self.avisarQueNaoDesfez() }
            self.pastas = self.biblioteca.pastas()
            if comGravacoes { self.repor(dela, no: []) } else { voltar() }
        }
    }

    /// As gravações de uma pasta, contando as das subpastas.
    func dentro(de pasta: String) -> [Gravacao] {
        gravacoes.filter { $0.pasta.map { Pasta.contem(pasta, $0) } ?? false }
    }

    private func mudar(_ velha: String, para nova: String) throws {
        guard nova != velha else { return }
        try biblioteca.levar(biblioteca.local(velha), para: biblioteca.local(nova))
        func trocado(_ id: String) -> String { Pasta.contem(velha, id) ? nova + id.dropFirst(velha.count) : id }
        acompanhar(dentro(de: velha).map { g in
            let pasta = trocado(g.pasta!)
            return (g, g.em(biblioteca.local(pasta).appendingPathComponent(g.url.lastPathComponent), pasta: pasta))
        })
        recolhidas = Set(recolhidas.map(trocado))
        if case let .pasta(id) = lugar { lugar = .pasta(trocado(id)) }
    }

    /// Abre a pasta na barra lateral, e as de fora dela, para o que acabou de entrar aparecer.
    private func mostrarDentro(de pasta: String?) {
        var atual = pasta
        while let id = atual {
            recolhidas.remove(id)
            atual = Pasta.mae(id)
        }
    }

    // MARK: Receber sozinha

    /// A pasta passa a receber as gravações novas a partir deste tamanho; nil para de receber.
    /// Cada tamanho é de uma pasta só: se outra pedia o mesmo, ela deixa de receber. Se o macOS recusar, tudo fica como estava.
    func mudarMinimo(de pasta: String, para minimo: Int?, trazendo ids: Set<URL> = []) {
        pastaMudou()
        defer { pastas = biblioteca.pastas() }
        let antes = todasAsPastas.first { $0.id == pasta }?.minimo, outra = minimo.flatMap { quemPede($0, fora: pasta) }
        func mudou(_ id: String, para novo: Int?) -> Bool {
            if (try? biblioteca.mudarMinimo(de: id, para: novo)) != nil { return true }
            let nome = Pasta.nome(id)
            avisar(t("macOS didn’t allow changing \(nome)", "O macOS não deixou mudar \(nome)"))
            return false
        }
        guard mudou(pasta, para: minimo) else { return }
        if let outra, !mudou(outra.id, para: nil) { return _ = try? biblioteca.mudarMinimo(de: pasta, para: antes) }
        mover(ids, para: pasta)
    }

    func quemPede(_ minimo: Int, fora pasta: String?) -> Pasta? {
        todasAsPastas.first { $0.minimo == minimo && $0.id != pasta }
    }

    /// Deste tamanho em diante, as gravações vão para outra pasta, que pede mais minutos.
    func teto(de minimo: Int, fora pasta: String?) -> Int? {
        todasAsPastas.filter { $0.id != pasta }.compactMap(\.minimo).filter { $0 > minimo }.min()
    }

    /// As que já estão sem pasta e viriam para esta, se fossem gravadas agora.
    func semPasta(aPartirDe minimo: Int, para pasta: String?) -> Set<URL> {
        let tamanhos = Double(minimo * 60)..<(teto(de: minimo, fora: pasta).map { Double($0 * 60) } ?? .infinity)
        return Set(gravacoes.lazy.filter { $0.pasta == nil && tamanhos.contains($0.duracaoDaConversa) }.map(\.id))
    }

    // MARK: Desfazer

    private func avisar(_ texto: @autoclosure @escaping () -> String, desfazer: (() -> Void)? = nil) {
        feito = Feito(escrever: texto, desfazer: desfazer)
        esconderAviso?.cancel()
        esconderAviso = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled { self?.feito = nil }
        }
    }

    private func avisarQueNaoDesfez() { avisar(t("Couldn’t undo", "Não deu para desfazer")) }

    func desfazer() {
        guard let acao = feito?.desfazer else { return }
        feito = nil
        acao()
    }

    /// Cada arquivo volta para onde estava.
    private func devolver(_ trocas: [(antes: Gravacao, agora: URL)]) {
        let voltaram = trocas.filter { (try? biblioteca.levar($0.agora, para: $0.antes.url)) != nil }
        if let volta = voltaram.first(where: { $0.agora == tocador.gravacao?.id }) { tocador.acompanhar(volta.antes) }
        repor(voltaram.map(\.antes), no: Set(voltaram.map(\.agora)))
        if voltaram.count < trocas.count {
            let n = voltaram.count, total = trocas.count
            if n == 0 { avisarQueNaoDesfez() } else { avisar(t("\(n) of \(total) recordings came back", "Voltaram \(n) de \(total) gravações")) }
            recarregar()
        }
    }

    /// Põe gravações de volta na lista, no lugar das que estavam nestes endereços.
    private func repor(_ antigas: [Gravacao], no lugares: Set<URL>) {
        pastaMudou()
        pastas = biblioteca.pastas()
        gravacoes = (gravacoes.filter { !lugares.contains($0.id) } + antigas).sorted { $0.inicio > $1.inicio }
        // Uma só escolhida entra no tocador: não pode interromper outra que esteja tocando.
        let interrompe = antigas.count == 1 && tocador.tocando && tocador.gravacao != antigas[0]
        if !antigas.isEmpty, !interrompe { selecao = Set(antigas.map(\.id)) }
        conferirSelecao()
    }
}
