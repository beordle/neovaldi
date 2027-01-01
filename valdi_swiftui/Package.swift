// swift-tools-version: 6.0
import CompilerPluginSupport
import PackageDescription

let package = Package(
    name: "valdi_swiftui",
    products: [
        .library(name: "SwiftUI", targets: ["SwiftUI"]),
        .library(name: "FoundationAdditions", targets: ["FoundationAdditions"]),
        .library(name: "UniformTypeIdentifiers", targets: ["UniformTypeIdentifiers"]),
        .library(name: "CoreTransferable", targets: ["CoreTransferable"]),
        .library(name: "Accessibility", targets: ["Accessibility"]),
        .library(name: "Symbols", targets: ["Symbols"]),
        .library(name: "Combine", targets: ["Combine"]),
        .library(name: "CoreGraphics", targets: ["CoreGraphics"]),
        .library(name: "Spatial", targets: ["Spatial"]),
        .library(name: "UIKit", targets: ["UIKit"]),
        .library(name: "CoreText", targets: ["CoreText"]),
        .library(name: "CoreImage", targets: ["CoreImage"]),
        .library(name: "SceneKit", targets: ["SceneKit"]),
        .library(name: "Charts", targets: ["Charts"]),
        .library(name: "HostServices", targets: ["HostServices"]),
        .library(name: "Photos", targets: ["Photos"]),
        .library(name: "PhotosUI", targets: ["PhotosUI"]),
        .library(name: "CoreMedia", targets: ["CoreMedia"]),
        .library(name: "CoreAudioTypes", targets: ["CoreAudioTypes"]),
        .library(name: "AVFAudio", targets: ["AVFAudio"]),
        .library(name: "AVFoundation", targets: ["AVFoundation"]),
        .library(name: "AVKit", targets: ["AVKit"]),
        .library(name: "QuickLook", targets: ["QuickLook"]),
        .library(name: "CoreLocation", targets: ["CoreLocation"]),
        .library(name: "MapKit", targets: ["MapKit"]),
        .library(name: "CoreMotion", targets: ["CoreMotion"]),
        .library(name: "Network", targets: ["Network"]),
        .library(name: "UserNotifications", targets: ["UserNotifications"]),
        .library(name: "StoreKit", targets: ["StoreKit"]),
        .library(name: "SafariServices", targets: ["SafariServices"]),
        .library(name: "SwiftData", targets: ["SwiftData"]),
        .library(name: "LocalAuthentication", targets: ["LocalAuthentication"]),
        .library(name: "NeoValdiHost", targets: ["NeoValdiHost"]),
        .library(name: "XCUITest", targets: ["XCUITest"]),
    ],
    dependencies: [.package(url: "https://github.com/OpenCombine/OpenCombine", from: "0.14.0"), .package(path: "web_system")],
    targets: [
        // Apple's Combine by its name, for systems that have none. What OpenCombine adds to Foundation needs
        // more of it than a web page has; what can be there is in `RunLoop+Scheduler.swift`.
        .target(name: "Combine", dependencies: ["OpenCombine", .product(name: "OpenCombineFoundation", package: "OpenCombine",
                                                                             condition: .when(platforms: [.linux, .android, .windows, .macOS, .iOS])),
                                                 .product(name: "Dispatch", package: "web_system", condition: .when(platforms: [.wasi])),
                                                 .product(name: "RunLoops", package: "web_system", condition: .when(platforms: [.wasi]))],
                swiftSettings: [.swiftLanguageMode(.v5)]),
        // What Apple's Foundation has and the open one has not: texts looked up in the app's languages, Markdown, and objects that can be observed.
        .target(name: "FoundationAdditions", dependencies: ["Combine", "FoundationMacros", .product(name: "Dispatch", package: "web_system", condition: .when(platforms: [.wasi])), .product(name: "RunLoops", package: "web_system", condition: .when(platforms: [.wasi]))], swiftSettings: [.swiftLanguageMode(.v5)], linkerSettings: [.linkedLibrary("_FoundationICU", .when(platforms: [.linux, .wasi, .android]))]),
        // Kinds of files by their identifiers, for systems that have no such module.
        .target(name: "UniformTypeIdentifiers"),
        // What is told of a chart to those who do not see it.
        .target(name: "Accessibility", swiftSettings: [.swiftLanguageMode(.v5)]),
        // What moves the symbols of the system, and how.
        .target(name: "Symbols", swiftSettings: [.swiftLanguageMode(.v5)]),
        // What can be given from one place to another, and in which forms.
        .target(name: "CoreTransferable", dependencies: ["Combine", "FoundationAdditions", "UniformTypeIdentifiers"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // Colors, and pictures: as lists of drawing steps, as files, or as what the host holds.
        .target(name: "CoreGraphics", swiftSettings: [.swiftLanguageMode(.v5)]),
        // Angles, turns, points and sizes in space.
        .target(name: "Spatial", swiftSettings: [.swiftLanguageMode(.v5)]),
        // The way from the modules of the system to what the page can do: camera, photos, files, decoders. The modules above it have Apple's API.
        .target(name: "HostServices", dependencies: ["CoreGraphics"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // Pictures out of their files while an app waits.
        .target(name: "CPictures", exclude: ["LICENSE.txt"]),
        // Views with recognizers, for what an app shows by `UIViewRepresentable`; and what the host draws meshes with.
        .target(name: "UIKit", dependencies: ["CoreGraphics", "CSubmodules", "CoreTransferable", "CPictures", "HostServices",
                                              .product(name: "RunLoops", package: "web_system", condition: .when(platforms: [.wasi]))], swiftSettings: [.swiftLanguageMode(.v5)]),
        // The names of parts of modules, which only modules of C can have.
        .target(name: "CSubmodules"),
        // Pictures made of others, and codes that cameras read.
        .target(name: "CoreImage", dependencies: ["CoreGraphics", "CSubmodules", "HostServices", "UIKit"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // Lines, glyphs and their outlines, out of the files of the page's own fonts.
        .target(name: "CoreText", dependencies: ["CoreGraphics", "HostServices", "UIKit"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // Scenes of nodes in three dimensions.
        .target(name: "SceneKit", dependencies: ["UIKit"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // Run in the compiler: `@Entry`, `#Preview`, `@Model`. Foundation's `#Predicate` and `#Expression` take the place of those of the open Foundation, which
        // refuse what Apple's can do with texts.
        .target(name: "MacroSupport", swiftSettings: [.swiftLanguageMode(.v5)]),
        .macro(name: "FoundationMacros", dependencies: ["MacroSupport"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .macro(name: "SwiftUIMacros", dependencies: ["MacroSupport"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // SwiftUI's declarations with a runtime behind them. Knows of the engine only as an `ElementBackend`.
        .target(name: "SwiftUI", dependencies: ["Accessibility", "FoundationAdditions", "Combine", "HostServices", "Spatial", "Symbols", "UIKit", "UniformTypeIdentifiers", "CoreTransferable", "SwiftUIMacros",
                                                .product(name: "FoundationNetworking", package: "web_system", condition: .when(platforms: [.wasi]))],
                swiftSettings: [.swiftLanguageMode(.v5)]),
        // Charts of marks with scales, axes and a legend, made of SwiftUI's shapes, texts and layouts.
        .target(name: "Charts", dependencies: ["SceneKit", "Spatial", "SwiftUI"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // Models that are kept, and the queries of views for them.
        .target(name: "SwiftData", dependencies: ["SwiftUI", "SwiftUIMacros", .product(name: "Dispatch", package: "web_system", condition: .when(platforms: [.wasi]))], swiftSettings: [.swiftLanguageMode(.v5)]),
        // The user's photos, which they give to an app one by one.
        .target(name: "Photos", dependencies: ["HostServices"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .target(name: "PhotosUI", dependencies: ["HostServices", "Photos", "SwiftUI"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .target(name: "CoreMedia"),
        // Sounds, recordings, and texts read aloud.
        .target(name: "CoreAudioTypes"),
        .target(name: "AVFAudio", dependencies: ["CoreAudioTypes", "HostServices", .product(name: "RunLoops", package: "web_system", condition: .when(platforms: [.wasi]))], swiftSettings: [.swiftLanguageMode(.v5)]),
        // Cameras, and players of videos.
        .target(name: "AVFoundation", dependencies: ["AVFAudio", "CoreMedia", "FoundationAdditions", "HostServices", "UIKit", .product(name: "RunLoops", package: "web_system", condition: .when(platforms: [.wasi])),
                                                      .product(name: "Dispatch", package: "web_system", condition: .when(platforms: [.wasi]))], swiftSettings: [.swiftLanguageMode(.v5)]),
        // Players with the system's controls, and files to look at.
        .target(name: "AVKit", dependencies: ["AVFoundation", "HostServices", "SwiftUI"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .target(name: "QuickLook", dependencies: ["AVKit", "HostServices", "SwiftUI"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // Where the device is, how it is held, and what is around it.
        .target(name: "CoreLocation", dependencies: ["HostServices"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // Maps of the world, on which an app puts what it has. The page draws the ground.
        .target(name: "MapKit", dependencies: ["CoreLocation", "HostServices", "SwiftUI"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .target(name: "CoreMotion", dependencies: ["HostServices", .product(name: "RunLoops", package: "web_system", condition: .when(platforms: [.wasi]))], swiftSettings: [.swiftLanguageMode(.v5)]),
        .target(name: "Network", dependencies: ["HostServices", .product(name: "Dispatch", package: "web_system", condition: .when(platforms: [.wasi]))], swiftSettings: [.swiftLanguageMode(.v5)]),
        // What an app says while the user looks elsewhere, and other places that it sends them to.
        .target(name: "UserNotifications", dependencies: ["HostServices", "UIKit", "UniformTypeIdentifiers"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .target(name: "StoreKit", dependencies: ["SwiftUI"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .target(name: "SafariServices", dependencies: ["HostServices", "SwiftUI"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // Whether the owner of the device is there.
        .target(name: "LocalAuthentication", dependencies: ["FoundationAdditions", "HostServices"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // What the system shows for a module that cannot itself, such as UIKit's image picker.
        .target(name: "SystemScreens", dependencies: ["AVFoundation", "PhotosUI", "SwiftUI"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // The engine's side as C functions: imports of the page on the web, symbols of the engine elsewhere.
        .target(name: "CNeoValdi"),
        .target(name: "NeoValdiHost", dependencies: ["SwiftUI", "CNeoValdi", "HostServices", "SystemScreens", .product(name: "WebTasks", package: "web_system", condition: .when(platforms: [.wasi])),
                                                     .product(name: "LanguageData", package: "web_system", condition: .when(platforms: [.wasi]))],
                swiftSettings: [.swiftLanguageMode(.v5)]),
        // Common layouts, drawn by Apple's SwiftUI as well to compare the two (apple_reference/).
        .target(name: "Specimens", dependencies: ["SwiftUI", "Charts"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "Demo", dependencies: ["NeoValdiHost", "SceneKit", "Charts", "CoreText", "Specimens", "PhotosUI", "AVFoundation", "AVKit", "QuickLook", "CoreLocation", "MapKit", "CoreMotion", "Network", "SafariServices", "StoreKit", "UserNotifications"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // UI tests of an app on its web page, where Apple's XCUITest does not exist. Runs beside the browser, not in it.
        .target(name: "XCUITest", swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "XCUITestTests", dependencies: ["XCUITest"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "UIKitTests", dependencies: ["Combine", "UIKit"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "SwiftUITests", dependencies: ["SwiftUI", "PhotosUI", "AVKit", "QuickLook", "MapKit", "Specimens"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "ChartsTests", dependencies: ["Charts", "SceneKit", "SwiftUI", "Specimens"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "SystemModuleTests", dependencies: ["AVFoundation", "LocalAuthentication", "AVKit", "CoreLocation", "MapKit", "CoreMotion", "HostServices", "Network", "SafariServices", "Spatial", "StoreKit", "UserNotifications", "PhotosUI", "QuickLook", "SwiftUI", "SystemScreens"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "SwiftDataTests", dependencies: ["SwiftData", "SwiftUI"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "CoreImageTests", dependencies: ["CoreImage", "HostServices", "UIKit"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "CoreTextTests", dependencies: ["CoreGraphics", "CoreText", "HostServices", "UIKit"], exclude: ["reference.json"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "SceneKitTests", dependencies: ["SceneKit"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
