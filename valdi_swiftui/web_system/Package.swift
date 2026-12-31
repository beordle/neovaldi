// swift-tools-version: 6.0
import PackageDescription

// What Swift has on other systems and not in a Wasm module on a page. A package of its own, only for apps that are
// built for the web: anywhere else these names are the system's. `../tools/check_web_system.sh` checks it.
let package = Package(
    name: "web_system",
    products: [.library(name: "Dispatch", targets: ["Dispatch"]), .library(name: "LanguageData", targets: ["LanguageData"]), .library(name: "RunLoops", targets: ["RunLoops"]),
               .library(name: "WebTasks", targets: ["WebTasks"]),
               .library(name: "FoundationNetworking", targets: ["FoundationNetworking"])],
    targets: [
        .target(name: "CWebSystem"),
        // Has Foundation's data on languages left out of the module, and takes it from the page in packs.
        .target(name: "LanguageData"),
        // Runs Swift's tasks on the page's event loop.
        .target(name: "WebTasks", dependencies: ["CWebSystem"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .target(name: "Dispatch", dependencies: ["CWebSystem"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // What Foundation's timers stand on, queues of operations, and notifications by a name.
        .target(name: "RunLoops", dependencies: ["CWebSystem", "Dispatch"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // Swift's own, whose transfers the page does: `PageTransport.swift`. Its README has what differs.
        .target(name: "FoundationNetworking", dependencies: ["CWebSystem", "Dispatch", "RunLoops"], exclude: ["LICENSE.txt", "README.md"],
                swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "WebSystemCheck", dependencies: ["Dispatch", "FoundationNetworking", "LanguageData", "RunLoops", "WebTasks"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
