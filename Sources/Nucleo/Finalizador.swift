import Accelerate
import AVFoundation

/// Transforma o rascunho num .m4a pequeno e com volume bom de ouvir.
enum Finalizador {
    /// Menos que isso não é gravação.
    static let duracaoMinima = 1.0
    private static let passo = 0.05 // segundos por medida de volume

    /// Devolve nil quando não havia nada para guardar (curto demais ou só silêncio absoluto).
    static func salvar(_ rascunho: URL, em biblioteca: Biblioteca) throws -> Gravacao? {
        let arquivos = FileManager.default
        guard var ficha = Ficha(de: rascunho) else { throw CocoaError(.fileReadCorruptFile) }
        let bruto = try Data(contentsOf: rascunho, options: .alwaysMapped)

        let gravacao: Gravacao? = try bruto.withUnsafeBytes { bytes in
            let som = bytes.bindMemory(to: Float.self)
            ficha.duracao = Double(som.count) / ficha.taxa
            guard ficha.duracao >= duracaoMinima else { return nil }
            let medidas = medir(som, quadros: Int(ficha.taxa * passo))
            guard medidas.contains(where: { $0.pico > 1e-6 }) else { return nil }

            let ganhos = volume(medidas)
            ficha.onda = desenho(medidas, ganhos)
            let provisorio = rascunho.deletingPathExtension().appendingPathExtension("m4a")
            try? arquivos.removeItem(at: provisorio)
            try codificar(som, ganhos: ganhos, taxa: ficha.taxa, em: provisorio)
            return try biblioteca.guardar(provisorio, ficha: ficha)
        }
        try arquivos.removeItem(at: rascunho)
        return gravacao
    }

    // MARK: Volume

    struct Medida {
        var volume: Float // média (RMS)
        var pico: Float
    }

    static func medir(_ som: UnsafeBufferPointer<Float>, quadros: Int) -> [Medida] {
        stride(from: 0, to: som.count, by: quadros).map { inicio in
            let n = vDSP_Length(min(quadros, som.count - inicio))
            var medida = Medida(volume: 0, pico: 0)
            vDSP_rmsqv(som.baseAddress! + inicio, 1, &medida.volume, n)
            vDSP_maxmgv(som.baseAddress! + inicio, 1, &medida.pico, n)
            return medida
        }
    }

    /// Quanto aumentar em cada pedaço. Sobe o som baixo até o volume normal de conversa
    /// e alivia onde estouraria. Nunca abaixa quem já está bom.
    static func volume(_ medidas: [Medida]) -> [Float] {
        let decibeis = medidas.map { 20 * log10(max($0.volume, 1e-9)) }.filter { $0 > -110 }.sorted()
        guard !decibeis.isEmpty else { return medidas.map { _ in 1 } }
        let ruido = decibeis[decibeis.count / 10]
        let fala = decibeis.filter { $0 > ruido + 10 }
        let temFala = fala.count >= max(4, decibeis.count / 100)
        let nivel = temFala ? fala[fala.count / 2] : decibeis[decibeis.count * 95 / 100]
        let aumento = min(temFala ? 40 : 20, max(0, -23 - nivel))
        let ganho = pow(10, aumento / 20)

        // Limite de cada pedaço, olhando 1 s para cada lado e suavizando na mesma distância:
        // o volume desce antes do som alto chegar e nunca passa do limite.
        let teto = medidas.map { min(ganho, max(1, 0.85 / max($0.pico, 1e-9))) }
        let raio = 20
        let baixos = janelas(teto, raio: raio + 1) { $0.min()! }
        return janelas(baixos, raio: raio) { vDSP.mean($0) }
    }

    private static func janelas(_ valores: [Float], raio: Int, _ calcular: (ArraySlice<Float>) -> Float) -> [Float] {
        valores.indices.map { calcular(valores[max(0, $0 - raio)...min(valores.count - 1, $0 + raio)]) }
    }

    /// Resumo do som em até 400 alturas, na escala que o ouvido percebe.
    static func desenho(_ medidas: [Medida], _ ganhos: [Float]) -> [UInt8] {
        let pontos = min(400, medidas.count)
        return (0..<pontos).map { p in
            let trecho = (p * medidas.count / pontos)..<max(p * medidas.count / pontos + 1, (p + 1) * medidas.count / pontos)
            let maior = trecho.map { medidas[$0].volume * ganhos[$0] }.max() ?? 0
            return UInt8(max(0, min(100, (20 * log10(max(maior, 1e-9)) + 50) / 42 * 100)))
        }
    }

    // MARK: Arquivo

    /// Bits por segundo que o AAC aceita em cada taxa, com folga para voz.
    static func bits(_ taxa: Double) -> Int {
        switch taxa {
        case ..<12_000: 16_000
        case ..<22_000: 32_000
        case ..<40_000: 48_000
        default: 64_000
        }
    }

    private static func codificar(_ som: UnsafeBufferPointer<Float>, ganhos: [Float], taxa: Double, em destino: URL) throws {
        let arquivo = try AVAudioFile(forWriting: destino, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: taxa,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: bits(taxa),
        ], commonFormat: .pcmFormatFloat32, interleaved: false)

        let quadros = Int(taxa * passo)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: arquivo.processingFormat, frameCapacity: AVAudioFrameCount(quadros * 20)) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let saida = buffer.floatChannelData![0]
        var bloco = 0
        while bloco < ganhos.count {
            var cheios = 0
            for _ in 0..<20 where bloco < ganhos.count {
                let inicio = bloco * quadros
                let n = min(quadros, som.count - inicio)
                // Passa de um volume para o outro aos poucos, sem degrau.
                var de = ganhos[max(0, bloco - 1)]
                var salto = (ganhos[bloco] - de) / Float(quadros)
                vDSP_vrampmul(som.baseAddress! + inicio, 1, &de, &salto, saida + cheios, 1, vDSP_Length(n))
                cheios += n
                bloco += 1
            }
            var minimo: Float = -1, maximo: Float = 1
            vDSP_vclip(saida, 1, &minimo, &maximo, saida, 1, vDSP_Length(cheios))
            buffer.frameLength = AVAudioFrameCount(cheios)
            try arquivo.write(from: buffer)
        }
        arquivo.close()
    }
}
