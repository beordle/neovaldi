// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "valdi_swiftui",
    products: [
        .library(name: "SwiftUI", targets: ["SwiftUI"]),
        .library(name: "NeoValdiHost", targets: ["NeoValdiHost"]),
    ],
    targets: [
        // SwiftUI's declarations with a runtime behind them. Knows of the engine only as an `ElementBackend`.
        .target(name: "SwiftUI", swiftSettings: [.swiftLanguageMode(.v5)]),
        // The engine's side as C functions: imports of the page on the web, symbols of the engine elsewhere.
        .target(name: "CNeoValdi"),
        .target(name: "NeoValdiHost", dependencies: ["SwiftUI", "CNeoValdi"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "Demo", dependencies: ["NeoValdiHost"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "SwiftUITests", dependencies: ["SwiftUI"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
