import AppKit
import CoreAudio

@_silgen_name("responsibility_get_pid_responsible_for_pid")
private func pidResponsavel(_ pid: pid_t) -> pid_t

/// Um app que está com o microfone aberto agora (ligação, reunião, ditado).
public struct AppNoMicrofone: Equatable {
    public let nome: String
    /// Identificador do app (ex.: net.whatsapp.WhatsApp), usado para achar o ícone.
    public let pacote: String?
    let microfones: [AudioObjectID]

    /// A Siri escuta o tempo todo; não é uma conversa.
    private static let ignorados: Set<String> = ["com.apple.corespeechd", "com.apple.CoreSpeech"]
    /// Processos do sistema que trabalham em nome de um app conhecido.
    private static let apelidos = ["com.apple.avconferenced": "FaceTime", "com.apple.WebKit.GPU": "Safari"]

    static func agora() -> [AppNoMicrofone] {
        var achados: [AppNoMicrofone] = []
        for processo in Hal.lista(Hal.sistema, kAudioHardwarePropertyProcessObjectList) {
            guard Hal.ler(processo, kAudioProcessPropertyIsRunningInput, senao: UInt32(0)) == 1 else { continue }
            let pid = Hal.ler(processo, kAudioProcessPropertyPID, senao: pid_t(-1))
            let identificador = Hal.texto(processo, kAudioProcessPropertyBundleID) ?? ""
            guard pid > 0, pid != getpid(), !ignorados.contains(identificador) else { continue }

            let dono = NSRunningApplication(processIdentifier: pidResponsavel(pid)) ?? NSRunningApplication(processIdentifier: pid)
            let nome = limpar(dono?.localizedName ?? apelidos[identificador] ?? identificador.split(separator: ".").last.map(String.init) ?? "")
            guard !achados.contains(where: { $0.nome == nome }) else { continue }
            achados.append(AppNoMicrofone(nome: nome, pacote: dono?.bundleIdentifier,
                                          microfones: Hal.lista(processo, kAudioProcessPropertyDevices, kAudioObjectPropertyScopeInput)))
        }
        return achados
    }

    /// Nome que pode virar nome de arquivo. O WhatsApp, por exemplo, traz um caractere invisível no começo.
    static func limpar(_ nome: String) -> String {
        let limpo = String(String.UnicodeScalarView(nome.unicodeScalars.filter {
            $0.properties.generalCategory != .format && $0.properties.generalCategory != .control && $0 != "/" && $0 != ":"
        })).trimmingCharacters(in: .whitespaces)
        return limpo.isEmpty ? t("Unknown App", "Outro app") : limpo
    }
}
