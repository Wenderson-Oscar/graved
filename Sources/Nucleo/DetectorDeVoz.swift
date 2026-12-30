import Accelerate
import AVFoundation
import SoundAnalysis

/// Diz quando há voz no som, usando o classificador que já vem no macOS.
/// Não entende o que foi dito: só separa voz de silêncio, teclado e ruído.
final class DetectorDeVoz: NSObject, SNResultsObserving {
    /// Média de duas janelas seguidas. Medido numa sala barulhenta (-40 dB): sem ninguém falando
    /// chega a 0,31; com fala, mesmo mais baixa que o ruído, quase sempre passa de 0,6.
    static let limite = 0.45
    private static let vozes: Set<String> = ["speech", "whispering", "shout", "yell"]

    let taxa: Double
    private let analisador: SNAudioStreamAnalyzer
    private let formato: AVAudioFormat
    private var inicio: Double
    private var quadros: AVAudioFramePosition = 0
    private var nivel: Float = 0
    private let trava = NSLock()
    private var achados: [ClosedRange<Double>] = []
    private var anterior: (chance: Double, comeco: Double)?

    init(taxa: Double, inicio: Double) throws {
        guard let formato = AVAudioFormat(standardFormatWithSampleRate: taxa, channels: 1) else { throw CocoaError(.featureUnsupported) }
        self.taxa = taxa
        self.formato = formato
        self.inicio = inicio
        analisador = SNAudioStreamAnalyzer(format: formato)
        super.init()
        let pedido = try SNClassifySoundRequest(classifierIdentifier: .version1)
        pedido.windowDuration = CMTime(seconds: 1.5, preferredTimescale: 48_000)
        pedido.overlapFactor = 0.5
        try analisador.add(pedido, withObserver: self)
    }

    /// Analisa mais um bloco e devolve o trecho em que ouviu voz, se ouviu.
    func ouvir(_ bloco: Bloco) -> ClosedRange<Double>? {
        let total = bloco.amostras.count
        guard total > 0, let buffer = AVAudioPCMBuffer(pcmFormat: formato, frameCapacity: AVAudioFrameCount(total)) else { return nil }
        buffer.frameLength = AVAudioFrameCount(total)

        // Durante ligações o microfone do MacBook pode ficar muito baixo: aumenta só para analisar.
        var media: Float = 0
        vDSP_rmsqv(bloco.amostras, 1, &media, vDSP_Length(total))
        nivel = max(media, nivel * Float(pow(0.5, bloco.duracao / 2)))
        var ganho = min(100, max(1, 0.03 / max(nivel, 1e-6)))
        var minimo: Float = -1, maximo: Float = 1
        let saida = buffer.floatChannelData![0]
        vDSP_vsmul(bloco.amostras, 1, &ganho, saida, 1, vDSP_Length(total))
        vDSP_vclip(saida, 1, &minimo, &maximo, saida, 1, vDSP_Length(total))

        analisador.analyze(buffer, atAudioFramePosition: quadros)
        quadros += AVAudioFramePosition(total)

        trava.lock()
        defer { achados = []; trava.unlock() }
        guard let primeiro = achados.first, let ultimo = achados.last else { return nil }
        return (inicio + primeiro.lowerBound)...(inicio + ultimo.upperBound)
    }

    /// Acerta o relógio sem perder o que já foi ouvido.
    func deslocar(_ segundos: Double) { inicio += segundos }

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let resultado = result as? SNClassificationResult else { return }
        let chance = resultado.classifications.filter { Self.vozes.contains($0.identifier) }.map(\.confidence).max() ?? 0
        let comeco = resultado.timeRange.start.seconds, fim = resultado.timeRange.end.seconds
        trava.lock()
        defer { anterior = (chance, comeco); trava.unlock() }
        if let anterior, (anterior.chance + chance) / 2 >= Self.limite { achados.append(anterior.comeco...max(comeco, fim)) }
    }
}
