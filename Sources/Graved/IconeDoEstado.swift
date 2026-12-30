import AppKit
import Nucleo

extension Motor.Fase {
    /// O desenho de cada estado, o mesmo na barra de menu e na janela.
    /// É uma onda, e não um microfone: o macOS já mostra o dele (laranja) quando algum app usa o microfone.
    var icone: NSImage {
        let (simbolo, cores): (String, [NSColor]) = switch self {
        case .gravando: ("waveform.circle.fill", [.white, .systemRed])
        case .ouvindo, .esperandoApp: ("waveform.circle", [.systemGreen])
        case .pausado: ("pause.circle", [])
        case .pedindoPermissao, .semPermissao, .semMicrofone, .semDisco: ("exclamationmark.triangle.fill", [.white, .systemOrange])
        }
        // A cor vai dentro da imagem: pintada por fora (contentTintColor), ela sai preta na barra do macOS 26.
        var ajuste = NSImage.SymbolConfiguration(pointSize: 17, weight: .medium)
        if !cores.isEmpty { ajuste = ajuste.applying(.init(paletteColors: cores)) }
        let imagem = NSImage(systemSymbolName: simbolo, accessibilityDescription: nil)!.withSymbolConfiguration(ajuste)!
        imagem.isTemplate = cores.isEmpty // sem cor própria, o macOS usa branco ou preto conforme o fundo
        return imagem
    }
}
