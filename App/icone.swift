// Desenha o ícone do app. Uso: swift App/icone.swift  (gera App/Icone.icns)
import AppKit

let pasta = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
let conjunto = FileManager.default.temporaryDirectory.appendingPathComponent("Icone-\(UUID().uuidString).iconset")
try! FileManager.default.createDirectory(at: conjunto, withIntermediateDirectories: true)

func desenhar(_ lado: Int) -> Data {
    let imagem = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: lado, pixelsHigh: lado, bitsPerSample: 8, samplesPerPixel: 4,
                                  hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: imagem)
    let e = CGFloat(lado) / 1024
    let fundo = NSBezierPath(roundedRect: NSRect(x: 100 * e, y: 100 * e, width: 824 * e, height: 824 * e), xRadius: 186 * e, yRadius: 186 * e)
    NSGradient(starting: NSColor(white: 0.26, alpha: 1), ending: NSColor(white: 0.10, alpha: 1))!.draw(in: fundo, angle: -90)
    let alturas: [CGFloat] = [120, 260, 400, 520, 400, 260, 120]
    let largura: CGFloat = 52, passo: CGFloat = 92
    for (i, altura) in alturas.enumerated() {
        let x = 512 + (CGFloat(i) - 3) * passo - largura / 2
        (i == 3 ? NSColor(red: 1, green: 0.27, blue: 0.23, alpha: 1) : NSColor(white: 0.96, alpha: 1)).setFill()
        NSBezierPath(roundedRect: NSRect(x: x * e, y: (512 - altura / 2) * e, width: largura * e, height: altura * e), xRadius: largura / 2 * e, yRadius: largura / 2 * e).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return imagem.representation(using: .png, properties: [:])!
}

for (nome, lado) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256),
                     ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! desenhar(lado).write(to: conjunto.appendingPathComponent("icon_\(nome).png"))
}
let montar = Process()
montar.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
montar.arguments = ["-c", "icns", conjunto.path, "-o", pasta.appendingPathComponent("Icone.icns").path]
try! montar.run()
montar.waitUntilExit()
try? FileManager.default.removeItem(at: conjunto)
exit(montar.terminationStatus)
