import AVFoundation
import Testing
@testable import Nucleo

@Test func juntaCanaisSeparadosEIntercalados() {
    // Um buffer com 2 canais intercalados + um buffer mono, como o macOS pode entregar.
    var estereo: [Float] = [1, 0, 1, 0, 1, 0, 1, 0]
    var mono: [Float] = [0.5, 0.5, 0.5, 0.5]
    let lista = AudioBufferList.allocate(maximumBuffers: 2)
    defer { free(lista.unsafeMutablePointer) }
    estereo.withUnsafeMutableBytes { e in
        mono.withUnsafeMutableBytes { m in
            lista[0] = AudioBuffer(mNumberChannels: 2, mDataByteSize: 32, mData: e.baseAddress)
            lista[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: 16, mData: m.baseAddress)
            #expect(Microfone.juntar(lista.unsafePointer, passo: 1).amostras == [0.5, 0.5, 0.5, 0.5])
            #expect(Microfone.juntar(lista.unsafePointer, passo: 1).canais == 3)
            #expect(Microfone.juntar(lista.unsafePointer, passo: 2).amostras == [0.5, 0.5])
        }
    }
}

@Test func escolheOMicrofoneCerto() {
    let mac = Dispositivo(id: 1, embutido: true, soComApp: false)
    let fone = Dispositivo(id: 2, embutido: false, soComApp: true)
    let mesa = Dispositivo(id: 3, embutido: false, soComApp: false)
    let todos = [mac, fone, mesa]
    #expect(Dispositivo.escolher(emUso: [], temApp: false, padrao: 1, entre: todos) == mac)
    #expect(Dispositivo.escolher(emUso: [], temApp: false, padrao: 3, entre: todos) == mesa)
    #expect(Dispositivo.escolher(emUso: [], temApp: false, padrao: 2, entre: todos) == mac) // não abre o fone à toa
    #expect(Dispositivo.escolher(emUso: [2], temApp: true, padrao: 1, entre: todos) == fone) // ligação no fone: grava o fone
    #expect(Dispositivo.escolher(emUso: [99], temApp: true, padrao: 2, entre: todos) == fone) // aparelho interno do app: usa o padrão
    #expect(Dispositivo.escolher(emUso: [], temApp: true, padrao: 2, entre: todos) == fone) // app que não diz qual usa
    #expect(Dispositivo.escolher(emUso: [], temApp: false, padrao: 2, entre: [fone]) == nil)
}

@Test func nomeDeAppViraNomeDeArquivo() {
    #expect(AppNoMicrofone.limpar("\u{200E}WhatsApp") == "WhatsApp")
    #expect(AppNoMicrofone.limpar("A/B: C") == "AB C")
    #expect(["Unknown App", "Outro app"].contains(AppNoMicrofone.limpar("\u{200E}")))
}

@Test func leOMacDeVerdade() {
    #expect(Dispositivo.todos().isEmpty == (AVCaptureDevice.default(for: .audio) == nil)) // Mac mini não tem microfone
    _ = AppNoMicrofone.agora()
    _ = Dispositivo.saidaNoAltoFalante()
}
