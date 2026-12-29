import SwiftUI
import UIKit

/// Shows one specimen as Apple's SwiftUI draws it, and writes the places of its marks where shoot.sh finds them.
@main struct ReferenceApp: App {
    init() {
        let documents = URL.documentsDirectory
        if ProcessInfo.processInfo.arguments.contains("list") {
            try? Specimen.all.map(\.id).joined(separator: "\n").appending("\n").write(to: documents.appending(path: "list.txt"), atomically: true, encoding: .utf8)
            try? Metrics.json.write(to: documents.appending(path: "fonts.json"), atomically: true, encoding: .utf8)
        }
    }
    var body: some Scene {
        WindowGroup {
            if let specimen = Specimen.asked {
                SpecimenView(specimen) { places in
                    try? places.write(to: URL.documentsDirectory.appending(path: "places.json"), atomically: true, encoding: .utf8)
                }
            }
        }
    }
}

/// What the system font measures, to tell a difference of the fonts from one of the layout.
@MainActor private enum Metrics {
    static let styles: [(String, UIFont.TextStyle)] = [
        ("largeTitle", .largeTitle), ("title", .title1), ("title2", .title2), ("title3", .title3), ("headline", .headline), ("body", .body),
        ("callout", .callout), ("subheadline", .subheadline), ("footnote", .footnote), ("caption", .caption1), ("caption2", .caption2),
    ]
    static let texts = ["打印队列", "Settings", "0123456789", "The quick brown fox", "，。：（）", "·•…"]
    static var json: String {
        var fonts: [String: [String: Any]] = [:]
        for (name, style) in styles {
            let font = UIFont.preferredFont(forTextStyle: style)
            var widths: [String: Double] = [:]
            for text in texts { widths[text] = Double((text as NSString).size(withAttributes: [.font: font]).width) }
            fonts[name] = ["size": Double(font.pointSize), "line": Double(font.lineHeight), "ascender": Double(font.ascender), "descender": Double(font.descender),
                           "leading": Double(font.leading), "capHeight": Double(font.capHeight), "xHeight": Double(font.xHeight), "widths": widths]
        }
        let data = try? JSONSerialization.data(withJSONObject: fonts, options: [.prettyPrinted, .sortedKeys])
        return data.map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }
}
