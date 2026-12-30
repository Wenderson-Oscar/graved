import Foundation

/// Gravação em andamento: o som vai direto para o disco, sem compactar.
/// Se o app fechar ou o Mac desligar no meio, o que já foi gravado continua lá
/// e vira gravação normal quando o app abrir de novo.
final class Rascunho {
    static let extensao = "som"

    let url: URL
    private let taxa: Double
    private let arquivo: FileHandle

    init(em pasta: URL, ficha: Ficha) throws {
        taxa = ficha.taxa
        var destino: URL
        var n = 0
        repeat {
            let nome = String(Int(ficha.inicio.timeIntervalSince1970 * 1000)) + (n == 0 ? "" : "-\(n)")
            destino = pasta.appendingPathComponent(nome).appendingPathExtension(Self.extensao)
            n += 1
        } while FileManager.default.fileExists(atPath: destino.path)
        guard FileManager.default.createFile(atPath: destino.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        url = destino
        try ficha.gravar(em: destino)
        arquivo = try FileHandle(forWritingTo: destino)
    }

    func escrever(_ amostras: [Float]) throws {
        try amostras.withUnsafeBytes { try arquivo.write(contentsOf: Data($0)) }
    }

    /// Fecha e joga fora o que passou de `segundos`.
    func fechar(manter segundos: Double) throws {
        let bytes = UInt64(max(0, segundos) * taxa) * UInt64(MemoryLayout<Float>.size)
        if bytes < (try arquivo.seekToEnd()) { try arquivo.truncate(atOffset: bytes) }
        try arquivo.close()
    }
}
