import Foundation
import SwiftUI

/// A page that is written once, in what Apple documents and nothing else, and drawn twice: by Apple's SwiftUI in a simulator, and by
/// this one. `apple_reference/shoot.sh` makes the pictures and the places of the first, `tools/compare_specimens.mjs` compares the second.
public struct Specimen: Identifiable {
    public let id: String
    /// How long until all has come to rest.
    let settling: Double
    let page: @MainActor () -> AnyView
    init<Page: View>(_ id: String, settling: Double = 0.6, @ViewBuilder _ page: @escaping @MainActor () -> Page) { (self.id, self.settling, self.page) = (id, settling, { AnyView(page()) }) }
}

extension Specimen {
    @MainActor public static var all: [Specimen] {
        var all: [Specimen] = []
        // shoot.sh leaves a file out that does not compile, and says so, rather than show nothing.
        #if !WITHOUT_LISTS
        all += lists
        #endif
        #if !WITHOUT_NAVIGATION
        all += navigation
        #endif
        #if !WITHOUT_LAYOUTS
        all += layouts
        #endif
        #if !WITHOUT_ELEMENTS
        all += elements
        #endif
        #if !WITHOUT_CHARTS
        all += charts
        #endif
        return all
    }

    /// `--specimen <id>` shows one of them, `--specimen list` tells which there are.
    @MainActor public static let asked: Specimen? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let at = arguments.firstIndex(of: "--specimen"), at + 1 < arguments.count else { return nil }
        return all.first { $0.id == arguments[at + 1] }
    }()
}

/// Shows a specimen, and once it rests says where everything lies that has a mark.
public struct SpecimenView: View {
    let specimen: Specimen
    let tell: @MainActor (String) -> Void
    public init(_ specimen: Specimen, tell: @escaping @MainActor (String) -> Void) { (self.specimen, self.tell) = (specimen, tell) }
    public var body: some View {
        specimen.page()
            .environment(\.locale, Locale(identifier: "zh_CN"))
            .task {
                try? await Task.sleep(nanoseconds: UInt64(specimen.settling * 1_000_000_000))
                tell(Marks.shared.json)
            }
    }
}

@MainActor private final class Marks {
    static let shared = Marks()
    var places: [String: CGRect] = [:]
    var json: String {
        func number(_ value: CGFloat) -> String { String(format: "%.2f", Double(value)) }
        let lines = places.sorted { $0.key < $1.key }.map { "\"\($0.key)\":[\(number($0.value.minX)),\(number($0.value.minY)),\(number($0.value.width)),\(number($0.value.height))]" }
        return "{" + lines.joined(separator: ",") + "}"
    }
}
extension View {
    /// Has the place of this view in the window compared. A name is used once on a page.
    func mark(_ name: String) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { Marks.shared.places[name] = $0 }
    }
}
