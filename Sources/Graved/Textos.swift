import Foundation
import Nucleo

/// Datas e durações como se fala.
enum Textos {
    /// Como o Mac está ajustado. Os testes trocam.
    static var mac: () -> Locale = { .current }

    /// O idioma é o do app. A região e o relógio de 12 ou 24 horas são os do Mac.
    private static var local: Locale {
        let mac = mac()
        var partes = Locale.Components(locale: mac)
        partes.languageComponents = .init(identifier: Idioma.atual.rawValue)
        partes.languageComponents.region = mac.region
        partes.hourCycle = mac.hourCycle
        return Locale(components: partes)
    }

    /// 09:05 · 9:05 AM
    static func hora(_ data: Date) -> String {
        let local = local, de24 = [.zeroToTwentyThree, .oneToTwentyFour].contains(local.hourCycle)
        return data.formatted(Date.FormatStyle(locale: local).hour(de24 ? .twoDigits(amPM: .omitted) : .defaultDigits(amPM: .abbreviated)).minute(.twoDigits))
    }

    /// As mais largas que podem aparecer: com AM e PM, uma hora ocupa mais que outra.
    static var horasMaisLargas: [String] {
        [0, 12].compactMap { Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: $0)) }.map(hora)
    }

    static func dia(_ data: Date, hoje: Date = Date()) -> String {
        let calendario = Calendar.current
        let dias = calendario.dateComponents([.day], from: calendario.startOfDay(for: data), to: calendario.startOfDay(for: hoje)).day ?? 0
        if dias == 0 { return t("Today", "Hoje") }
        if dias == 1 { return t("Yesterday", "Ontem") }
        let mesmoAno = calendario.component(.year, from: data) == calendario.component(.year, from: hoje)
        let formato = Date.FormatStyle(locale: local).weekday(.wide).day().month(.wide)
        let texto = data.formatted(mesmoAno ? formato : formato.year())
        return texto.prefix(1).uppercased() + texto.dropFirst()
    }

    /// 45 s · 2 min 05 s · 12 min · 1 h 02 min
    static func duracao(_ segundos: Double) -> String {
        let s = max(1, Int(segundos))
        if s < 60 { return "\(s) s" }
        if s < 600 { return s % 60 == 0 ? "\(s / 60) min" : "\(s / 60) min \(String(format: "%02d", s % 60)) s" }
        if s < 3600 { return "\(s / 60) min" }
        return "\(s / 3600) h \(String(format: "%02d", s % 3600 / 60)) min"
    }

    /// 0:42 · 12:05 · 1:02:05
    static func relogio(_ segundos: Double) -> String {
        let s = max(0, Int(segundos))
        let resto = String(format: "%02d", s % 60)
        return s < 3600 ? "\(s / 60):\(resto)" : "\(s / 3600):\(String(format: "%02d", s % 3600 / 60)):\(resto)"
    }

    /// 0.5× · 1× · 1.5×
    static func velocidade(_ vezes: Float) -> String {
        vezes.formatted(.number.precision(.fractionLength(0...1)).locale(local)) + "×"
    }

    static func tamanho(_ bytes: Int) -> String {
        Int64(bytes).formatted(.byteCount(style: .file).locale(local))
    }
}

extension Gravacao {
    var titulo: String { Self.titulo(app) }
    static func titulo(_ app: String?) -> String { app ?? Biblioteca.nomeSemApp }
}
