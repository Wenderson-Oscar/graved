import Nucleo
import SwiftUI

/// A coluna da esquerda: tudo, o que ainda não tem pasta, e as pastas de quem usa.
struct BarraDePastas: View {
    @Bindable var modelo: Modelo

    var body: some View {
        List(selection: $modelo.lugar) {
            linha(t("All", "Todas"), "waveform", .todas)
            if !modelo.pastas.isEmpty {
                linha(t("No Folder", "Sem pasta"), "tray", .semPasta).recebe(modelo, em: nil)
                Section(t("Folders", "Pastas")) {
                    ForEach(modelo.pastas) { Ramo(pasta: $0, modelo: modelo) }
                }
            }
        }
        .onDeleteCommand { if case let .pasta(id) = modelo.lugar { modelo.pedirParaApagar(pasta: id) } }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 12) {
                Button { modelo.pedidoDePasta = .init() } label: {
                    Label(t("New Folder", "Nova pasta"), systemImage: "plus.circle").frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                EscolhaDeIdioma()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    private func linha(_ nome: String, _ icone: String, _ lugar: Modelo.Lugar) -> some View {
        Label(nome, systemImage: icone).badge(modelo.contagem[lugar] ?? 0).tag(lugar)
    }
}

/// Uma pasta e, dentro dela, as subpastas.
private struct Ramo: View {
    let pasta: Pasta
    let modelo: Modelo

    var body: some View {
        if pasta.subpastas.isEmpty {
            linha
        } else {
            DisclosureGroup(isExpanded: aberta) {
                ForEach(pasta.subpastas) { Ramo(pasta: $0, modelo: modelo) }
            } label: {
                linha
            }
        }
    }

    private var aberta: Binding<Bool> {
        Binding(get: { !modelo.recolhidas.contains(pasta.id) },
                set: { if $0 { modelo.recolhidas.remove(pasta.id) } else { modelo.recolhidas.insert(pasta.id) } })
    }

    private var linha: some View {
        Label(pasta.nome, systemImage: pasta.minimo == nil ? "folder" : "folder.badge.gearshape")
            .lineLimit(1)
            .help(modelo.regra(pasta) ?? "")
            .badge(modelo.contagem[.pasta(pasta.id)] ?? 0)
            .tag(Modelo.Lugar.pasta(pasta.id))
            .itemProvider { NSItemProvider(object: modelo.biblioteca.local(pasta.id) as NSURL) }
            .recebe(modelo, em: pasta.id)
            .contextMenu {
                Button(t("New Subfolder…", "Nova subpasta…")) { modelo.pedidoDePasta = .init(mae: pasta.id) }
                Button(t("Rename…", "Renomear…")) { modelo.pedidoDePasta = .init(renomear: pasta.id) }
                Button(OQueRecebe.convite) { modelo.pedidoDePasta = .init(receber: pasta) }
                Menu(t("Put Inside", "Colocar dentro de")) {
                    Button(t("No Folder", "Nenhuma pasta")) { modelo.mover(pasta: pasta.id, para: nil) }.disabled(Pasta.mae(pasta.id) == nil)
                    Divider()
                    ForEach(modelo.todasAsPastas.filter { !Pasta.contem(pasta.id, $0.id) }) { outra in
                        Button(outra.caminho) { modelo.mover(pasta: pasta.id, para: outra.id) }.disabled(Pasta.mae(pasta.id) == outra.id)
                    }
                }
                Button(t("Show in Finder", "Mostrar no Finder")) { modelo.mostrarNoFinder([modelo.biblioteca.local(pasta.id)]) }
                Divider()
                Button(t("Delete Folder", "Apagar pasta")) { modelo.pedirParaApagar(pasta: pasta.id) }
            }
    }
}

/// Aceita gravações e pastas arrastadas até a linha, e acende enquanto elas estão em cima.
private struct Recebe: ViewModifier {
    let modelo: Modelo
    let pasta: String?
    @State private var emCima = false

    func body(content: Content) -> some View {
        content
            // A linha inteira aceita, não só a altura do texto.
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
            .contentShape(.rect)
            .dropDestination(for: URL.self) { urls, _ in modelo.soltaram(urls, em: pasta) } isTargeted: { emCima = $0 }
            .listRowInsets(EdgeInsets())
            .listRowBackground(emCima ? RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.35)).padding(.horizontal, 10) : nil)
    }
}

private extension View {
    func recebe(_ modelo: Modelo, em pasta: String?) -> some View { modifier(Recebe(modelo: modelo, pasta: pasta)) }
}

/// Para onde as gravações escolhidas podem ir. O mesmo menu no botão da barra e no botão direito.
struct DestinosDasGravacoes: View {
    let modelo: Modelo
    let ids: Set<URL>

    var body: some View {
        let ondeEstao = Set(modelo.gravacoes.lazy.filter { ids.contains($0.id) }.map(\.pasta))
        if !modelo.pastas.isEmpty {
            Button(t("No Folder", "Sem pasta")) { modelo.mover(ids, para: nil) }.disabled(ondeEstao == [nil])
            Divider()
            ForEach(modelo.todasAsPastas) { pasta in
                Button(pasta.caminho) { modelo.mover(ids, para: pasta.id) }.disabled(ondeEstao == [pasta.id])
            }
            Divider()
        }
        Button(t("New Folder…", "Nova pasta…")) { modelo.pedidoDePasta = .init(levando: ids) }
        Button(t("Somewhere Else on This Mac…", "Outro lugar do Mac…")) { modelo.escolherLugarFora(ids) }
    }
}

/// Dentro de uma pasta: o que ela recebe sozinha, e onde mudar isso.
struct OQueRecebe: View {
    let pasta: Pasta
    let modelo: Modelo
    static var convite: String { t("Receive Recordings Automatically…", "Receber gravações automaticamente…") }

    var body: some View {
        let regra = modelo.regra(pasta)
        HStack(spacing: 12) { // nas mesmas colunas do estado, logo acima
            Image(systemName: "folder.badge.gearshape").foregroundStyle(.secondary).frame(width: 24, alignment: .leading)
            HStack(spacing: 8) {
                if let regra { Text(regra).foregroundStyle(.secondary) }
                Button(regra == nil ? Self.convite : t("Change…", "Alterar…")) { modelo.pedidoDePasta = .init(receber: pasta) }.buttonStyle(.link)
            }
            Spacer(minLength: 0)
        }
        .font(.subheadline)
        .lineLimit(1)
        .padding(.horizontal, 16)
        .frame(height: 32)
    }
}

private extension Modelo {
    /// Nil: na pasta só entra o que a pessoa colocar.
    func regra(_ pasta: Pasta) -> String? {
        guard let minimo = pasta.minimo else { return nil }
        guard let teto = teto(de: minimo, fora: pasta.id) else { return t("Receives new recordings of \(minimo) min or more", "Recebe novas gravações a partir de \(minimo) min") }
        return t("Receives new recordings of \(minimo) to \(teto) min", "Recebe novas gravações de \(minimo) a \(teto) min")
    }
}

/// A janelinha de uma pasta: criar, mudar o nome ou dizer o que ela recebe sozinha.
struct FolhaDaPasta: View {
    let modelo: Modelo
    let pedido: Modelo.PedidoDePasta
    @State private var nome: String
    @State private var mae: String?
    @State private var recebe: Bool
    @State private var minutos: String
    @State private var trazer = false
    @State private var falhou = false
    @Environment(\.dismiss) private var fechar

    init(modelo: Modelo, pedido: Modelo.PedidoDePasta) {
        self.modelo = modelo
        self.pedido = pedido
        _nome = State(initialValue: pedido.renomear.map(Pasta.nome) ?? "")
        _mae = State(initialValue: pedido.renomear.flatMap(Pasta.mae) ?? pedido.mae)
        _recebe = State(initialValue: pedido.receber != nil) // quem veio por aqui quer ligar, ou mudar o tamanho
        _minutos = State(initialValue: "\(pedido.receber?.minimo ?? 1)")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(titulo).font(.headline)
            if pedido.receber == nil { nomeELugar }
            if pedido.renomear == nil, pedido.levando.isEmpty { oQueRecebe }
            // Lugar fixo: o aviso aparece sem empurrar os botões.
            let (serve, aviso) = conferido
            Text(aviso ?? " ").font(.subheadline).foregroundStyle(serve && !falhou ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red)).lineLimit(1).truncationMode(.middle)
            HStack {
                Spacer()
                Button(t("Cancel", "Cancelar"), role: .cancel) { fechar() }.keyboardShortcut(.cancelAction)
                Button(acao, action: confirmar).keyboardShortcut(.defaultAction).disabled(!serve)
            }
        }
        .padding(20)
        .frame(width: 380)
        .onChange(of: nome) { falhou = false }
    }

    private var nomeELugar: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                Text(t("Name", "Nome"))
                TextField(t("Name", "Nome"), text: $nome, prompt: Text(t("E.g. Work", "Ex.: Trabalho"))).labelsHidden()
            }
            if pedido.renomear == nil, !modelo.pastas.isEmpty {
                GridRow {
                    Text(t("Inside", "Dentro de"))
                    Picker(t("Inside", "Dentro de"), selection: $mae) {
                        Text(t("No Folder", "Nenhuma pasta")).tag(String?.none)
                        Divider()
                        ForEach(modelo.todasAsPastas) { Text($0.caminho).tag(String?.some($0.id)) }
                    }
                    .labelsHidden()
                    .larguraToda()
                }
            }
        }
    }

    private var oQueRecebe: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Toggle(t("Receive new recordings of", "Receber novas gravações a partir de"), isOn: $recebe)
                Stepper(value: Binding(get: { minimo ?? 1 }, set: { minutos = "\($0)" }), in: Pasta.minimos) {
                    TextField(t("Minutes", "Minutos"), text: $minutos).labelsHidden().multilineTextAlignment(.trailing).frame(width: 32)
                }
                .disabled(!recebe)
                Text(t("min or more", "min"))
            }
            Toggle(tambemAsAntigas, isOn: $trazer).disabled(!recebe || jaGravadas.isEmpty).padding(.leading, 20)
        }
    }

    /// Nil enquanto o que está escrito não é um número que sirva.
    private var minimo: Int? {
        Int(minutos.trimmingCharacters(in: .whitespaces)).flatMap { Pasta.minimos.contains($0) ? $0 : nil }
    }

    private var jaGravadas: Set<URL> { minimo.map { modelo.semPasta(aPartirDe: $0, para: pedido.receber?.id) } ?? [] }

    private var tambemAsAntigas: String {
        switch jaGravadas.count {
        case 0: t("Also bring older recordings with no folder", "Trazer também gravações antigas sem pasta")
        case 1: t("Also bring 1 older recording with no folder", "Trazer também 1 gravação antiga sem pasta")
        case let n: t("Also bring \(n) older recordings with no folder", "Trazer também \(n) gravações antigas sem pasta")
        }
    }

    private var titulo: String {
        if let pasta = pedido.receber { return pasta.nome }
        if let pasta = pedido.renomear { return t("Rename \(Pasta.nome(pasta))", "Renomear \(Pasta.nome(pasta))") }
        return switch pedido.levando.count {
        case 0: t("New Folder", "Nova pasta")
        case 1: t("New Folder for This Recording", "Nova pasta para esta gravação")
        case let n: t("New Folder for \(n) Recordings", "Nova pasta para \(n) gravações")
        }
    }

    private var acao: String {
        if pedido.receber != nil { return t("Save", "Salvar") }
        if pedido.renomear != nil { return t("Rename", "Renomear") }
        return pedido.levando.isEmpty ? t("Create", "Criar") : t("Create and Move", "Criar e mover")
    }

    /// Confere enquanto a pessoa escreve, para o botão nunca falhar à toa.
    private var conferido: (serve: Bool, aviso: String?) {
        do {
            if pedido.receber == nil { _ = try modelo.biblioteca.caminho(nome, em: mae, atual: pedido.renomear) }
            if falhou { return (true, t("macOS didn’t accept this name. Try a shorter one.", "O macOS não aceitou esse nome. Tente um mais curto.")) }
            guard recebe else { return (true, nil) }
            guard let minimo else { return (false, t("A whole number from 1 to 60.", "Um número inteiro, de 1 a 60.")) }
            guard let outra = modelo.quemPede(minimo, fora: pedido.receber?.id) else { return (true, nil) }
            return (true, t("These go to \(outra.nome) today. Now they’ll come here.", "Hoje elas vão para \(outra.nome). Passam a vir para cá."))
        } catch NomeRecusado.repetido {
            return (false, t("There’s already a folder with this name here.", "Já existe uma pasta com esse nome aqui."))
        } catch NomeRecusado.doDia {
            return (false, t("This name belongs to the automatic folder for that day.", "Esse nome já é o da pasta automática do dia."))
        } catch {
            return (false, nil)
        }
    }

    private func confirmar() {
        let recebendo = recebe ? minimo : nil, levando = recebe && trazer ? jaGravadas : pedido.levando
        do {
            if let pasta = pedido.receber {
                modelo.mudarMinimo(de: pasta.id, para: recebendo, trazendo: levando)
            } else if let pasta = pedido.renomear {
                try modelo.renomear(pasta, para: nome)
            } else {
                try modelo.criarPasta(nome, em: mae, recebendo: recebendo, levando: levando)
            }
            fechar()
        } catch {
            falhou = true
        }
    }
}

private extension View {
    /// Da largura do campo de cima. O macOS 26 encolhe o menu até o maior nome dele.
    @ViewBuilder func larguraToda() -> some View {
        if #available(macOS 26, *) { buttonSizing(.flexible) } else { self }
    }
}

extension Pasta {
    /// "Trabalho › Clientes"
    var caminho: String { Self.caminho(id) }
    static func caminho(_ id: String) -> String { id.split(separator: "/").map { nome(String($0)) }.joined(separator: " › ") }
}
