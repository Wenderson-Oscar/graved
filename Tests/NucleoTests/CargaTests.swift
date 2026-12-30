import Darwin
import Foundation
import Testing
@testable import Nucleo

private func memoria() -> Int {
    var info = task_vm_info_data_t()
    var n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    withUnsafeMutablePointer(to: &info) { p in
        p.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { _ = task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) }
    }
    return Int(info.phys_footprint) / 1_000_000
}

private func processador() -> Double {
    var uso = rusage()
    getrusage(RUSAGE_SELF, &uso)
    return Double(uso.ru_utime.tv_sec + uso.ru_stime.tv_sec) + Double(uso.ru_utime.tv_usec + uso.ru_stime.tv_usec) / 1e6
}

/// Só roda quando pedido: CARGA=1 swift test -c release --filter duasHorasOuvindo
@Test(.enabled(if: ProcessInfo.processInfo.environment["CARGA"] != nil))
func duasHorasOuvindo() throws {
    let pasta = try PastaDeTeste()
    let m = MotorDeTeste(pasta.biblioteca)
    let minuto = Som.ruido(60, taxa: 48_000)
    m.tocar(minuto)
    let antes = (memoria(), processador())
    for _ in 0..<120 { autoreleasepool { m.tocar(minuto) } }
    let cpu = processador() - antes.1
    print("2 h de som: \(String(format: "%.1f", cpu)) s de processador (\(String(format: "%.2f", cpu / 72))% de um núcleo), memória \(antes.0) -> \(memoria()) MB")
    #expect(memoria() - antes.0 < 60)
    #expect(m.resultado().isEmpty)

    let relogio = ContinuousClock()
    var apps: [AppNoMicrofone] = []
    let consulta = relogio.measure { for _ in 0..<200 { apps = AppNoMicrofone.agora(); _ = Dispositivo.ids(); _ = Dispositivo.padrao() } }
    print("conferir apps e microfones: \(consulta / 200) por vez; agora: \(apps.map(\.nome))")

    // Dez mil gravações na pasta.
    let onda = [UInt8](repeating: 50, count: 400)
    for i in 0..<10_000 {
        let dia = pasta.url.appendingPathComponent("dia-\(i / 50)")
        if i % 50 == 0 { try FileManager.default.createDirectory(at: dia, withIntermediateDirectories: true) }
        let arquivo = dia.appendingPathComponent("\(i).m4a")
        FileManager.default.createFile(atPath: arquivo.path, contents: nil)
        try Ficha(inicio: Date(timeIntervalSince1970: Double(i)), taxa: 48_000, app: "Zoom", duracao: 60, onda: onda).gravar(em: arquivo)
    }
    var lidas = 0
    let listar = relogio.measure { lidas = pasta.biblioteca.listar().count }
    print("listar \(lidas) gravações: \(listar)")
}
