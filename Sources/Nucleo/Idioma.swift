import Observation
import os

/// Os idiomas do app. Inglês até a pessoa escolher outro.
public enum Idioma: String, CaseIterable, Sendable {
    case ingles = "en"
    case portugues = "pt-BR"

    /// O que está em uso. A tela acompanha a troca na hora.
    public static var atual: Idioma {
        get { Escolhido.unico.idioma }
        set { Escolhido.unico.idioma = newValue }
    }
}

/// O mesmo texto nos dois idiomas, lado a lado: quem muda um vê o outro.
public func t(_ ingles: String, _ portugues: String) -> String { Idioma.atual == .ingles ? ingles : portugues }

/// Com trava: a tela lê e troca, e a fila de salvar também lê, para dar nome aos arquivos.
@Observable private final class Escolhido: Sendable {
    static let unico = Escolhido()
    @ObservationIgnored private let trava = OSAllocatedUnfairLock(initialState: Idioma.ingles)

    var idioma: Idioma {
        get { access(keyPath: \.idioma); return trava.withLock { $0 } }
        set { withMutation(keyPath: \.idioma) { trava.withLock { $0 = newValue } } }
    }
}
