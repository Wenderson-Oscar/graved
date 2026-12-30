import Nucleo
import SwiftUI

/// Os dois idiomas no pé das pastas, sempre à vista: quem abre o app e não lê o idioma dele acha o seu pelo nome.
struct EscolhaDeIdioma: View {
    var body: some View {
        Picker(t("Language", "Idioma"), selection: Binding(get: { Idioma.atual }, set: { $0.escolher() })) {
            ForEach(Idioma.allCases, id: \.self) { Text($0.nome) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.small)
        .tint(Color(nsColor: .unemphasizedSelectedContentBackgroundColor)) // sem o azul: seria o ponto mais forte da janela, para algo que se usa uma vez
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension Idioma {
    /// Cada um no próprio idioma.
    var nome: String { self == .ingles ? "English" : "Português" }

    /// É onde o macOS guarda o idioma de cada app: a escolha feita aqui vale também para o que é dele (o painel de escolher pasta),
    /// e a feita em Ajustes do Sistema vale aqui.
    private static let chave = "AppleLanguages"
    /// Só o app de verdade guarda. Nos testes a escolha some quando eles acabam.
    @MainActor static var preferencias: UserDefaults?

    /// Ao abrir, antes de qualquer tela. Quem nunca escolheu vê em inglês, seja qual for o idioma do Mac.
    @MainActor static func ler(_ preferencias: UserDefaults, de app: String) {
        self.preferencias = preferencias
        let escolhidos = preferencias.persistentDomain(forName: app)?[chave] as? [String]
        guard let primeiro = escolhidos?.first else { return ingles.escolher() }
        atual = primeiro.hasPrefix("pt") ? .portugues : .ingles
    }

    @MainActor func escolher() {
        Self.atual = self
        Self.preferencias?.set([rawValue], forKey: Self.chave)
    }
}
