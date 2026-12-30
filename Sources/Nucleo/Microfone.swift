import Accelerate
import CoreAudio
import Foundation

/// Lê o som de um microfone. Vários apps podem usar o mesmo microfone ao mesmo tempo:
/// abrir aqui não atrapalha a ligação nem o ditado.
final class Microfone {
    struct Falha: Error { let codigo: OSStatus }

    /// Quando um app usa o tratamento de voz da Apple (WhatsApp, FaceTime), o microfone do MacBook
    /// passa a entregar aos outros apps os 3 microfones crus, uns 40 dB mais baixos. O som é o mesmo;
    /// aqui ele volta ao volume normal. Medido num MacBook Pro M5: 38 dB na faixa da voz.
    private static let aumentoNaLigacao: Float = 80

    private(set) var dispositivo: Dispositivo?
    private(set) var taxa: Double = 0
    private var rotina: AudioDeviceIOProcID?
    private let filaDoSom = DispatchQueue(label: "graved.som", qos: .userInteractive)

    static func taxaAtual(_ id: AudioObjectID) -> Double {
        Hal.ler(id, kAudioDevicePropertyNominalSampleRate, senao: Float64(0))
    }

    func ligar(_ novo: Dispositivo, receber: @escaping ([Float], Double) -> Void) throws {
        desligar()
        let taxaDoAparelho = Self.taxaAtual(novo.id)
        guard taxaDoAparelho > 0 else { throw Falha(codigo: kAudioHardwareUnspecifiedError) }

        // Blocos grandes acordam o processador menos vezes. Vale só para este app.
        let faixa = Hal.ler(novo.id, kAudioDevicePropertyBufferFrameSizeRange, senao: AudioValueRange(mMinimum: 512, mMaximum: 512))
        Hal.mudar(novo.id, kAudioDevicePropertyBufferFrameSize, para: UInt32(min(4096, faixa.mMaximum)))

        // O AAC vai até 48 kHz; acima disso, junta as amostras de duas em duas.
        var passo = 1
        while taxaDoAparelho / Double(passo) > 48_000 { passo *= 2 }
        let taxaFinal = taxaDoAparelho / Double(passo)

        let embutido = novo.embutido
        var criada: AudioDeviceIOProcID?
        var erro = AudioDeviceCreateIOProcIDWithBlock(&criada, novo.id, filaDoSom) { _, entrada, _, _, _ in
            var (amostras, canais) = Self.juntar(entrada, passo: passo)
            guard !amostras.isEmpty else { return }
            if embutido, canais >= 3 { vDSP.multiply(Self.aumentoNaLigacao, amostras, result: &amostras) }
            receber(amostras, taxaFinal)
        }
        guard erro == noErr, let criada else { throw Falha(codigo: erro) }
        erro = AudioDeviceStart(novo.id, criada)
        guard erro == noErr else {
            AudioDeviceDestroyIOProcID(novo.id, criada)
            throw Falha(codigo: erro)
        }
        dispositivo = novo
        taxa = taxaDoAparelho
        rotina = criada
    }

    func desligar() {
        if let dispositivo, let rotina {
            AudioDeviceStop(dispositivo.id, rotina)
            AudioDeviceDestroyIOProcID(dispositivo.id, rotina)
        }
        dispositivo = nil
        rotina = nil
        taxa = 0
    }

    /// Junta todos os canais num só (a voz não precisa de estéreo).
    static func juntar(_ lista: UnsafePointer<AudioBufferList>, passo: Int) -> (amostras: [Float], canais: Int) {
        var soma: [Float] = []
        var canais = 0
        for buffer in UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: lista)) {
            let c = Int(buffer.mNumberChannels)
            guard c > 0, let dados = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
            let quadros = Int(buffer.mDataByteSize) / (MemoryLayout<Float>.size * c)
            if soma.isEmpty { soma = [Float](repeating: 0, count: quadros) }
            guard quadros == soma.count else { continue }
            soma.withUnsafeMutableBufferPointer { alvo in
                for canal in 0..<c {
                    vDSP_vadd(dados + canal, vDSP_Stride(c), alvo.baseAddress!, 1, alvo.baseAddress!, 1, vDSP_Length(quadros))
                }
            }
            canais += c
        }
        guard canais > 0 else { return ([], 0) }
        let escala = 1 / Float(canais * passo)
        let amostras = (0..<soma.count / passo).map { i in
            var valor: Float = 0
            for k in 0..<passo { valor += soma[i * passo + k] }
            valor *= escala
            return valor.isFinite ? valor : 0
        }
        return (amostras, canais)
    }
}
