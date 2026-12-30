import CoreAudio
import Dispatch

/// Leitura e escrita das propriedades de áudio do macOS (Core Audio).
enum Hal {
    static let sistema = AudioObjectID(kAudioObjectSystemObject)

    private static func endereco(_ seletor: AudioObjectPropertySelector, _ escopo: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: seletor, mScope: escopo, mElement: kAudioObjectPropertyElementMain)
    }

    static func ler<T>(_ objeto: AudioObjectID, _ seletor: AudioObjectPropertySelector,
                       _ escopo: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, senao: T) -> T {
        var onde = endereco(seletor, escopo)
        var valor = senao
        var tamanho = UInt32(MemoryLayout<T>.size)
        let erro = withUnsafeMutablePointer(to: &valor) {
            AudioObjectGetPropertyData(objeto, &onde, 0, nil, &tamanho, $0)
        }
        return erro == noErr ? valor : senao
    }

    @discardableResult
    static func mudar<T>(_ objeto: AudioObjectID, _ seletor: AudioObjectPropertySelector,
                         _ escopo: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, para novo: T) -> Bool {
        var onde = endereco(seletor, escopo)
        var valor = novo
        return withUnsafeMutablePointer(to: &valor) {
            AudioObjectSetPropertyData(objeto, &onde, 0, nil, UInt32(MemoryLayout<T>.size), $0)
        } == noErr
    }

    static func lista(_ objeto: AudioObjectID, _ seletor: AudioObjectPropertySelector,
                      _ escopo: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID] {
        var onde = endereco(seletor, escopo)
        var tamanho: UInt32 = 0
        let unidade = MemoryLayout<AudioObjectID>.size
        guard AudioObjectGetPropertyDataSize(objeto, &onde, 0, nil, &tamanho) == noErr, tamanho > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(tamanho) / unidade)
        guard AudioObjectGetPropertyData(objeto, &onde, 0, nil, &tamanho, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(tamanho) / unidade))
    }

    static func texto(_ objeto: AudioObjectID, _ seletor: AudioObjectPropertySelector) -> String? {
        var onde = endereco(seletor, kAudioObjectPropertyScopeGlobal)
        var texto: Unmanaged<CFString>?
        var tamanho = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(objeto, &onde, 0, nil, &tamanho, &texto) == noErr else { return nil }
        return texto?.takeRetainedValue() as String?
    }
}

/// Avisa quando uma propriedade muda. Para de avisar quando é descartado.
final class Vigia {
    private let objeto: AudioObjectID
    private var onde: AudioObjectPropertyAddress
    private let fila: DispatchQueue
    private let bloco: AudioObjectPropertyListenerBlock

    init(_ objeto: AudioObjectID, _ seletor: AudioObjectPropertySelector, na fila: DispatchQueue, aoMudar: @escaping () -> Void) {
        self.objeto = objeto
        self.fila = fila
        onde = AudioObjectPropertyAddress(mSelector: seletor, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        bloco = { _, _ in aoMudar() }
        AudioObjectAddPropertyListenerBlock(objeto, &onde, fila, bloco)
    }

    deinit { AudioObjectRemovePropertyListenerBlock(objeto, &onde, fila, bloco) }
}
