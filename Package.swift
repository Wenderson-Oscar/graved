// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Graved",
    platforms: [.macOS(.v15)],
    targets: [
        // O que grava: microfone, detecção de voz, arquivos.
        .target(name: "Nucleo"),
        // O que aparece: barra de menu, janela e tocador.
        .executableTarget(name: "Graved", dependencies: ["Nucleo"]),
        .testTarget(name: "NucleoTests", dependencies: ["Nucleo"]),
        .testTarget(name: "GravedTests", dependencies: ["Graved", "Nucleo"]),
    ],
    swiftLanguageModes: [.v5]
)
