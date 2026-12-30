import Nucleo
import SwiftUI

/// Tocador fixo no pé da janela.
struct PainelDeOuvir: View {
    @Bindable var tocador: Tocador
    private static let alturaDosBotoes = 40.0

    var body: some View {
        VStack(spacing: 8) {
            Text(titulo)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            // Os botões ficam por cima, fora do que se redesenha: assim o menu da velocidade abre em paz com o som tocando.
            andamento.overlay(alignment: .bottom) { botoes }
        }
        .disabled(tocador.gravacao == nil || tocador.falhou)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    /// O que anda junto com o som, 30 vezes por segundo.
    private var andamento: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !tocador.tocando)) { _ in
            let _ = tocador.saltos
            let total = tocador.gravacao?.duracao ?? 0
            let posicao = min(tocador.posicao, total)
            VStack(spacing: 8) {
                Onda(alturas: tocador.gravacao?.onda ?? [], feito: total > 0 ? posicao / total : 0) { tocador.irPara($0 * total) }
                    .frame(height: 48)
                    .accessibilityElement()
                    .accessibilityLabel(t("Position", "Posição"))
                    .accessibilityValue(t("\(Textos.relogio(posicao)) of \(Textos.relogio(total))", "\(Textos.relogio(posicao)) de \(Textos.relogio(total))"))
                    .accessibilityAdjustableAction { tocador.pular($0 == .increment ? 15 : -15) }
                HStack {
                    Text(Textos.relogio(posicao))
                    Spacer()
                    Text(Textos.relogio(total))
                }
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(height: Self.alturaDosBotoes)
            }
        }
    }

    private var botoes: some View {
        HStack(spacing: 16) {
            botao("gobackward.15", t("Back 15 Seconds", "Voltar 15 segundos"), tamanho: 18) { tocador.pular(-15) }
            botao(tocador.tocando ? "pause.circle.fill" : "play.circle.fill", tocador.tocando ? t("Pause", "Pausar") : t("Play", "Ouvir"), tamanho: 36) { tocador.alternar() }
            botao("goforward.15", t("Forward 15 Seconds", "Avançar 15 segundos"), tamanho: 18) { tocador.pular(15) }
        }
        .overlay(alignment: .trailing) { // ao lado, sem tirar o de ouvir do meio
            Picker(t("Speed", "Velocidade"), selection: $tocador.velocidade) {
                ForEach(Tocador.velocidades, id: \.self) { Text(Textos.velocidade($0)) }
            }
            .labelsHidden()
            .fixedSize()
            .help(t("Playback speed", "Velocidade"))
            .alignmentGuide(.trailing) { $0[.leading] - 16 }
        }
        .frame(height: Self.alturaDosBotoes)
    }

    private var titulo: String {
        guard let g = tocador.gravacao else { return t("Choose a recording to play", "Escolha uma gravação para ouvir") }
        if tocador.falhou { return t("This file didn’t open. It may have been moved or damaged.", "Este arquivo não abriu. Ele pode ter saído da pasta ou estar com defeito.") }
        return "\(g.titulo) · \(Textos.dia(g.inicio)), \(Textos.hora(g.inicio))"
    }

    private func botao(_ simbolo: String, _ nome: String, tamanho: CGFloat, _ acao: @escaping () -> Void) -> some View {
        Button(action: acao) {
            Image(systemName: simbolo)
                .font(.system(size: tamanho))
                .frame(width: 40, height: Self.alturaDosBotoes)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(nome)
        .accessibilityLabel(nome)
    }
}

/// O desenho do som. Clicar ou arrastar vai direto para aquele ponto.
struct Onda: View {
    let alturas: [UInt8]
    let feito: Double
    let irPara: (Double) -> Void

    var body: some View {
        GeometryReader { area in
            Canvas { desenho, tamanho in
                let passo = 4.0, largura = 2.0
                let barras = max(1, Int(tamanho.width / passo))
                let agora = feito * tamanho.width
                for i in 0..<barras {
                    let x = Double(i) * passo
                    let altura = max(2, Double(maior(i, de: barras)) / 100 * tamanho.height)
                    let barra = CGRect(x: x, y: (tamanho.height - altura) / 2, width: largura, height: altura)
                    desenho.fill(Path(roundedRect: barra, cornerRadius: 1), with: .style(x < agora ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary)))
                }
                if feito > 0 {
                    desenho.fill(Path(CGRect(x: min(agora, tamanho.width - 1), y: 0, width: 1, height: tamanho.height)), with: .style(.primary))
                }
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { irPara(max(0, min(1, $0.location.x / area.size.width))) })
        }
    }

    private func maior(_ barra: Int, de barras: Int) -> UInt8 {
        guard !alturas.isEmpty else { return 0 }
        let de = barra * alturas.count / barras
        let ate = max(de + 1, (barra + 1) * alturas.count / barras)
        return alturas[de..<min(ate, alturas.count)].max() ?? 0
    }
}
