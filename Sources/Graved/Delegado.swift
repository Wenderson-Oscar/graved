import AppKit
import Nucleo
import SwiftUI

/// Liga tudo: ícone na barra de menu, janela, abrir e sair.
@MainActor
final class Delegado: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let modelo: Modelo
    private var item: NSStatusItem?
    private var janela: NSWindow?
    private var saindo = false
    private var pedidoDeSaida: DispatchSourceSignal?

    init(modelo: Modelo) { self.modelo = modelo }

    func applicationDidFinishLaunching(_ aviso: Notification) {
        // Duas cópias abertas gravariam tudo em dobro.
        let iguais = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
        if let outra = iguais.first(where: { $0 != .current }) {
            outra.activate()
            exit(0)
        }
        acompanhar { [weak self] in NSApp.mainMenu = self?.menuPrincipal() }
        let novo = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        novo.menu = NSMenu()
        novo.menu?.delegate = self
        item = novo
        acompanhar { [weak self] in self?.pintarIcone() }
        sairComCalma()
        if !abriuComOMac { abrirJanela() }
        modelo.comecar() // depois da janela: o pedido de permissão aparece por cima dela
    }

    /// Aberto sozinho ao ligar o Mac: fica só na barra de menu.
    private var abriuComOMac: Bool {
        let evento = NSAppleEventManager.shared().currentAppleEvent
        return evento?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        abrirJanela()
        return false
    }

    /// Ser encerrado pelo sistema (ou pelo install.sh) também salva antes.
    private func sairComCalma() {
        signal(SIGTERM, SIG_IGN)
        let pedido = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        // Fora da fila principal: sair espera por ela, e chamado de dentro travaria para sempre.
        pedido.setEventHandler { RunLoop.main.perform { MainActor.assumeIsolated { NSApp.terminate(nil) } } }
        pedido.resume()
        pedidoDeSaida = pedido
    }

    /// Sair espera salvar. Se demorar, o resto é salvo na próxima vez que abrir.
    func applicationShouldTerminate(_ app: NSApplication) -> NSApplication.TerminateReply {
        modelo.encerrar { [weak self] in self?.sair() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in self?.sair() }
        return .terminateLater
    }

    private func sair() {
        guard !saindo else { return }
        saindo = true
        NSApp.reply(toApplicationShouldTerminate: true)
    }

    // MARK: Janela

    @objc private func abrirJanela() {
        if janela == nil {
            let nova = Janela.criar(modelo, delegado: self)
            nova.center()
            nova.setFrameAutosaveName("GravacoesEPastas") // nome novo: o tamanho guardado antes das pastas é estreito para elas
            janela = nova
        }
        NSApp.setActivationPolicy(.regular)
        janela?.makeKeyAndOrderFront(nil)
        trazerParaFrente()
    }

    /// Ativar o app no mesmo instante em que a janela surge a deixa fora de cena no Organizador Visual.
    /// Por isso ativa um pouco depois, confere se ela apareceu e, se não, tenta de novo.
    private func trazerParaFrente(tentativa: Int = 1) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, let janela, janela.isVisible else { return }
            if tentativa > 1, janela.occlusionState.contains(.visible) { return }
            janela.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            if tentativa < 4 { trazerParaFrente(tentativa: tentativa + 1) }
        }
    }

    func windowDidBecomeKey(_ aviso: Notification) { modelo.recarregar() }

    /// Sem janela não há como parar o som: fechar também pausa. O microfone continua gravando.
    func windowWillClose(_ aviso: Notification) {
        modelo.tocador.pausar()
        NSApp.setActivationPolicy(.accessory)
    }

    /// "Desfazer" no menu Editar vale para o mesmo que o aviso da lista oferece.
    func windowWillReturnUndoManager(_ janela: NSWindow) -> UndoManager? { modelo.desfazeres }

    // MARK: Barra de menu

    /// O que é do AppKit não se refaz sozinho como a tela: faz de novo sempre que mudar algo que `fazer` leu.
    func acompanhar(_ fazer: @escaping @MainActor () -> Void) {
        withObservationTracking(fazer) { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.acompanhar(fazer) } }
        }
    }

    private func pintarIcone() {
        item?.button?.image = modelo.fase.icone
        item?.button?.toolTip = "Graved: \(estado)"
        item?.button?.setAccessibilityLabel("Graved: \(estado)")
    }

    private var estado: String {
        switch modelo.fase {
        case let .gravando(app, _, desde): t("Recording", "Gravando") + (app.map { " " + $0 } ?? "") + t(" since ", " desde ") + Textos.hora(desde)
        case .ouvindo: t("Listening", "Ouvindo")
        case .esperandoApp: t("Waiting for an App to Use the Microphone", "Esperando um app usar o microfone")
        case .pausado: t("Paused", "Pausado")
        case .pedindoPermissao, .semPermissao: t("No Microphone Access", "Sem acesso ao microfone")
        case .semMicrofone: t("No Microphone Available", "Nenhum microfone disponível")
        case .semDisco: t("Can’t Save to the Disk", "Não dá para gravar no disco")
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(withTitle: estado, action: nil, keyEquivalent: "")
        if modelo.fase == .semPermissao { adicionar(menu, t("Allow the Microphone in Settings…", "Permitir o microfone nos Ajustes…"), #selector(ajustes)) }
        menu.addItem(.separator())
        adicionar(menu, t("Show Recordings", "Ouvir gravações"), #selector(abrirJanela))
        adicionar(menu, modelo.pausado ? t("Resume Recording", "Retomar gravação") : t("Pause Recording", "Pausar gravação"), #selector(pausa))
        menu.addItem(.separator())
        adicionar(menu, t("Also Record Nearby Conversations", "Gravar também conversas por perto"), #selector(porPerto), marcado: !modelo.soComApp)
        adicionar(menu, t("Open at Login", "Abrir ao ligar o Mac"), #selector(aoLigar), marcado: modelo.abreAoLigar)
        let idiomas = NSMenu()
        for idioma in Idioma.allCases { adicionar(idiomas, idioma.nome, #selector(trocarIdioma), marcado: idioma == .atual).representedObject = idioma.rawValue }
        menu.addItem(withTitle: t("Language", "Idioma"), action: nil, keyEquivalent: "").submenu = idiomas
        menu.addItem(.separator())
        menu.addItem(withTitle: t("Quit Graved", "Sair do Graved"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    }

    @discardableResult private func adicionar(_ menu: NSMenu, _ titulo: String, _ acao: Selector, marcado: Bool = false) -> NSMenuItem {
        let novo = menu.addItem(withTitle: titulo, action: acao, keyEquivalent: "")
        novo.target = self
        novo.state = marcado ? .on : .off
        return novo
    }

    @objc private func ajustes() { modelo.abrirAjustesDoMicrofone() }
    @objc private func pausa() { modelo.alternarPausa() }
    @objc private func porPerto() { modelo.alternarSoComApp() }
    @objc private func aoLigar() { modelo.alternarAbrirAoLigar() }
    @objc private func trocarIdioma(_ item: NSMenuItem) { (item.representedObject as? String).flatMap(Idioma.init)?.escolher() }
    @objc private func novaPasta() { if modelo.pedidoDePasta == nil { modelo.pedidoDePasta = .init() } }

    /// Menu do topo da tela enquanto a janela está aberta.
    func menuPrincipal() -> NSMenu {
        let barra = NSMenu()
        func grupo(_ titulo: String, _ itens: [(String, Selector, String)]) {
            let menu = NSMenu(title: titulo)
            for (nome, acao, tecla) in itens { menu.addItem(withTitle: nome, action: acao, keyEquivalent: tecla) }
            let pai = barra.addItem(withTitle: titulo, action: nil, keyEquivalent: "")
            pai.submenu = menu
        }
        grupo("Graved", [
            (t("Hide Graved", "Ocultar Graved"), #selector(NSApplication.hide(_:)), "h"),
            (t("Quit Graved", "Sair do Graved"), #selector(NSApplication.terminate(_:)), "q"),
        ])
        grupo(t("File", "Arquivo"), [(t("New Folder…", "Nova pasta…"), #selector(novaPasta), "N")]) // maiúscula: ⇧⌘N
        // Sem este grupo, ⌘V e o ditado não escrevem no nome da pasta.
        grupo(t("Edit", "Editar"), [
            (t("Undo", "Desfazer"), Selector(("undo:")), "z"),
            (t("Redo", "Refazer"), Selector(("redo:")), "Z"),
            (t("Cut", "Cortar"), #selector(NSText.cut(_:)), "x"),
            (t("Copy", "Copiar"), #selector(NSText.copy(_:)), "c"),
            (t("Paste", "Colar"), #selector(NSText.paste(_:)), "v"),
            (t("Select All", "Selecionar tudo"), #selector(NSText.selectAll(_:)), "a"),
        ])
        grupo(t("Window", "Janela"), [
            (t("Close", "Fechar"), #selector(NSWindow.performClose(_:)), "w"),
            (t("Minimize", "Minimizar"), #selector(NSWindow.performMiniaturize(_:)), "m"),
        ])
        return barra
    }
}
