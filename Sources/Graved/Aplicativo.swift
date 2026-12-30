import AppKit
import Nucleo

@main
enum Aplicativo {
    @MainActor static func main() {
        Idioma.ler(.standard, de: Bundle.main.bundleIdentifier ?? "")
        let delegado = Delegado(modelo: Modelo())
        NSApplication.shared.delegate = delegado
        withExtendedLifetime(delegado) { NSApplication.shared.run() }
    }
}
