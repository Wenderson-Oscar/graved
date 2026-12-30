import Foundation

/// Um dado grudado num arquivo ou numa pasta (atributo estendido): vai junto para onde ele for.
enum Atributo {
    static func ler(_ nome: String, de url: URL) -> Data? {
        let tamanho = getxattr(url.path, nome, nil, 0, 0, 0)
        guard tamanho > 0 else { return nil }
        var dados = Data(count: tamanho)
        let lidos = dados.withUnsafeMutableBytes { getxattr(url.path, nome, $0.baseAddress, tamanho, 0, 0) }
        return lidos == tamanho ? dados : nil
    }

    /// Nil tira o que estava lá.
    static func gravar(_ dados: Data?, _ nome: String, em url: URL) throws {
        let erro = dados.map { dados in dados.withUnsafeBytes { setxattr(url.path, nome, $0.baseAddress, dados.count, 0, 0) } } ?? removexattr(url.path, nome, 0)
        guard erro == 0 || (dados == nil && errno == ENOATTR) else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }
}
