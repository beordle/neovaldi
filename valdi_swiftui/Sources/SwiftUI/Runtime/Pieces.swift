import Foundation

/// What a place puts into a container that goes by sections, or that makes only what is in sight.
@MainActor indirect enum Piece {
    /// One item, and the place that it comes from.
    case item(LayoutItem, _ViewNode)
    case unmade(Unmade)
    case section(SectionPiece)

    /// The view for one element, which is made when it is asked for.
    struct Unmade {
        let id: AnyHashable
        /// Whose element it is: those of one place are about as long as each other.
        let family: ObjectIdentifier
        let isMade: Bool
        let make: () -> [Piece]
    }

    /// With `now` done to each item that there is, and `later` to those that are made later.
    func map(_ now: (LayoutItem) -> LayoutItem, later: @escaping (LayoutItem) -> LayoutItem) -> Piece {
        switch self {
        case .item(let item, let node): return .item(now(item), node)
        case .unmade(let unmade):
            guard unmade.isMade else { return .unmade(Unmade(id: unmade.id, family: unmade.family, isMade: false) { unmade.make().map { $0.map(later, later: later) } }) }
            let made = unmade.make().map { $0.map(now, later: later) }
            return .unmade(Unmade(id: unmade.id, family: unmade.family, isMade: true) { made })
        case .section(var section):
            section.header = section.header.map { $0.map(now, later: later) }
            section.content = section.content.map { $0.map(now, later: later) }
            section.footer = section.footer.map { $0.map(now, later: later) }
            return .section(section)
        }
    }
}
extension [Piece] {
    /// All items with the places they come from, those of sections one after the other.
    @MainActor var flat: [(item: LayoutItem, node: _ViewNode)] {
        flatMap { piece -> [(item: LayoutItem, node: _ViewNode)] in
            switch piece {
            case .item(let item, let node): [(item, node)]
            case .unmade(let unmade): unmade.make().flat
            case .section(let section): (section.header + section.content + section.footer).flat
            }
        }
    }
}
struct SectionPiece {
    let node: _ViewNode
    var header, content, footer: [Piece]
    var values = ContainerValues()
}

/// What stands around the items of a place: the same for as long as what is in it is there.
@MainActor final class Shells<Shell: LayoutItem> {
    private(set) var all: [ObjectIdentifier: Shell] = [:]
    private let make: (LayoutItem) -> Shell
    init(_ make: @escaping (LayoutItem) -> Shell) { self.make = make }

    private func shell(_ item: LayoutItem, _ update: (Shell) -> Void) -> Shell {
        let shell = all[ObjectIdentifier(item)] ?? make(item)
        all[ObjectIdentifier(item)] = shell
        update(shell)
        return shell
    }
    func around(_ items: [LayoutItem], _ update: (Shell) -> Void = { _ in }) -> [LayoutItem] {
        let shells = items.map { shell($0, update) }
        if all.count > shells.count { keep(items.map { ObjectIdentifier($0) }) }
        return shells
    }
    func around(_ pieces: [Piece], _ update: @escaping (Shell) -> Void = { _ in }) -> [Piece] {
        var used: [ObjectIdentifier] = []
        let shells = pieces.map { piece in
            piece.map { item in
                used.append(ObjectIdentifier(item))
                return shell(item, update)
            } later: { [unowned self] in shell($0, update) }
        }
        if all.count > used.count { keep(used) }
        return shells
    }
    private func keep(_ used: [ObjectIdentifier]) {
        let used = Set(used)
        all = all.filter { used.contains($0.key) }
    }
}

/// What is sized by the thing around it that shows it: a scroll view, a page, the window.
@MainActor final class LayoutContainer {
    private unowned let graph: ViewGraph
    private var isAsked = false
    init(_ graph: ViewGraph) { self.graph = graph }
    /// Told in the middle of a layout: what went by another size is laid out again.
    var size = CGSize.zero { didSet { if size != oldValue, isAsked { graph.layOutAgain() } } }
    func read() -> CGSize {
        isAsked = true
        return size
    }
}
