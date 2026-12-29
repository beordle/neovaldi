import Foundation
import Testing
@testable import SwiftUI
@MainActor struct ZDebug {
    @Test func show() {
        for screen in [Screen { Text("[go](app://x)") }, Screen { Text("[a](x:1) [b](x:2)").accessibilityIdentifier("links") }, Screen { Text(verbatim: "Ab").font(.system(size: 10).smallCaps()) },
          Screen { (Text(verbatim: "abcdef") + Text(verbatim: "ghijkl").bold()).font(.system(size: 10)).lineLimit(1).truncationMode(.head).frame(width: 30) },
          Screen { (Text(verbatim: "abcdef") + Text(verbatim: "ghijkl").bold()).font(.system(size: 10)).lineLimit(1).truncationMode(.middle).frame(width: 30) },
          Screen { (Text(verbatim: "abcdef") + Text(verbatim: "ghijkl").bold()).font(.system(size: 10)).lineLimit(1).truncationMode(.tail).frame(width: 30) }] {
            print("ZZ", RebuildTests.describe(screen.backend.root!).joined(separator: "\nZZ "))
        }
    }
}
