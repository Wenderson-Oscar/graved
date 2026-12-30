import Nucleo
import SwiftUI

/// A janela inteira: as pastas à esquerda e, à direita, o que está acontecendo, a lista por dia e o tocador.
/// As partes têm lugar fixo: nada empurra a lista quando o estado muda.
struct Janela: View {
    @Bindable var modelo: Modelo
    /// A lista que nasce junto com a janela já vem com o teclado. Pedido de novo, ele ficaria guardado no SwiftUI e, mais tarde, sairia das pastas sozinho.
    private let nasceuComLista: Bool
    @FocusState private var teclado: Coluna?
    @State private var abriu = false

    private enum Coluna { case pastas, lista }

    init(modelo: Modelo) {
        self.modelo = modelo
        nasceuComLista = !modelo.dias.isEmpty
    }

    /// A janela do macOS com este conteúdo. Já nasce com o `delegado`: é dele a fila do "Desfazer", e ela só pergunta uma vez, ao montar a tela.
    static func criar(_ modelo: Modelo, delegado: NSWindowDelegate?) -> NSWindow {
        let tela = Janela(modelo: modelo), conteudo = NSHostingController(rootView: tela)
        conteudo.sceneBridgingOptions = .all
        // Nasce no tamanho final: se os botões do topo não cabem nem por um instante, sobra uma bolinha de vidro no lugar.
        let tamanho = NSRect(x: 0, y: 0, width: 760, height: 680)
        conteudo.view.frame = tamanho
        let nova = JanelaDoMac(contentRect: tamanho, styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: true)
        nova.delegate = delegado
        nova.contentViewController = conteudo
        nova.title = tela.titulo // depois ele muda sozinho, junto com a pasta aberta
        nova.isReleasedWhenClosed = false
        nova.setContentSize(tamanho.size)
        nova.layoutIfNeeded()
        nova.pastasFixas = colunas(conteudo.view)?.splitViewItems.first?.observe(\.canCollapse, options: .initial) { pastas, _ in
            if pastas.canCollapse { pastas.canCollapse = false } // o SwiftUI religa a cada mudança na tela
        }
        return nova
    }

    /// As pastas ficam sempre à vista: arrastar a divisória até a borda as esconderia, sem um jeito claro de trazê-las de volta.
    private final class JanelaDoMac: NSWindow { var pastasFixas: NSKeyValueObservation? }

    /// Quem cuida das colunas por baixo do SwiftUI.
    private static func colunas(_ vista: NSView) -> NSSplitViewController? {
        ((vista as? NSSplitView)?.delegate as? NSSplitViewController) ?? vista.subviews.lazy.compactMap(colunas).first
    }

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            BarraDePastas(modelo: modelo)
                .focused($teclado, equals: .pastas)
                .toolbar(removing: .sidebarToggle)
                .navigationSplitViewColumnWidth(min: 170, ideal: 210, max: 320)
        } detail: {
            conteudo
        }
        .onKeyPress(.space) { modelo.tocador.alternar(); return .handled } // em qualquer coluna
        .navigationTitle(titulo)
        .navigationSubtitle(resumo)
        .sheet(item: $modelo.pedidoDePasta) { FolhaDaPasta(modelo: modelo, pedido: $0).id($0.id) }
        .confirmationDialog(perguntaDeApagar, isPresented: apagandoPasta, presenting: modelo.pastaParaApagar) { pasta in
            Button(t("Delete Folder Only", "Apagar só a pasta")) { modelo.apagar(pasta: pasta, comGravacoes: false) }
            Button(t("Delete Folder and Recordings", "Apagar com as gravações"), role: .destructive) { modelo.apagar(pasta: pasta, comGravacoes: true) }
            Button(t("Cancel", "Cancelar"), role: .cancel) {}
        } message: { pasta in
            let n = modelo.dentro(de: pasta).count
            Text(n == 1
                ? t("Its recording can go to No Folder or to the Trash.", "Ela tem 1 gravação, que pode voltar para Sem pasta ou ir para a Lixeira.")
                : t("Its \(n) recordings can go to No Folder or to the Trash.", "Ela tem \(n) gravações, que podem voltar para Sem pasta ou ir para a Lixeira."))
        }
    }

    private var perguntaDeApagar: String {
        let nome = modelo.pastaParaApagar.map(Pasta.nome) ?? ""
        return t("Delete the folder \(nome)?", "Apagar a pasta \(nome)?")
    }

    private var apagandoPasta: Binding<Bool> {
        Binding(get: { modelo.pastaParaApagar != nil }, set: { if !$0 { modelo.pastaParaApagar = nil } })
    }

    private var conteudo: some View {
        VStack(spacing: 0) {
            FaixaDeEstado(modelo: modelo)
            Divider()
            if case let .pasta(id) = modelo.lugar, let pasta = modelo.todasAsPastas.first(where: { $0.id == id }) { OQueRecebe(pasta: pasta, modelo: modelo) }
            lista
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) { aviso }
            if !modelo.gravacoes.isEmpty {
                Divider()
                PainelDeOuvir(tocador: modelo.tocador)
            }
        }
        .frame(minWidth: 470, minHeight: 480) // com menos, os botões do topo não cabem
        .toolbar {
            // Ficam sempre no lugar: sem nenhum item, a barra encolhe e a lista pula.
            ToolbarItem {
                Menu {
                    DestinosDasGravacoes(modelo: modelo, ids: modelo.selecao)
                } label: {
                    Label(t("Move to", "Mover para"), systemImage: "folder").labelStyle(.titleAndIcon)
                }
                .disabled(modelo.selecao.isEmpty)
                .help(t("Put in a folder", "Guardar em uma pasta"))
            }
            ToolbarItem {
                Menu {
                    Picker(t("Show", "Mostrar"), selection: $modelo.filtro) {
                        Text(t("All Apps", "Todos os apps")).tag(Modelo.Filtro.tudo)
                        Divider()
                        ForEach(modelo.apps, id: \.self) { Text(Gravacao.titulo($0)).tag(Modelo.Filtro.app($0)) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } label: {
                    Text(nomeDoFiltro)
                }
                .disabled(modelo.apps.isEmpty)
                .help(t("Show recordings from one app only", "Mostrar só as gravações de um app"))
            }
        }
    }

    private var titulo: String {
        switch modelo.lugar {
        case .todas: t("Recordings", "Gravações")
        case .semPasta: t("No Folder", "Sem pasta")
        case let .pasta(id): Pasta.nome(id)
        }
    }

    /// Curto: se os botões do topo não cabem, o macOS esconde alguns num ">>" e nem sempre os devolve.
    private var nomeDoFiltro: String {
        guard case let .app(app) = modelo.filtro else { return t("All Apps", "Todos os apps") }
        let nome = Gravacao.titulo(app)
        return nome.count > 18 ? nome.prefix(17) + "…" : nome
    }

    private var resumo: String {
        let visiveis = modelo.dias.flatMap(\.gravacoes)
        guard !visiveis.isEmpty else { return "" }
        let quantas = visiveis.count == 1 ? t("1 recording", "1 gravação") : t("\(visiveis.count) recordings", "\(visiveis.count) gravações")
        return "\(quantas) · \(Textos.tamanho(visiveis.reduce(0) { $0 + $1.bytes }))"
    }

    @ViewBuilder private var lista: some View {
        if modelo.gravacoes.isEmpty {
            if modelo.carregou { vazio } else { Color.clear }
        } else if modelo.dias.isEmpty {
            pastaVazia
        } else {
            List(selection: $modelo.selecao) {
                ForEach(modelo.dias) { dia in
                    Section(Textos.dia(dia.id)) {
                        ForEach(dia.gravacoes) { gravacao in
                            Linha(gravacao: gravacao, tocando: modelo.tocador.tocando && modelo.tocador.gravacao?.id == gravacao.id,
                                  pasta: modelo.lugar == .todas ? gravacao.pasta : nil) {
                                if modelo.tocador.gravacao?.id == gravacao.id { modelo.tocador.alternar() } else { modelo.ouvir(gravacao) }
                            }
                            .listRowSeparator(.hidden)
                            .itemProvider { NSItemProvider(object: gravacao.url as NSURL) } // arrasta todas as escolhidas
                        }
                    }
                    .listSectionSeparator(.hidden)
                }
            }
            .listStyle(.inset)
            .focused($teclado, equals: .lista)
            .onAppear { // setas e apagar já valem ao abrir, sem tirar o teclado de quem anda pelas pastas
                if abriu ? teclado != .pastas : !nasceuComLista { teclado = .lista }
                abriu = true
            }
            .contextMenu(forSelectionType: URL.self) { ids in
                if let gravacao = modelo.gravacoes.first(where: { ids.contains($0.id) }) {
                    if ids.count == 1 { Button(t("Play", "Ouvir")) { modelo.ouvir(gravacao) } }
                    Menu(t("Move to", "Mover para")) { DestinosDasGravacoes(modelo: modelo, ids: ids) }
                    Button(t("Show in Finder", "Mostrar no Finder")) { modelo.mostrarNoFinder(ids) }
                    Divider()
                    Button(ids.count == 1 ? t("Delete", "Apagar") : t("Delete \(ids.count) Recordings", "Apagar \(ids.count) gravações")) { modelo.apagar(ids) }
                }
            } primaryAction: { ids in
                if ids.count == 1, let gravacao = modelo.gravacoes.first(where: { ids.contains($0.id) }) { modelo.ouvir(gravacao) }
            }
            .onDeleteCommand { modelo.apagar(modelo.selecao) }
            .onKeyPress(.leftArrow) { modelo.tocador.pular(-15); return .handled }
            .onKeyPress(.rightArrow) { modelo.tocador.pular(15); return .handled }
        }
    }

    @ViewBuilder private var vazio: some View {
        if modelo.fase == .pedindoPermissao {
            ContentUnavailableView(t("Almost There", "Quase pronto"), systemImage: "mic", description: Text(
                t("macOS asked if Graved can use the microphone. If you allow it, it records on its own whenever an app uses the microphone, until you pause or quit it.",
                  "O macOS perguntou se o Graved pode usar o microfone. Se você permitir, ele grava sozinho sempre que um app usar o microfone, até você pausar ou sair.")))
        } else if modelo.fase == .semPermissao {
            ContentUnavailableView(t("Microphone Access Needed", "Falta permitir o microfone"), systemImage: "mic.slash", description: Text(
                t("In Settings, turn on Graved in the Microphone list. From then on, it records on its own.", "Em Ajustes, na lista Microfone, ligue o Graved. A partir daí, ele grava sozinho.")))
        } else {
            ContentUnavailableView {
                Label(t("No Recordings Yet", "Nenhuma gravação ainda"), systemImage: "waveform")
            } description: {
                Text(modelo.soComApp
                    ? t("Graved records on its own everything you say in any app that uses the microphone, until you pause or quit it. Make a call: the recording shows up here when it ends.",
                        "O Graved grava sozinho tudo o que você falar em qualquer app que use o microfone, até você pausar ou sair. Faça uma ligação: a gravação aparece aqui quando terminar.")
                    : t("Graved records on its own every conversation near the Mac, with or without an app in use, until you pause or quit it. Say something: the recording shows up here when it ends.",
                        "O Graved grava sozinho toda conversa perto do Mac, com ou sem app em uso, até você pausar ou sair. Fale algo: a gravação aparece aqui quando terminar."))
            } actions: {
                Toggle(t("Open at Login", "Abrir ao ligar o Mac"), isOn: Binding(get: { modelo.abreAoLigar }, set: { _ in modelo.alternarAbrirAoLigar() }))
            }
        }
    }

    @ViewBuilder private var pastaVazia: some View {
        if case let .pasta(id) = modelo.lugar {
            let n = modelo.dentro(de: id).count // nas subpastas: nela não há nenhuma
            let recebe = modelo.todasAsPastas.contains { $0.id == id && $0.minimo != nil }
            ContentUnavailableView(n == 0 ? t("Empty Folder", "Pasta vazia") : t("Nothing Directly in This Folder", "Nada solto nesta pasta"), systemImage: "folder", description: Text(
                n == 1 ? t("There is 1 recording in the subfolders.", "Há 1 gravação nas subpastas.")
                    : n > 1 ? t("There are \(n) recordings in the subfolders.", "Há \(n) gravações nas subpastas.")
                    : recebe ? t("The next recordings of this length show up here.", "As próximas gravações desse tamanho aparecem aqui.")
                    : t("In All, drag recordings onto this folder’s name or use the Move to button.", "Em Todas, arraste gravações até o nome desta pasta ou use o botão Mover para.")))
        } else {
            ContentUnavailableView(t("All Filed Away", "Tudo guardado"), systemImage: "checkmark.circle", description: Text(
                t("Every recording is already in a folder.", "Todas as gravações já estão em pastas.")))
        }
    }

    @ViewBuilder private var aviso: some View {
        if let feito = modelo.feito {
            HStack(spacing: 12) {
                Text(feito.texto).lineLimit(1).truncationMode(.middle)
                if feito.desfazer != nil {
                    Button(t("Undo", "Desfazer")) { modelo.desfazer() }.buttonStyle(.link)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: .capsule)
            .overlay(Capsule().strokeBorder(.separator))
            .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
            .padding([.horizontal, .bottom], 12)
        }
    }
}

/// Uma gravação na lista. O ícone vira botão de tocar quando o ponteiro passa.
private struct Linha: View {
    let gravacao: Gravacao
    let tocando: Bool
    /// Onde está guardada, quando a lista mistura várias pastas.
    let pasta: String?
    let alternar: () -> Void
    @State private var emCima = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .trailing) {
                ForEach(Textos.horasMaisLargas, id: \.self) { Text($0).hidden() } // guardam o lugar: os ícones ficam em coluna
                Text(Textos.hora(gravacao.inicio))
            }
            .monospacedDigit()
            .foregroundStyle(.secondary)
            Button(action: alternar) {
                ZStack {
                    IconeDoApp(pacote: gravacao.pacote)
                        .opacity(emCima || tocando ? 0 : 1)
                    if emCima || tocando {
                        Image(systemName: tocando ? "pause.fill" : "play.fill")
                            .font(.system(size: 14))
                    }
                }
                .frame(width: 24, height: 24)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tocando ? t("Pause", "Pausar") : t("Play", "Ouvir"))
            Text(gravacao.titulo)
                .lineLimit(1)
                .layoutPriority(1)
            Spacer(minLength: 12)
            if let pasta {
                Label(Pasta.caminho(pasta), systemImage: "folder")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Text(Textos.duracao(gravacao.duracao))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
        .onHover { emCima = $0 }
        .accessibilityElement(children: .combine)
    }
}

/// Ícone do app que usava o microfone, ou um microfone quando não era nenhum.
struct IconeDoApp: View {
    let pacote: String?
    @MainActor private static var prontos: [String: NSImage] = [:]

    var body: some View {
        if let imagem = Self.imagem(pacote) {
            Image(nsImage: imagem).resizable().interpolation(.high)
        } else {
            Image(systemName: "waveform").font(.system(size: 14)).foregroundStyle(.secondary)
        }
    }

    @MainActor private static func imagem(_ pacote: String?) -> NSImage? {
        guard let pacote else { return nil }
        if let pronta = prontos[pacote] { return pronta }
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: pacote) else { return nil }
        let imagem = NSWorkspace.shared.icon(forFile: app.path)
        prontos[pacote] = imagem
        return imagem
    }
}

/// Uma linha que diz o que o app está fazendo agora, com a única ação que cabe no momento.
struct FaixaDeEstado: View {
    let modelo: Modelo

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: modelo.fase.icone)
                .foregroundStyle(.secondary) // só pinta o que não tem cor própria (pausado)
                .frame(width: 24, alignment: .leading)
                .accessibilityHidden(true) // o texto ao lado já diz
            VStack(alignment: .leading, spacing: 2) {
                Text(titulo).fontWeight(.semibold)
                detalhe
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            Spacer(minLength: 12)
            acao
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
    }

    private var titulo: String {
        switch modelo.fase {
        case let .gravando(app, _, _): t("Recording", "Gravando") + (app.map { " " + $0 } ?? "")
        case .ouvindo: t("Listening", "Ouvindo")
        case .esperandoApp: t("Waiting for an App", "Esperando um app")
        case .pausado: t("Paused", "Pausado")
        case .pedindoPermissao: t("Microphone Access Needed", "Falta permitir o microfone")
        case .semPermissao: t("No Microphone Access", "Sem acesso ao microfone")
        case .semMicrofone: t("No Microphone Available", "Nenhum microfone disponível")
        case .semDisco: t("Can’t Save to the Disk", "Não dá para gravar no disco")
        }
    }

    @ViewBuilder private var detalhe: some View {
        switch modelo.fase {
        case let .gravando(_, _, desde): Text(desde, style: .timer)
        case _ where modelo.salvando > 0: Text(t("Saving the last recording…", "Salvando a última gravação…"))
        case .ouvindo: Text(t("Records voices and apps using the mic", "Grava vozes e apps que usam o microfone"))
        case .esperandoApp: Text(t("Records when an app uses the microphone", "Grava quando um app usa o microfone"))
        case .pausado: Text(t("Nothing is being recorded", "Nada está sendo gravado"))
        case .pedindoPermissao: Text(t("Click Allow in the macOS prompt", "Clique em Permitir no aviso do macOS"))
        case .semPermissao: Text(t("Allow Graved to get started", "Permita o Graved para começar"))
        case .semMicrofone: Text(t("Starts again when there is one", "Volta sozinho quando houver um"))
        case .semDisco: Text(t("Free up space. It starts again by itself", "Libere espaço. Volta sozinho em seguida"))
        }
    }

    @ViewBuilder private var acao: some View {
        switch modelo.fase {
        case .pausado: Button(t("Resume Recording", "Retomar gravação")) { modelo.alternarPausa() }.buttonStyle(.borderedProminent)
        case .semPermissao: Button(t("Open Settings", "Abrir Ajustes")) { modelo.abrirAjustesDoMicrofone() }.buttonStyle(.borderedProminent)
        case .pedindoPermissao, .semMicrofone, .semDisco: EmptyView()
        case .gravando, .ouvindo, .esperandoApp: Button(t("Pause Recording", "Pausar gravação")) { modelo.alternarPausa() }
        }
    }
}
