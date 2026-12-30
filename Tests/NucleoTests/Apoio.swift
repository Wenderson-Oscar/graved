import AVFoundation
import Foundation
@testable import Nucleo

/// Pasta temporária que some no fim do teste.
final class PastaDeTeste {
    let url: URL
    let biblioteca: Biblioteca
    init() throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("graved-teste-\(UUID().uuidString)")
        biblioteca = Biblioteca(raiz: url)
        try biblioteca.preparar()
    }
    deinit { try? FileManager.default.removeItem(at: url) }
}

enum Som {
    /// Ruído baixo de sala.
    static func ruido(_ segundos: Double, taxa: Double, volume: Float = 0.0005) -> [Float] {
        var gerador = SystemRandomNumberGenerator()
        return (0..<Int(segundos * taxa)).map { _ in Float.random(in: -1...1, using: &gerador) * volume }
    }

    static func tom(_ segundos: Double, taxa: Double, volume: Float) -> [Float] {
        (0..<Int(segundos * taxa)).map { volume * sin(Float($0) * 2 * .pi * 220 / Float(taxa)) }
    }

    private static let trava = NSLock()
    private static var prontas: [Double: [Float]] = [:]

    /// Cerca de 6 s de fala em português, feita pela voz do próprio macOS.
    static func fala(taxa: Double) throws -> [Float] {
        trava.lock()
        defer { trava.unlock() }
        if let pronta = prontas[taxa] { return pronta }
        let arquivo = FileManager.default.temporaryDirectory.appendingPathComponent("graved-fala-\(UUID().uuidString).aiff")
        defer { try? FileManager.default.removeItem(at: arquivo) }
        let dizer = Process()
        dizer.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        dizer.arguments = ["-v", "Luciana", "-o", arquivo.path, "Oi, tudo bem? Estou ligando para combinar a reunião de amanhã. Pode ser às dez horas da manhã, no mesmo lugar de sempre?"]
        try dizer.run()
        dizer.waitUntilExit()
        let voz = try ler(arquivo, taxa: taxa)
        prontas[taxa] = voz
        return voz
    }

    static func ler(_ url: URL, taxa: Double? = nil) throws -> [Float] {
        let arquivo = try AVAudioFile(forReading: url)
        let entrada = AVAudioPCMBuffer(pcmFormat: arquivo.processingFormat, frameCapacity: AVAudioFrameCount(arquivo.length))!
        try arquivo.read(into: entrada)
        let taxa = taxa ?? arquivo.processingFormat.sampleRate
        if taxa == arquivo.processingFormat.sampleRate {
            return Array(UnsafeBufferPointer(start: entrada.floatChannelData![0], count: Int(entrada.frameLength)))
        }
        let formato = AVAudioFormat(standardFormatWithSampleRate: taxa, channels: 1)!
        let conversor = AVAudioConverter(from: arquivo.processingFormat, to: formato)!
        let saida = AVAudioPCMBuffer(pcmFormat: formato, frameCapacity: AVAudioFrameCount(Double(entrada.frameLength) * taxa / arquivo.processingFormat.sampleRate) + 1024)!
        var entregue = false
        conversor.convert(to: saida, error: nil) { _, estado in
            estado.pointee = entregue ? .endOfStream : .haveData
            defer { entregue = true }
            return entregue ? nil : entrada
        }
        return Array(UnsafeBufferPointer(start: saida.floatChannelData![0], count: Int(saida.frameLength)))
    }

    static func decibeis(_ som: some Collection<Float>) -> Float {
        10 * log10(max(1e-12, som.reduce(0) { $0 + $1 * $1 } / Float(max(1, som.count))))
    }
}

/// Um motor sem microfone: o teste entrega o som e controla o relógio e os apps.
final class MotorDeTeste {
    let motor: Motor
    private(set) var salvas: [Gravacao] = []
    private(set) var fases: [Motor.Fase] = []
    private var tempo = 1000.0
    private let comeco = Date(timeIntervalSince1970: 1_798_560_000)

    init(_ biblioteca: Biblioteca, soComApp: Bool = false) {
        weak var eu: MotorDeTeste?
        motor = Motor(biblioteca: biblioteca) { aviso in
            switch aviso {
            case let .fase(f): eu?.fases.append(f)
            case let .salva(g): eu?.salvas.append(g)
            case .salvando: break
            }
        }
        eu = self
        motor.agora = { [unowned self] in tempo }
        motor.data = { [unowned self] in comeco.addingTimeInterval(tempo) }
        if soComApp { motor.usarSoComApp(true) }
    }

    func usar(_ nomes: String...) {
        motor.fingirApps(nomes.map { AppNoMicrofone(nome: $0, pacote: "teste.\($0)", microfones: []) })
    }

    func tocar(_ som: [Float], taxa: Double = 48_000) {
        let n = Int(taxa / 10)
        for inicio in stride(from: 0, to: som.count, by: n) {
            let pedaco = Array(som[inicio..<min(som.count, inicio + n)])
            motor.naFila { m in
                tempo += Double(pedaco.count) / taxa
                m.chegou(pedaco, taxa: taxa, quando: tempo)
            }
        }
    }

    func dormir(_ segundos: Double) { motor.naFila { _ in tempo += segundos } }

    func resultado() -> [Gravacao] {
        motor.esperar()
        return salvas.sorted { $0.inicio < $1.inicio }
    }
}
