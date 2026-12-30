import AVFoundation
import Nucleo
import Observation

/// Toca uma gravação.
@MainActor @Observable
final class Tocador: NSObject, AVAudioPlayerDelegate {
    private(set) var gravacao: Gravacao?
    private(set) var tocando = false { didSet { if tocando != oldValue { aoTocar(tocando) } } }
    private(set) var falhou = false
    /// Muda a cada salto, para a tela redesenhar mesmo com o som parado.
    private(set) var saltos = 0

    static let velocidades: [Float] = [0.5, 0.9, 1, 1.5, 2, 2.5, 3]
    /// Vale para todas as gravações, até a pessoa escolher outra. A voz não fica fina nem grossa.
    var velocidade: Float = 1 {
        didSet {
            som?.rate = velocidade
            preferencias?.set(velocidade, forKey: Self.chave)
        }
    }

    @ObservationIgnored var aoTocar: (Bool) -> Void = { _ in }
    /// Para os testes não fazerem barulho.
    @ObservationIgnored var mudo = false
    @ObservationIgnored private var som: AVAudioPlayer?
    @ObservationIgnored private var preferencias: UserDefaults?
    private static let chave = "velocidade"

    var posicao: Double { som?.currentTime ?? 0 }

    /// Volta à velocidade da última vez e guarda as próximas escolhas. Só o app de verdade pede isso.
    func lembrar(em preferencias: UserDefaults) {
        let ultima = preferencias.float(forKey: Self.chave)
        if Self.velocidades.contains(ultima) { velocidade = ultima }
        self.preferencias = preferencias
    }

    func carregar(_ nova: Gravacao?) {
        guard nova?.id != gravacao?.id else { return }
        som?.stop()
        gravacao = nova
        som = nova.flatMap { try? AVAudioPlayer(contentsOf: $0.url) }
        // Um arquivo com defeito pode abrir sem ter uma duração nem uma posição que dê para mostrar.
        if let aberto = som, !(aberto.duration + aberto.currentTime).isFinite { som = nil }
        som?.delegate = self
        som?.enableRate = true
        som?.rate = velocidade
        if mudo { som?.volume = 0 }
        falhou = nova != nil && som == nil
        saltos += 1
        // Já estava ouvindo: a próxima continua tocando, para achar rápido a gravação certa.
        tocando = tocando && (som?.play() ?? false)
    }

    /// O arquivo mudou de pasta: o som já está aberto e continua, só o endereço é outro.
    func acompanhar(_ mudada: Gravacao) { gravacao = mudada }

    func alternar() {
        guard let som else { return }
        if tocando { som.pause() }
        tocando = !tocando && som.play()
    }

    func tocar() { if !tocando { alternar() } }
    func pausar() { if tocando { alternar() } }

    func irPara(_ segundos: Double) {
        guard let som else { return }
        som.currentTime = min(max(0, segundos), max(0, som.duration - 0.05))
        saltos += 1
    }

    func pular(_ segundos: Double) { irPara(posicao + segundos) }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let acabou = ObjectIdentifier(player)
        Task { @MainActor in
            guard let som = self.som, ObjectIdentifier(som) == acabou else { return }
            self.tocando = false
            self.saltos += 1
        }
    }
}
