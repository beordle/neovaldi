// swift-tools-version: 6.0
import PackageDescription

// What Swift has on other systems and not in a Wasm module on a page. A package of its own, only for apps that are
// built for the web: anywhere else these names are the system's. `../tools/check_web_system.sh` checks it.
let package = Package(
    name: "web_system",
    products: [.library(name: "Dispatch", targets: ["Dispatch"]), .library(name: "WebTasks", targets: ["WebTasks"])],
    targets: [
        .target(name: "CWebSystem"),
        // Runs Swift's tasks on the page's event loop.
        .target(name: "WebTasks", dependencies: ["CWebSystem"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .target(name: "Dispatch", dependencies: ["CWebSystem"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "WebSystemCheck", dependencies: ["Dispatch", "WebTasks"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
