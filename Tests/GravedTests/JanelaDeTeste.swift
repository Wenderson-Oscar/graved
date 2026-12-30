import AppKit
import SwiftUI
import Testing
import UniformTypeIdentifiers
@testable import Graved
@testable import Nucleo

/// Troca o que o AppKit responde, só durante `fazer`: o que depende de a janela estar em uso, sem tirar o foco de quem está no Mac.
@MainActor func fingindo(_ classe: AnyClass, _ perguntas: [String], _ resposta: Any, _ fazer: () throws -> Void) rethrows {
    let trocados = perguntas.map { pergunta in
        let metodo = class_getInstanceMethod(classe, NSSelectorFromString(pergunta))!
        return (metodo, method_setImplementation(metodo, imp_implementationWithBlock(resposta)))
    }
    defer { for (metodo, original) in trocados { method_setImplementation(metodo, original) } }
    try fazer()
}

/// O idioma vale para o app inteiro: cada teste que olha textos roda sozinho e começa em inglês, como o app recém-instalado.
struct Sozinho: SuiteTrait, TestTrait, TestScoping {
    @MainActor private static var ocupado = false
    var isRecursive: Bool { true }

    @MainActor func provideScope(for test: Test, testCase: Test.Case?, performing fazer: @Sendable () async throws -> Void) async throws {
        while Self.ocupado { try await Task.sleep(for: .milliseconds(10)) }
        Self.ocupado = true
        defer { Self.ocupado = false }
        falar(.ingles)
        try await fazer()
    }
}
extension Trait where Self == Sozinho { static var sozinho: Self { Self() } }

/// O app no idioma pedido, num Mac de onde ele é falado. Nada fica guardado.
@MainActor func falar(_ idioma: Idioma) {
    Textos.mac = { Locale(identifier: idioma == .ingles ? "en_US" : "pt_BR") }
    idioma.escolher()
}

/// Espera acontecer, sem depender da velocidade do Mac.
@MainActor func ate(_ caso: Comment, _ pronto: () -> Bool) async throws {
    for _ in 0..<250 where !pronto() { try await Task.sleep(for: .milliseconds(20)) }
    #expect(pronto(), caso)
}

/// A janela de verdade, montada fora da tela, usada como uma pessoa usaria: teclas, botão direito e arrasto.
@MainActor final class JanelaDeTeste {
    let modelo: Modelo
    let janela: NSWindow
    let delegado: Delegado

    /// O laço do AppKit por fora de tudo, como no app aberto. O fim da animação de uma janelinha para o laço em que está:
    /// aqui seria o dos testes, e o processo terminaria no meio deles, em silêncio.
    private static let lacoDoApp: Void = CFRunLoopPerformBlock(CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue) { NSApplication.shared.run() }

    init(_ modelo: Modelo) {
        _ = Self.lacoDoApp
        modelo.tocador.mudo = true
        self.modelo = modelo
        delegado = Delegado(modelo: modelo)
        janela = Janela.criar(modelo, delegado: delegado)
        janela.setFrameOrigin(NSPoint(x: -5000, y: -5000))
        janela.orderFrontRegardless()
    }

    /// Solta a fila principal (tarefas do app) e também gira o AppKit (eventos, desenho).
    func esperar(_ segundos: Double = 0.4) async throws {
        for _ in 0..<Int(segundos / 0.05) {
            try await Task.sleep(for: .milliseconds(25))
            girar()
        }
    }

    private func girar() { RunLoop.main.run(until: Date().addingTimeInterval(0.025)) }

    /// O mesmo que `ate`, girando também o AppKit.
    func ate(_ caso: Comment, _ pronto: () -> Bool) async throws {
        for _ in 0..<100 where !pronto() { try await esperar(0.05) }
        #expect(pronto(), caso)
    }

    // MARK: Achar

    static func vistas<T: NSView>(_ raiz: NSView?, _ tipo: T.Type) -> [T] {
        guard let raiz else { return [] }
        return ((raiz as? T).map { [$0] } ?? []) + raiz.subviews.flatMap { vistas($0, tipo) }
    }

    /// Da esquerda para a direita: as pastas e, quando há o que mostrar, as gravações.
    private var tabelas: [NSOutlineView] {
        Self.vistas(janela.contentView, NSOutlineView.self).sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
    }
    var pastas: NSOutlineView { tabelas[0] }
    var lista: NSOutlineView? { tabelas.dropFirst().first }

    /// A linha de uma pasta na barra lateral: depois de "All", "No Folder" e do título. Nil é "No Folder".
    func linha(_ pasta: String?) -> Int {
        pasta.map { 3 + modelo.todasAsPastas.map(\.id).firstIndex(of: $0)! } ?? 1
    }

    // MARK: Teclado

    func tecla(_ texto: String, _ codigo: UInt16, em alvo: NSWindow? = nil) async throws {
        let alvo = alvo ?? janela
        for tipo in [NSEvent.EventType.keyDown, .keyUp] {
            let evento = NSEvent.keyEvent(with: tipo, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: alvo.windowNumber, context: nil,
                                          characters: texto, charactersIgnoringModifiers: texto, isARepeat: false, keyCode: codigo)!
            // O campo de texto olha o evento do momento para o Enter apertar o botão principal.
            let atual: @convention(block) (NSApplication) -> NSEvent? = { _ in evento }
            fingindo(NSApplication.self, ["currentEvent"], atual) { alvo.sendEvent(evento) }
        }
        try await esperar()
    }
    /// Escreve no campo que está com o teclado, letra por letra, como o macOS faz.
    func digitar(_ texto: String, em alvo: NSWindow) async throws {
        let campo = try #require(alvo.firstResponder as? NSTextView)
        for letra in texto { campo.insertText(String(letra), replacementRange: NSRange(location: NSNotFound, length: 0)) }
        try await esperar(0.05)
    }
    func espaco() async throws { try await tecla(" ", 49) }
    func enter(em alvo: NSWindow? = nil) async throws { try await tecla("\r", 36, em: alvo) }
    func esc(em alvo: NSWindow? = nil) async throws { try await tecla("\u{1B}", 53, em: alvo) }
    func apagar() async throws { try await tecla("\u{7F}", 51) }
    func esquerda() async throws { try await tecla(String(UnicodeScalar(NSLeftArrowFunctionKey)!), 123) }
    func direita() async throws { try await tecla(String(UnicodeScalar(NSRightArrowFunctionKey)!), 124) }
    func paraBaixo() async throws { try await tecla(String(UnicodeScalar(NSDownArrowFunctionKey)!), 125) }

    // MARK: Clicar

    /// Os botões, as caixas de marcar e os links que o macOS desenha, de cima para baixo.
    static func botoes(_ janela: NSWindow?) -> [NSButton] {
        vistas(janela?.contentView, NSButton.self).filter { !($0 is NSPopUpButton) }.sorted { $0.convert($0.bounds, to: nil).midY > $1.convert($1.bounds, to: nil).midY }
    }
    /// Um clique no meio do botão, sem mexer no mouse de quem está no Mac. O que o SwiftUI desenha recebe o evento pela janela;
    /// um botão do AppKit ficaria esperando o soltar do mouse na fila do sistema, para sempre: esse é apertado direto.
    func clicar(_ botao: NSButton) async throws {
        #expect(botao.isEnabled)
        let janela = try #require(botao.window), onde = botao.convert(NSPoint(x: botao.bounds.midX, y: botao.bounds.midY), to: nil)
        if janela.contentView?.superview?.hitTest(onde)?.isDescendant(of: botao) ?? true {
            botao.performClick(nil)
        } else {
            for tipo in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                janela.sendEvent(NSEvent.mouseEvent(with: tipo, location: onde, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                    windowNumber: janela.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
            }
        }
        try await esperar()
    }

    // MARK: Botão direito

    /// Escolhe um caminho no menu do botão direito: ["Move to", "Work"].
    func escolher(_ caminho: [String], em tabela: NSOutlineView, linha: Int) async throws {
        let onde = tabela.convert(tabela.rect(ofRow: linha), to: nil)
        let clique = NSEvent.mouseEvent(with: .rightMouseDown, location: NSPoint(x: onde.midX, y: onde.midY), modifierFlags: [], timestamp: 0,
                                        windowNumber: janela.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        var menu = try #require(tabela.menu(for: clique))
        for (i, nome) in caminho.enumerated() {
            menu.delegate?.menuNeedsUpdate?(menu)
            menu.update()
            let item = try #require(menu.items.first { $0.title == nome }, "sem \(nome) em \(menu.items.map(\.title))")
            #expect(item.isEnabled, "\(nome) apagado")
            if i < caminho.count - 1 { menu = try #require(item.submenu) } else { menu.performActionForItem(at: menu.index(of: item)) }
        }
        try await esperar()
    }

    // MARK: Arrastar

    /// Arrasta linhas de uma tabela até um ponto da janela e solta. O que vai junto é o que a própria tabela entrega ao macOS.
    func arrastar(_ linhas: IndexSet, de tabela: NSOutlineView, ate ponto: NSPoint, antesDeSoltar: () throws -> Void = {}) async throws -> Bool {
        let itens = linhas.compactMap { tabela.item(atRow: $0).flatMap { tabela.dataSource?.outlineView?(tabela, pasteboardWriterForItem: $0) } }
        #expect(itens.count == linhas.count)
        let arrasto = Arrasto(janela: janela, ponto: ponto)
        defer { arrasto.draggingPasteboard.releaseGlobally() }
        arrasto.draggingPasteboard.clearContents()
        arrasto.draggingPasteboard.writeObjects(itens)
        // Recebe a vista mais funda, embaixo do mouse, que aceita o que está sendo arrastado: um endereço de arquivo também é "um dado qualquer".
        let tipos = (arrasto.draggingPasteboard.types ?? []).compactMap { UTType($0.rawValue) }
        guard let alvo = Self.vistas(janela.contentView, NSView.self).last(where: { vista in
            vista.convert(vista.bounds, to: nil).contains(ponto) && vista.registeredDraggedTypes.contains { aceito in
                UTType(aceito.rawValue).map { aceito in tipos.contains { $0.conforms(to: aceito) } } ?? false
            }
        }), !alvo.draggingEntered(arrasto).isEmpty else { return false }
        try await esperar(0.2)
        guard !alvo.draggingUpdated(arrasto).isEmpty else { return false }
        try antesDeSoltar()
        let aceitou = alvo.prepareForDragOperation(arrasto) && alvo.performDragOperation(arrasto)
        alvo.concludeDragOperation(arrasto)
        try await esperar()
        return aceitou
    }

    /// Um ponto da linha: 0 é a beirada de baixo, 1 a de cima.
    func ponto(_ tabela: NSOutlineView, _ linha: Int, altura: Double = 0.5) -> NSPoint {
        let onde = tabela.convert(tabela.rect(ofRow: linha), to: nil)
        return NSPoint(x: onde.midX, y: onde.minY + 1 + (onde.height - 2) * altura)
    }
}

/// O que o macOS entrega à janela durante um arrasto, sem mexer no mouse de ninguém.
@MainActor private final class Arrasto: NSObject, @preconcurrency NSDraggingInfo {
    let draggingPasteboard = NSPasteboard.withUniqueName()
    let draggingDestinationWindow: NSWindow?
    let draggingLocation: NSPoint
    let draggingSourceOperationMask: NSDragOperation = [.copy, .move, .link, .generic]
    var draggedImageLocation: NSPoint { draggingLocation }
    var draggedImage: NSImage? { nil }
    var draggingSource: Any? { nil }
    let draggingSequenceNumber = Int.random(in: 1...1_000_000)
    var draggingFormation = NSDraggingFormation.default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 0
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }

    init(janela: NSWindow, ponto: NSPoint) {
        draggingDestinationWindow = janela
        draggingLocation = ponto
    }

    func slideDraggedImage(to ponto: NSPoint) {}
    func resetSpringLoading() {}
    func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions = [], for view: NSView?, classes: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:],
                                using bloco: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
}
