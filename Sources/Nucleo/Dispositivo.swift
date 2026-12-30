import CoreAudio

/// Um microfone ligado ao Mac.
public struct Dispositivo: Equatable {
    public let id: AudioObjectID
    let embutido: Bool
    /// Fone Bluetooth e iPhone: deixar o microfone deles aberto o dia todo estraga
    /// o som da música e prende o celular. Só entram quando um app já está usando.
    let soComApp: Bool

    static func ids() -> [AudioObjectID] { Hal.lista(Hal.sistema, kAudioHardwarePropertyDevices) }

    static func todos() -> [Dispositivo] {
        ids().compactMap { id in
            guard !Hal.lista(id, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput).isEmpty else { return nil }
            let ligacao = Hal.ler(id, kAudioDevicePropertyTransportType, senao: UInt32(0))
            let semFio = [kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE,
                          kAudioDeviceTransportTypeContinuityCaptureWired, kAudioDeviceTransportTypeContinuityCaptureWireless]
            return Dispositivo(id: id, embutido: ligacao == kAudioDeviceTransportTypeBuiltIn, soComApp: semFio.contains(ligacao))
        }
    }

    static func padrao() -> AudioObjectID {
        Hal.ler(Hal.sistema, kAudioHardwarePropertyDefaultInputDevice, senao: AudioObjectID(0))
    }

    /// Qual microfone gravar: o que um app está usando agora; senão, o padrão do Mac.
    /// Ligações com tratamento de voz usam um aparelho interno, que não aparece para os outros apps:
    /// nesse caso vale o padrão do Mac.
    static func escolher(emUso: [AudioObjectID], temApp: Bool, padrao: AudioObjectID, entre todos: [Dispositivo]) -> Dispositivo? {
        for id in emUso {
            if let usado = todos.first(where: { $0.id == id }) { return usado }
        }
        if let escolhido = todos.first(where: { $0.id == padrao }), !escolhido.soComApp || temApp { return escolhido }
        return todos.first(where: \.embutido)
    }

    /// O som sai pelo alto-falante (e não por um fone)? Então o microfone ouve o que o Mac toca.
    public static func saidaNoAltoFalante() -> Bool {
        let saida = Hal.ler(Hal.sistema, kAudioHardwarePropertyDefaultOutputDevice, senao: AudioObjectID(0))
        switch Hal.ler(saida, kAudioDevicePropertyTransportType, senao: UInt32(0)) {
        case kAudioDeviceTransportTypeBuiltIn:
            let foneComFio: UInt32 = 0x6864_706E // 'hdpn'
            return Hal.ler(saida, kAudioDevicePropertyDataSource, kAudioObjectPropertyScopeOutput, senao: UInt32(0)) != foneComFio
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort, kAudioDeviceTransportTypeAirPlay:
            return true
        default:
            return false
        }
    }
}
