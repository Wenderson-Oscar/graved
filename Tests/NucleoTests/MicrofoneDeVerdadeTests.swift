import Foundation
import Testing
@testable import Nucleo

private let segundos = ProcessInfo.processInfo.environment["MICROFONE"].flatMap(Double.init)

/// Abre o microfone de verdade. Só roda quando pedido: MICROFONE=20 swift test --filter microfoneDeVerdade
/// Com SO_COM_APP=1, o microfone fica fechado até outro app usar.
/// Grava numa pasta temporária, mostra só números e apaga tudo no fim.
@Test(.enabled(if: segundos != nil))
func microfoneDeVerdade() throws {
    let pasta = try PastaDeTeste()
    let comeco = Date()
    func tempo(_ d: Date = Date()) -> String { String(format: "%5.1f s", d.timeIntervalSince(comeco)) }
    let motor = Motor(biblioteca: pasta.biblioteca) { aviso in
        switch aviso {
        case let .fase(.gravando(app, _, desde)): print(tempo(), "gravando \(app ?? "sem app"), desde \(tempo(desde))")
        case let .fase(fase): print(tempo(), fase)
        case let .salva(g): print(tempo(), "salva: \(g.app ?? "sem app"), \(String(format: "%.1f", g.duracao)) s")
        case .salvando: break
        }
    }
    motor.usarSoComApp(ProcessInfo.processInfo.environment["SO_COM_APP"] != nil)
    motor.ligar()
    Thread.sleep(forTimeInterval: segundos!)
    let pronto = DispatchSemaphore(value: 0)
    motor.encerrar { pronto.signal() }
    pronto.wait()
    motor.esperar()
    for g in pasta.biblioteca.listar().reversed() {
        let som = try Som.ler(g.url)
        let porSegundo = stride(from: 0, to: som.count, by: 48_000).map { Int(Som.decibeis(som[$0..<min(som.count, $0 + 48_000)])) }
        print("volume por segundo de \(g.app ?? "sem app"): \(porSegundo)")
    }
}
