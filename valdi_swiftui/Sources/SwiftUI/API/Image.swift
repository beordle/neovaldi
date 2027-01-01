import Foundation
import UIKit

/// A symbol as it is drawn: an icon of the engine, and what its name says around it.
struct SymbolDrawing: Hashable {
    enum Plate { case circle, square, rectangle }
    var icon: String
    var isFilled = false
    /// The shape around the icon: `.circle` of `plus.circle`.
    var plate: Plate?
    var isSlashed = false
}
extension SymbolDrawing {
    init?(systemName name: String) {
        var parts = name.split(separator: ".").map(String.init)
        var filled = false, slashed = false
        var plate: Plate?
        // The whole name first: `circle` belongs to the name of `record.circle`.
        var composed: ComposedSymbol? { ComposedSymbol(parts.joined(separator: ".")) }
        while Self.icons[parts.joined(separator: ".")] == nil, composed == nil {
            guard parts.count > 1, let last = parts.popLast() else { return nil }
            switch last {
            case "fill" where !filled: filled = true
            case "slash" where !slashed: slashed = true
            case "circle" where plate == nil: plate = .circle
            case "square" where plate == nil: plate = .square
            case "rectangle" where plate == nil: plate = .rectangle
            case _ where last.hasSuffix("badge"): break
            default:
                // A badge is too small to be drawn here: `folder.badge.gearshape` is a folder.
                guard let badge = parts.firstIndex(where: { $0.hasSuffix("badge") }) else { return nil }
                parts.removeSubrange(badge...)
            }
        }
        if let known = Self.icons[parts.joined(separator: ".")] {
            icon = known
            // Here it is part of the name, not a variant of it: what is filled of it is written down.
            if parts.contains("filled"), Self.filledIcons[icon] != nil || icon == "layersTwo" { filled = true }
        } else {
            guard let composed, plate != nil || !composed.needsPlate else { return nil }
            icon = parts.joined(separator: ".")
            if !composed.parts.filled.isEmpty { filled = true }
        }
        (isFilled, isSlashed, self.plate) = (filled || plate == nil && (Self.solid.contains(icon) || Self.figures.contains(icon)), slashed, plate)
    }

    /// What a filled symbol is made of: closed parts are filled, what lies inside of one is left out of it, and the rest are lines.
    /// `cut` is what is left out as a whole, `onTop` along its lines, whose width is that of the symbol's or `share` of it.
    /// `weight` is how much thicker than those of the symbol the `lines` are.
    struct Parts: Equatable { var filled = "", lines = "", onTop = "", cut = "", share: CGFloat = 1, weight: CGFloat = 1 }
    /// Those that there are only filled, under a name that does not say it.
    private static let solid: Set = ["sparkle", "airplane"]
    /// Those of people doing something: they are solid, a head and limbs that are thicker than a line.
    private static let figures = Set(icons.filter { $0.key.hasPrefix("figure") }.values)
    private static func figure(_ outline: String) -> Parts {
        let pieces = pieces(outline), heads = pieces.filter { $0.hasPrefix("O") && path($0, in: CGRect(x: 0, y: 0, width: 24, height: 24)).boundingRect.width < 5.4 }
        return Parts(filled: heads.joined(separator: " "), lines: pieces.filter { !heads.contains($0) }.joined(separator: " "), weight: 1.6)
    }
    /// Whether there is a filled one of an icon, which `symbolVariant(.fill)` has to know: a cross stays a cross.
    var hasFill: Bool {
        if let parts = Self.filledIcons[icon] { return !parts.filled.isEmpty }
        guard let outline = Self.outline(of: icon), !["search", "sliders", "scissors", "checklist", "wifi", "antenna", "swap", "orbit"].contains(icon) else { return false }
        return icon == "house" || outline.contains { "ORZ".contains($0) }
    }
    static func parts(of icon: String, _ outline: String) -> Parts { filledIcons[icon] ?? (figures.contains(icon) ? figure(outline) : ComposedSymbol(icon)?.parts ?? parts(outline)) }
    /// The lines of an icon, of the engine's or put together from its name.
    static func outline(of icon: String) -> String? { iconOutlines[icon] ?? ComposedSymbol(icon)?.outline }
    /// The parts of an outline that do not hang together.
    static func pieces(_ outline: String) -> [String] {
        var single: [String] = []
        for token in outline.split(separator: " ") {
            if "MOR".contains(token.first!) || single.isEmpty { single.append(String(token)) } else { single[single.count - 1] += " " + token }
        }
        return single
    }
    static func parts(_ outline: String) -> Parts {
        let single = pieces(outline)
        let grid = CGRect(x: 0, y: 0, width: 24, height: 24)
        var parts = Parts(), bodies: [CGRect] = []
        let closed = single.filter { !$0.hasPrefix("M") || $0.hasSuffix("Z") }
        // Lines alone, such as those of a house, stand for what is between them.
        guard !closed.isEmpty else { return Parts(filled: outline) }
        for piece in closed + single.filter({ !closed.contains($0) }) {
            let box = path(piece, in: grid).boundingRect
            if bodies.contains(where: { $0.insetBy(dx: -0.5, dy: -0.5).contains(box) }) { parts.onTop += piece + " " }
            else if closed.contains(piece) { parts.filled += piece + " "; bodies.append(box) }
            else { parts.lines += piece + " " }
        }
        return parts
    }

    /// How much of the grid is an em of the font a symbol stands in.
    static let em: CGFloat = 18.4
    /// The shape around the icon, and how much smaller the icon is inside of it.
    static func outline(of plate: Plate) -> String {
        switch plate {
        case .circle: "O 12 12 8.2"
        case .square: "R 4.1 4.1 15.8 15.8 3.8"
        case .rectangle: "R 1.6 5 20.8 14 3.4"
        }
    }
    static let shareOfPlate: CGFloat = 0.6
    /// What of the grid is drawn on, without the width of the lines.
    var box: CGRect {
        let grid = CGRect(x: 0, y: 0, width: 24, height: 24)
        if let plate { return Self.path(Self.outline(of: plate), in: grid).boundingRect }
        let outline = Self.outline(of: icon) ?? "", parts = isFilled ? Self.parts(of: icon, outline) : Parts(lines: outline)
        let box = [parts.filled, parts.lines].filter { !$0.isEmpty }.map { Self.path($0, in: grid).boundingRect }.reduce(CGRect.null) { $0.union($1) }
        return isSlashed ? box.union(CGRect(x: 4, y: 4, width: 16, height: 16)) : box
    }

    /// The path of an outline of the engine, whose grid is 24 by 24, in `rect`.
    static func path(_ outline: String, in rect: CGRect) -> Path {
        var path = Path()
        let scale = min(rect.width, rect.height) / 24
        let left = rect.midX - 12 * scale, top = rect.midY - 12 * scale
        var numbers: [CGFloat] = []
        var command: Character = " "
        func point(_ index: Int) -> CGPoint { CGPoint(x: left + numbers[index] * scale, y: top + numbers[index + 1] * scale) }
        func finish() {
            switch command {
            case "M": path.move(to: point(0))
            case "L": path.addLine(to: point(0))
            case "Q": path.addQuadCurve(to: point(2), control: point(0))
            case "C": path.addCurve(to: point(4), control1: point(0), control2: point(2))
            case "Z": path.closeSubpath()
            case "O":
                let center = point(0), radius = numbers[2] * scale
                path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            case "R":
                path.addRoundedRect(in: CGRect(origin: point(0), size: CGSize(width: numbers[2] * scale, height: numbers[3] * scale)),
                                    cornerSize: CGSize(width: numbers[4] * scale, height: numbers[4] * scale))
            default: break
            }
            numbers = []
        }
        for token in outline.split(separator: " ") {
            var token = token
            if let first = token.first, first.isLetter {
                finish()
                command = first
                token = token.dropFirst()
            }
            if let number = Double(token) { numbers.append(CGFloat(number)) }
        }
        finish()
        return path
    }
}

/// How large a symbol is.
extension SymbolDrawing {
    /// Signs, whose lines are as thick as those of the letters beside them. Those of a picture are finer.
    private static let signs: Set = ["plus", "minus", "close", "check", "search", "chevronDown", "chevronUp", "chevronLeft", "chevronRight", "chevronUpDown", "arrowDown", "arrowUp", "arrowLeft", "arrowRight", "swap",
                                    "arrowDownRight", "arrowUpRight", "arrowDownLeft", "arrowUpLeft", "filter", "menu", "equal", "divide", "percent", "number", "at", "bold", "italic", "underline", "strikethrough", "yen", "dollar", "euro", "parking",
                                    "arrowBranch", "arrowMerge", "arrowLeftRight", "arrowUpDown", "arrowsMove", "turnDownLeft", "turnDownRight", "turnUpLeft", "turnUpRight", "arrowUpToLine", "arrowRightToLine", "arrowLeftToLine", "chevronDownWide", "chevronUpWide", "code", "chevronsUp", "chevronsDown", "chevronsLeft", "chevronsRight", "braces", "function", "sum", "squareRoot", "plusSlashMinus", "plusMinus", "paragraph", "infinity", "bitcoin", "pound", "digits", "optionKey", "line", "kph", "sos"]
    /// The width of the lines, of an em.
    func line(_ weight: Font.Weight) -> CGFloat {
        let width: CGFloat = switch weight.rawValue {
        case ..<Font.Weight.regular.rawValue: 0.07
        case ..<Font.Weight.medium.rawValue: 0.095
        case ..<Font.Weight.semibold.rawValue: 0.112
        case ..<Font.Weight.bold.rawValue: 0.129
        case ..<Font.Weight.heavy.rawValue: 0.142
        default: 0.158
        }
        return plate == nil && Self.signs.contains(icon) ? width : width * 0.8
    }
    struct Metrics {
        var box: CGRect
        /// What is drawn on, in ems: a symbol is as high as its drawing.
        var ink: CGSize
        /// The room above and below it, in ems, which rows and tiles are the higher for.
        var room: (above: CGFloat, below: CGFloat)
        /// That at either side, as the letters of a font have it.
        static let bearing: CGFloat = 0.09
        func size(em: CGFloat) -> CGSize { CGSize(width: (ink.width + 2 * Self.bearing) * em, height: (ink.height + room.above + room.below) * em) }
    }
    func metrics(line: CGFloat) -> Metrics {
        // Every layout asks for it, and the same few symbols are all over an app.
        let box = Self.boxes.box(of: self)
        let room: (CGFloat, CGFloat) = switch icon {
        case _ where plate != nil: (0.09, 0.09)
        case "folder": (0.05, 0.05)
        case "download", "downloadStack", "share": (0.18, 0.055)
        default: (0.075, 0.075)
        }
        return Metrics(box: box, ink: CGSize(width: box.width / Self.em + line, height: box.height / Self.em + line), room: room)
    }
    private final class Boxes: @unchecked Sendable {
        private let lock = NSLock()
        private var known: [SymbolDrawing: CGRect] = [:]
        func box(of symbol: SymbolDrawing) -> CGRect {
            lock.withLock {
                if let box = known[symbol] { return box }
                let box = symbol.box
                known[symbol] = box
                return box
            }
        }
    }
    private static let boxes = Boxes()
}

public struct Image: View, Equatable {
    public enum Scale: Hashable, Sendable { case small, medium, large }
    public enum ResizingMode: Hashable, Sendable { case tile, stretch }
    /// Whether a picture is drawn in its own colors, or in the style of what is around it wherever it has any.
    public enum TemplateRenderingMode: Hashable, Sendable { case template, original }
    /// How the pixels of a picture that is not shown in its own size become others.
    public enum Interpolation: Hashable, Sendable { case none, low, medium, high }
    /// Where the top of the picture is, as a camera says it.
    @frozen public enum Orientation: UInt8, CaseIterable, Hashable, Sendable { case up, upMirrored, down, downMirrored, left, leftMirrored, right, rightMirrored }
    let content: Content
    var said = Said.nothing
    var resizing: Resizing?
    var symbolStyle = SymbolStyle()
    private var rendering: TemplateRenderingMode?
    private var smoothing: Interpolation?
    private(set) var isAntialiased = false
    enum Content: Equatable {
        case symbol(String)
        case picture(CGImage, scale: CGFloat, Orientation)
        /// One of a catalog, or a file of the bundle.
        case named(String, Bundle?)
        case image(UIImage)
        static func == (a: Content, b: Content) -> Bool {
            switch (a, b) {
            case let (.symbol(a), .symbol(b)): a == b
            case let (.picture(a, scaleOfA, wayOfA), .picture(b, scaleOfB, wayOfB)): a === b && scaleOfA == scaleOfB && wayOfA == wayOfB
            case let (.named(a, bundleOfA), .named(b, bundleOfB)): a == b && bundleOfA?.bundlePath == bundleOfB?.bundlePath
            case let (.image(a), .image(b)): a === b
            default: false
            }
        }
    }
    /// What a screen reader calls it.
    enum Said: Equatable { case nothing, name, text(Text) }
    struct Resizing: Equatable {
        /// What stays as large as it is at each edge.
        var caps = EdgeInsets()
        var mode = ResizingMode.stretch
    }
    nonisolated var isResizable: Bool { resizing != nil }
    nonisolated private init(_ content: Content, _ said: Said) { (self.content, self.said) = (content, said) }

    nonisolated public init(systemName: String) { self.init(.symbol(systemName), .name) }
    /// A picture of the app's catalogs, or a file of the bundle. A screen reader says its name, in the user's language where the app has it.
    nonisolated public init(_ name: String, bundle: Bundle? = nil) { self.init(.named(name, bundle), .name) }
    nonisolated public init(_ name: String, bundle: Bundle? = nil, label: Text) { self.init(.named(name, bundle), .text(label)) }
    /// A screen reader does not say it.
    nonisolated public init(decorative name: String, bundle: Bundle? = nil) { self.init(.named(name, bundle), .nothing) }
    nonisolated public init(_ resource: ImageResource) { self.init(.named(resource._name, resource._bundle), .name) }
    /// `scale` is the picture's pixels to a point.
    nonisolated public init(_ cgImage: CGImage, scale: CGFloat, orientation: Orientation = .up, label: Text) { self.init(.picture(cgImage, scale: scale, orientation), .text(label)) }
    nonisolated public init(decorative cgImage: CGImage, scale: CGFloat, orientation: Orientation = .up) { self.init(.picture(cgImage, scale: scale, orientation), .nothing) }
    nonisolated public init(uiImage: UIImage) { self.init(.image(uiImage), .name) }

    nonisolated func isSameSymbol(as other: Image) -> Bool {
        if case .symbol(let name) = content, case .symbol(let otherName) = other.content { name == otherName && isResizable == other.isResizable } else { false }
    }
    /// What a screen reader calls it where it stands in a text, or by itself.
    nonisolated func spokenName(in environment: EnvironmentValues) -> String? {
        switch said {
        case .nothing: return nil
        case .text(let text): return text.spoken(in: environment)
        case .name:
            switch content {
            case .symbol(let name): return SymbolDrawing(systemName: name) == nil ? nil : SymbolNames.name(of: name, in: environment.locale)
            case .named(let name, let bundle): return Text(LocalizedStringKey(name), bundle: bundle).spoken(in: environment)
            case .image(let image):
                guard case .symbol(let name, _, _) = image._content else { return nil }
                return SymbolNames.name(of: name, in: environment.locale)
            case .picture: return nil
            }
        }
    }
    /// Takes the room there is. What the caps take of each edge stays as it is, and what is between them is stretched or laid side by side.
    nonisolated public func resizable(capInsets: EdgeInsets = EdgeInsets(), resizingMode: ResizingMode = .stretch) -> Image {
        var copy = self
        copy.resizing = Resizing(caps: capInsets, mode: resizingMode)
        return copy
    }
    nonisolated public func renderingMode(_ renderingMode: TemplateRenderingMode?) -> Image { var copy = self; copy.rendering = renderingMode; return copy }
    nonisolated public func interpolation(_ interpolation: Interpolation) -> Image { var copy = self; copy.smoothing = interpolation; return copy }

    /// Whether the edges of a picture are smoothed where they do not lie along pixels, as when it is turned.
    nonisolated public func antialiased(_ isAntialiased: Bool) -> Image { var copy = self; copy.isAntialiased = isAntialiased; return copy }

    /// What it comes to where it is shown.
    enum Resolved {
        case nothing
        case symbol(String, SymbolStyle)
        /// One that the app draws itself.
        case ownSymbol(_AssetCatalog.Symbol, SymbolStyle)
        case picture(Picture)
    }
    struct Picture: Equatable {
        var image: CGImage
        /// Its own size, in points, as it lies in the file.
        var size: CGSize
        var orientation = Orientation.up
        var isTemplate: Bool
        var smoothing: CGImage._Smoothing
        /// As it is shown.
        var sizeUpright: CGSize { orientation.isSideways ? CGSize(width: size.height, height: size.width) : size }
        static func == (a: Picture, b: Picture) -> Bool { a.image === b.image && a.isLaidOut(as: b) && a.smoothing == b.smoothing }
        func isLaidOut(as other: Picture) -> Bool { size == other.size && orientation == other.orientation && isTemplate == other.isTemplate }
    }
    nonisolated func resolved(in environment: EnvironmentValues) -> Resolved {
        func picture(_ image: CGImage, _ scale: CGFloat, _ orientation: Orientation = .up, isTemplate: Bool = false) -> Resolved {
            let smoothing: CGImage._Smoothing = switch smoothing { case .some(.none): .none; case .low?: .low; case .medium?, nil: .medium; case .high?: .high }
            return .picture(Picture(image: image, size: CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale), orientation: orientation,
                                    isTemplate: rendering.map { $0 == .template } ?? isTemplate, smoothing: smoothing))
        }
        var style: SymbolStyle {
            var style = symbolStyle
            // In colors of its own, if it has some.
            if rendering == .original, style.rendering == nil { style.rendering = .multicolor }
            return style
        }
        func ownSymbol(_ name: String, _ bundle: Bundle?) -> Resolved? {
            let catalog = _AssetCatalog.of(bundle), variants = environment.symbolVariants
            // The app has the filled one under a name of its own, if it has one.
            let found = variants.isFilled ? catalog.symbol(name + ".fill") ?? catalog.symbol(name) : catalog.symbol(name)
            return found.map { .ownSymbol($0, style) }
        }
        let around = _AssetCatalog.Surroundings(isDark: environment.colorScheme == .dark, isContrasted: environment.colorSchemeContrast == .increased,
                                                scale: environment.displayScale, isPad: UITraitCollection.current.userInterfaceIdiom == .pad)
        switch content {
        case .symbol(let name): return .symbol(name, style)
        case .picture(let image, let scale, let orientation): return picture(image, scale, orientation)
        case .named(let name, let bundle):
            if let symbol = ownSymbol(name, bundle) { return symbol }
            guard let found = _AssetCatalog.of(bundle).expectedPicture(name, around) else { return .nothing }
            return picture(found.image, found.scale, isTemplate: found.isTemplate == true)
        case .image(let image):
            let isTemplate: Bool? = switch image.renderingMode { case .automatic: nil; case .alwaysTemplate: true; case .alwaysOriginal: false }
            switch image._content {
            case .nothing: return .nothing
            case .symbol(let name, let value, _):
                var style = style
                if let value { style.value = value }
                return .symbol(name, style)
            case .picture(let content, let scale): return picture(content, scale, isTemplate: isTemplate == true || image._tint != nil)
            case .asset(let name, let bundle, let traits):
                if let symbol = ownSymbol(name, bundle) { return symbol }
                guard let found = _AssetCatalog.of(bundle).picture(name, traits.map { _AssetCatalog.Surroundings($0) } ?? around) else { return .nothing }
                return picture(found.image, found.scale, isTemplate: image._tint != nil || (isTemplate ?? (found.isTemplate == true)))
            }
        }
    }
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { ImageNode(view, context) }
}

@MainActor private final class ImageNode: _TypedNode<Image> {
    private var item: LayoutItem!
    /// What gives a picture to the renderer, for as long as it is here.
    private var shown: _PixelView?

    override init(_ view: Image, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { [item] }
    /// What is around it, with what a `UIImage` says of itself.
    private(set) var surroundings = EnvironmentValues()
    override func gather<K: PreferenceKey>(_ key: K.Type, _ value: inout K.Value?) {
        if K.self == SymbolCount.self, let symbol = item as? AnySymbolItem { K.add(symbol.count as! K.Value, to: &value) }
    }
    override func evaluate() {
        surroundings = environment
        if case .image(let image) = view.content { image.surround(&surroundings) }
        switch view.resolved(in: environment) {
        case .nothing:
            show(nil)
            // As on iOS: nothing is drawn, and the log says why.
            item = NoPictureItem(self)
        case .symbol(let name, let style):
            show(nil)
            if let symbol = item as? SymbolItem { (symbol.name, symbol.style) = (name, style) } else { item = SymbolItem(self, name, style) }
        case .ownSymbol(let symbol, let style):
            show(nil)
            if let item = item as? OwnSymbolItem { (item.symbol, item.style) = (symbol, style) } else { item = OwnSymbolItem(self, symbol, style) }
        case .picture(let picture):
            let shown = show(picture.image)!
            shown._smoothing = picture.smoothing
            // The next picture of a camera takes the place of the last: nothing is laid out again for it.
            if let item = item as? PictureItem, item.look == PictureItem.Look(picture, view, environment) { return }
            item = PictureItem(self, shown, PictureItem.Look(picture, view, environment))
        }
        graph.invalidateLayout()
    }
    @discardableResult private func show(_ image: CGImage?) -> _PixelView? {
        if let shown, image != nil { shown.image = image } else {
            if let shown { UIDisplay._setShown(shown, false) }
            shown = image.map { _PixelView(image: $0) }
            if let shown { UIDisplay._setShown(shown, true) }
        }
        return shown
    }
    override func unmount() {
        super.unmount()
        show(nil)
    }
}
@MainActor private final class NoPictureItem: LayoutItem {
    init(_ node: ImageNode) { super.init(node.graph) }
}

/// What is drawn of a symbol and moved as one: the sign, what that stands on, the stroke through both.
struct SymbolLayer {
    enum Role { case sign, ground, stroke }
    /// An outline, its inside or both.
    struct Figure {
        let purpose: String, path: Path, style: _ResolvedStyle
        var line: CGFloat?
        var isFilled = false, isEvenOdd = true
    }
    var role = Role.sign
    /// What another symbol calls the same layer.
    let name: String
    /// Whether it is one of those that show a value.
    var showsValue = false
    var figures: [Figure]
}

/// What the symbols of the system and those of an app have in common: they stand in a font, change from one to another, and are moved by effects.
@MainActor private class AnySymbolItem: LayoutItem {
    fileprivate unowned let node: ImageNode
    private lazy var change = ContentChange(graph)
    /// Where the layers go one after another, and the change that it is since.
    private var goal: (pose: SymbolPose, number: Int)?
    final var style: SymbolStyle
    init(_ node: ImageNode, _ style: SymbolStyle) {
        (self.node, self.style) = (node, style)
        super.init(node.graph)
    }
    final var fontSize: CGFloat { (node.surroundings.font ?? .body).pointSize(in: node.surroundings.dynamicTypeSize) }
    final var weight: Font.Weight { node.surroundings.fontWeight ?? node.surroundings.font?.weight ?? .regular }
    /// What is shown, so that a transition knows another.
    var shown: AnyHashable { fatalError() }
    /// Whether there is something to draw, which the log says if it should be.
    var isThere: Bool { true }
    /// What a screen reader calls it.
    var spokenName: String? { nil }
    /// What is drawn in a frame of this size, from back to front.
    func layers(_ lights: SymbolMotion.Lights?, _ size: CGSize) -> [SymbolLayer] { [] }
    final var count: SymbolCount {
        guard isThere else { return SymbolCount() }
        let layers = layers(nil, CGSize(width: 24, height: 24))
        return SymbolCount(layers: layers.count, signs: layers.count { $0.role == .sign }, lights: layers.count(where: \.showsValue))
    }

    final override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let transition = node.surroundings.contentTransition, first = pass.elements.count
        guard isThere, !node.surroundings.isRedacted else {
            if isThere { drawPlaceholder(nil, ForegroundStyle()._resolve(in: node.surroundings), frame, &pass) }
            return change.follow(transition, shown, &pass, from: first)
        }
        guard let motion = node.surroundings.symbolMotion else {
            draw(nil, transition, frame, &pass)
            return group(transition, node.surroundings, frame, &pass, from: first)
        }
        // An effect moves it in an element of its own.
        pass.add(elementID("posed"), "view", frame, Self.attributes(motion.whole, frame.size, pass)) { draw(motion, transition, CGRect(origin: .zero, size: frame.size), &$0) }
        group(transition, node.surroundings, frame, &pass, from: first)
    }
    private static func attributes(_ pose: SymbolPose, _ size: CGSize, _ pass: RenderPass) -> [String: AttributeValue] {
        // The engine turns sides and turns around with the language. Left stays left, and a clock runs as it does.
        let side: Double = pass.window.isMirrored ? -1 : 1
        return ["opacity": .number(pose.opacity), "scaleX": .number(pose.scale), "scaleY": .number(pose.scale), "rotation": .number(pose.turn * side),
                "translationX": .number((pose.x * side + pose.ahead) * Double(size.height)), "translationY": .number(pose.y * Double(size.height))]
    }
    private func draw(_ motion: SymbolMotion?, _ transition: ContentTransition, _ frame: CGRect, _ pass: inout RenderPass) {
        let layers = layers(motion?.lights, frame.size), first = pass.elements.count
        if let motion, motion.goal != goal?.pose { goal = (motion.goal, graph.transactionNumber) }
        guard transition.isOfSymbols || motion?.isLayered == true else {
            for figure in layers.flatMap(\.figures) { paint(figure, motion?.whole, frame, &pass) }
            return change.follow(transition, shown, &pass, from: first)
        }
        let motion = motion ?? SymbolMotion(), outer = pass.transaction
        var sign = 0
        for (index, layer) in layers.enumerated() {
            let pose = motion.pose(of: index, sign: layer.role == .sign ? sign : nil)
            if layer.role == .sign { sign += 1 }
            // What all of them do, each does a moment after the one before.
            let after = motion.stagger * Double(motion.isReversed ? layers.count - 1 - index : index)
            if after > 0, goal?.number == graph.transactionNumber, let animation = outer.animation { pass.transaction.animation = animation.delay(after) }
            pass.add(elementID("moved \(index)"), "view", frame, Self.attributes(pose, frame.size, pass)) { inside in
                for figure in layer.figures { paint(figure, motion.whole.joined(with: pose), CGRect(origin: .zero, size: frame.size), &inside) }
            }
            pass.transaction = outer
        }
        change.follow(transition, shown, &pass, from: first, layers: layers)
    }
    private func paint(_ figure: SymbolLayer.Figure, _ pose: SymbolPose?, _ frame: CGRect, _ pass: inout RenderPass) {
        let first = pass.elements.count, (path, style) = (figure.path, figure.style)
        if case .color(let color) = style.paint, style.shadows.isEmpty, style.blend == .normal {
            var attributes: [String: AttributeValue] = ["path": .numbers(path.numbers(frame.size))]
            if figure.isFilled {
                attributes["fillColor"] = .string(color.opacity(pose.map { max($0.drawn - $0.begun, 0) } ?? 1).css)
                if figure.isEvenOdd { attributes["fillRule"] = .string("evenodd") }
            }
            if let line = figure.line {
                attributes["strokeColor"] = .string(color.css)
                attributes["strokeWidth"] = .number(Double(line))
                attributes["strokeCap"] = .string("round")
                attributes["strokeJoin"] = .string("round")
                if let pose { attributes["strokeStart"] = .number(pose.begun); attributes["strokeEnd"] = .number(pose.drawn) }
            }
            pass.add(elementID(figure.purpose), "shape", frame, attributes)
        } else {
            if figure.isFilled { draw(path, style, frame, &pass, purpose: figure.purpose, isEvenOdd: figure.isEvenOdd) }
            if let line = figure.line { draw(path.strokedPath(StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round)), style, frame, &pass, purpose: "line " + figure.purpose) }
        }
        let symbol = DrawnSymbol(spokenName, node.view)
        for index in first..<pass.elements.count { pass.elements[index].symbol = symbol }
    }
}
/// A symbol of the app's own, as its designer drew it for each weight.
@MainActor private final class OwnSymbolItem: AnySymbolItem {
    var symbol: _AssetCatalog.Symbol
    init(_ node: ImageNode, _ symbol: _AssetCatalog.Symbol, _ style: SymbolStyle) {
        self.symbol = symbol
        super.init(node, style)
    }
    override var shown: AnyHashable { ObjectIdentifier(symbol) }
    override var spokenName: String? { node.view.spokenName(in: node.surroundings) }
    private var drawing: _AssetCatalog.Symbol.Drawing? { found?.drawing }
    private var found: (drawing: _AssetCatalog.Symbol.Drawing, factor: CGFloat)? {
        let scale: Character = switch node.surroundings.imageScale { case .small: "S"; case .medium: "M"; case .large: "L" }
        return symbol.drawing(weight: weight.rawValue, scale: scale)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        guard let (drawing, factor) = found else { return .zero }
        let unit = fontSize * factor / 100, own = CGSize(width: drawing.width * unit, height: (drawing.bottom - drawing.top) * unit)
        return node.view.isResizable ? proposal.replacingUnspecifiedDimensions(by: own) : own
    }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        guard key.id == ObjectIdentifier(FirstTextBaselineID.self) || key.id == ObjectIdentifier(LastTextBaselineID.self), let drawing, drawing.bottom > drawing.top else { return nil }
        // Its designer has said where the letters beside it stand.
        return dimensions.height * -drawing.top / (drawing.bottom - drawing.top)
    }
    override func layers(_ lights: SymbolMotion.Lights?, _ size: CGSize) -> [SymbolLayer] {
        guard let drawing, drawing.width > 0, drawing.bottom > drawing.top else { return [] }
        let unit = min(size.width / drawing.width, size.height / (drawing.bottom - drawing.top))
        let grid = CGRect(x: size.width / 2 - drawing.width / 2 * unit, y: size.height / 2 - (drawing.top + drawing.bottom) / 2 * unit, width: 24 * unit, height: 24 * unit)
        let layers = SymbolLayers(drawing.layers.map { layer in layer.color.flatMap { Color(ofSymbol: $0) } }, style, node.surroundings)
        guard layers.areApart, drawing.layers.count > 1 else {
            // Of one color it is one shape: where its parts lie over each other it is not twice as strong.
            let outline = drawing.layers.map(\.path).joined(separator: " ")
            return [SymbolLayer(name: outline, figures: [.init(purpose: "icon", path: SymbolDrawing.path(outline, in: grid), style: layers[0], isFilled: true, isEvenOdd: false)])]
        }
        return drawing.layers.enumerated().map { index, layer in
            SymbolLayer(name: layer.path, figures: [.init(purpose: "layer \(index)", path: SymbolDrawing.path(layer.path, in: grid), style: layers[layers.mode == .multicolor ? index : layer.level ?? 0], isFilled: true, isEvenOdd: false)])
        }
    }
}

@MainActor private final class SymbolItem: AnySymbolItem {
    private static var missing: Set<String> = []
    var name: String
    init(_ node: ImageNode, _ name: String, _ style: SymbolStyle) {
        self.name = name
        super.init(node, style)
    }
    override var shown: AnyHashable { symbol }
    override var spokenName: String? { SymbolNames.name(of: name, in: node.surroundings.locale) }
    /// The size of the font, as the scale of the image has it.
    private var em: CGFloat {
        let scale: CGFloat = switch node.surroundings.imageScale { case .small: 0.8; case .medium: 1; case .large: 1.28 }
        return fontSize * scale
    }
    private var symbol: SymbolDrawing? {
        guard let symbol = SymbolDrawing(systemName: name)?.with(node.surroundings.symbolVariants), SymbolDrawing.outline(of: symbol.icon) != nil else { return nil }
        return symbol
    }
    /// The width of the lines, of an em.
    private var line: CGFloat { symbol?.line(weight) ?? 0 }
    private var metrics: SymbolDrawing.Metrics { symbol?.metrics(line: line) ?? SymbolDrawing.Metrics(box: .zero, ink: .zero, room: (0, 0)) }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let own = metrics.size(em: em)
        return node.view.isResizable ? proposal.replacingUnspecifiedDimensions(by: own) : own
    }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        // Its middle is that of the capitals beside it, whatever its scale.
        guard key.id == ObjectIdentifier(FirstTextBaselineID.self) || key.id == ObjectIdentifier(LastTextBaselineID.self) else { return nil }
        let (ink, room) = (metrics.ink, metrics.room), whole = ink.height + room.above + room.below
        let middle = whole > 0 ? dimensions.height * (room.above + ink.height / 2) / whole : dimensions.height / 2
        return middle + 0.352 * fontSize
    }
    override var isThere: Bool {
        guard symbol != nil else {
            // As on iOS: nothing is drawn, and the log says why.
            if Self.missing.insert(name).inserted { print("No symbol named '\(name)' found") }
            return false
        }
        return metrics.ink.width > 0 && metrics.ink.height > 0
    }
    /// Whether what shows a value is moved layer by layer, or lit.
    private var isMoved: Bool { node.surroundings.symbolMotion != nil || node.surroundings.contentTransition.isOfSymbols }
    override func layers(_ lights: SymbolMotion.Lights?, _ size: CGSize) -> [SymbolLayer] {
        guard let symbol, let outline = SymbolDrawing.outline(of: symbol.icon) else { return [] }
        let metrics = metrics, (ink, room, box) = (metrics.ink, metrics.room, metrics.box), bearing = SymbolDrawing.Metrics.bearing
        // Where an em is drawn as so many points, the drawing is as large as the frame lets it.
        let em = min(size.width / (ink.width + 2 * bearing), size.height / (ink.height + room.above + room.below)), unit = em / SymbolDrawing.em, line = line * em
        let grid = CGRect(x: size.width / 2 - box.midX * unit, y: size.height / 2 + (room.above - room.below) / 2 * em - box.midY * unit, width: 24 * unit, height: 24 * unit)
        let layers = SymbolLayers(symbol, style, node.surroundings)
        func figure(_ purpose: String, _ path: Path, isStroked: Bool = true, isFilled: Bool = false, layer: Int = 0, weight: CGFloat = 1) -> SymbolLayer.Figure {
            .init(purpose: purpose, path: path, style: layers[layer], line: isStroked ? line * weight : nil, isFilled: isFilled)
        }
        // What shows a value is drawn piece by piece where it does, or is moved so.
        let series = lights != nil || style.value != nil || isMoved ? symbol.series : nil
        let isDrawn = lights == nil && (style.variableValue ?? node.surroundings.symbolVariableValueMode ?? .color) == .draw
        /// How much is on of a piece, and how it is drawn: its inside, or its lines.
        func share(_ index: Int) -> CGFloat {
            if let lights { return lights.layers.contains(index) ? 1 : 0 }
            let part = CGFloat(style.value ?? 1) * CGFloat(series!.steps.count) - CGFloat(index)
            return isDrawn && !series!.steps[index].isFilled ? min(max(part, 0), 1) : part > 0 ? 1 : 0
        }
        func stroke(_ path: Path, _ share: CGFloat = 1) -> Path { path.outline(ofLines: line * share) }
        /// The pieces, each in a layer of its own. In a body that is all of one color they are holes, and those that are off are filled a little again.
        func pieces(in grid: CGRect, areHoles: Bool, weight: CGFloat = 1) -> [SymbolLayer] {
            guard let series else { return [] }
            return series.steps.enumerated().map { index, step in
                let path = SymbolDrawing.path(step.outline, in: grid), share = share(index)
                var figures: [SymbolLayer.Figure] = []
                if share < 1, lights?.hidesOthers != true {
                    if areHoles { figures.append(figure("off\(index)", step.isFilled ? path : stroke(path, weight), isStroked: false, isFilled: true, layer: SymbolLayers.off)) }
                    else { figures.append(figure("off\(index)", path, isStroked: !step.isInside || !step.isFilled, isFilled: step.isFilled, layer: SymbolLayers.off, weight: weight)) }
                }
                if share > 0, !areHoles { figures.append(figure("step\(index)", share < 1 ? path.trimmedPath(from: 0, to: share) : path, isStroked: !step.isInside || !step.isFilled, isFilled: step.isFilled, weight: weight)) }
                return SymbolLayer(name: "\(symbol.icon) \(index)", showsValue: true, figures: figures)
            }
        }
        /// The holes that the pieces are in a body. One that is not to be seen at all is none.
        func holes(in grid: CGRect, _ weight: CGFloat) -> Path {
            var all = Path()
            for (index, step) in (series?.steps ?? []).enumerated() where share(index) > 0 || lights?.hidesOthers != true {
                let path = SymbolDrawing.path(step.outline, in: grid)
                all.addPath(step.isFilled ? path : stroke(path, weight))
            }
            return all
        }
        /// What is left out is a hole, through which all that is behind is seen; or it is drawn over the body in a color of its own.
        func filled(_ name: String, on ground: String, _ body: Path, without cut: Path = Path(), and marks: Path = Path(), _ share: CGFloat = 1) -> [SymbolLayer] {
            guard !cut.isEmpty || !marks.isEmpty else { return [SymbolLayer(name: name, figures: [figure("icon", body, isFilled: true)])] }
            var over = cut
            over.addPath(stroke(marks, share))
            if layers.areApart {
                return [SymbolLayer(role: .ground, name: ground, figures: [figure("icon", body, isFilled: true, layer: 1)]),
                        SymbolLayer(name: name, figures: [figure("sign", over, isStroked: false, isFilled: true)])]
            }
            var whole = body
            whole.addPath(over)
            return [SymbolLayer(name: name, figures: [figure("icon", whole, isStroked: false, isFilled: true), figure("edge", body)])]
        }
        if let plate = symbol.plate {
            let inner = grid.insetBy(dx: grid.width * (1 - SymbolDrawing.shareOfPlate) / 2, dy: grid.height * (1 - SymbolDrawing.shareOfPlate) / 2)
            let onPlate = SymbolDrawing.path(series?.rest.lines ?? outline, in: inner), shapeOfPlate = SymbolDrawing.path(SymbolDrawing.outline(of: plate), in: grid)
            if symbol.isFilled {
                let areHoles = !layers.areApart
                let name = series == nil ? "\(symbol.icon) in \(plate)" : "\(plate) of \(symbol.icon)"
                return filled(name, on: "full \(plate)", shapeOfPlate, without: areHoles ? holes(in: inner, 1) : Path(), and: onPlate) + pieces(in: inner, areHoles: areHoles)
            }
            let sign = onPlate.isEmpty ? [] : [SymbolLayer(name: "\(symbol.icon) on it", figures: [figure("icon", onPlate)])]
            return [SymbolLayer(role: .ground, name: "\(plate)", figures: [figure("plate", shapeOfPlate, layer: 1)])] + sign + pieces(in: inner, areHoles: false)
        }
        var drawn: [SymbolLayer] = []
        if symbol.isFilled {
            let parts = series?.rest ?? SymbolDrawing.parts(of: symbol.icon, outline), isInside = series?.steps.first?.isInside == true, areHoles = isInside && !layers.areApart
            let body = SymbolDrawing.path(parts.filled, in: grid)
            var cut = SymbolDrawing.path(parts.cut, in: grid)
            if areHoles { cut.addPath(holes(in: grid, parts.share)) }
            if !body.isEmpty {
                // What the pieces lie on is another color than they, also where nothing else lies on it.
                if isInside, layers.areApart, cut.isEmpty, parts.onTop.isEmpty { drawn = [SymbolLayer(role: .ground, name: "body of " + symbol.icon, figures: [figure("icon", body, isFilled: true, layer: 1)])] }
                else { drawn = filled("full " + symbol.icon, on: "body of " + symbol.icon, body, without: cut, and: SymbolDrawing.path(parts.onTop, in: grid), parts.share) }
            }
            if !parts.lines.isEmpty {
                let lines = figure("lines", SymbolDrawing.path(parts.lines, in: grid), weight: parts.weight)
                if drawn.isEmpty { drawn = [SymbolLayer(name: "full " + symbol.icon, figures: [lines])] } else { drawn[drawn.count - 1].figures.append(lines) }
            }
            drawn += pieces(in: grid, areHoles: areHoles, weight: isInside ? parts.share : parts.weight)
        } else {
            let rest = series?.rest.lines ?? outline
            if !rest.isEmpty { drawn = [SymbolLayer(name: symbol.icon, figures: [figure("icon", SymbolDrawing.path(rest, in: grid), layer: symbol.isSlashed ? 1 : 0)])] }
            drawn += pieces(in: grid, areHoles: false)
        }
        if symbol.isSlashed { drawn.append(SymbolLayer(role: .stroke, name: "slash", figures: [figure("slash", SymbolDrawing.path("M4 4 L20 20", in: grid))])) }
        return drawn
    }
}

/// What is made of a symbol whose name does not say it.
public struct SymbolVariants: Hashable, Sendable {
    var isFilled = false, isSlashed = false
    var plate: SymbolDrawing.Plate?
    public static let none = SymbolVariants(), fill = SymbolVariants(isFilled: true), slash = SymbolVariants(isSlashed: true)
    public static let circle = SymbolVariants(plate: .circle), square = SymbolVariants(plate: .square), rectangle = SymbolVariants(plate: .rectangle)
    public var fill: SymbolVariants { joined(with: .fill) }
    public var slash: SymbolVariants { joined(with: .slash) }
    public var circle: SymbolVariants { joined(with: .circle) }
    public var square: SymbolVariants { joined(with: .square) }
    public var rectangle: SymbolVariants { joined(with: .rectangle) }
    public func contains(_ other: SymbolVariants) -> Bool { joined(with: other) == self }
    func joined(with other: SymbolVariants) -> SymbolVariants {
        SymbolVariants(isFilled: isFilled || other.isFilled, isSlashed: isSlashed || other.isSlashed, plate: other.plate ?? plate)
    }
}
extension SymbolDrawing {
    func with(_ variants: SymbolVariants) -> SymbolDrawing {
        var symbol = self
        symbol.plate = plate ?? variants.plate
        symbol.isSlashed = isSlashed || variants.isSlashed
        symbol.isFilled = isFilled || variants.isFilled && (symbol.plate != nil || hasFill)
        return symbol
    }
}
private enum SymbolVariantsKey: EnvironmentKey { static let defaultValue = SymbolVariants.none }
extension EnvironmentValues { public var symbolVariants: SymbolVariants { get { self[SymbolVariantsKey.self] } set { self[SymbolVariantsKey.self] = newValue } } }
private struct SymbolVariantModifier: ViewModifier {
    let variant: SymbolVariants
    @Environment(\.symbolVariants) private var around
    func body(content: Content) -> some View { content.environment(\.symbolVariants, variant == .none ? .none : around.joined(with: variant)) }
}
extension View { nonisolated public func symbolVariant(_ variant: SymbolVariants) -> some View { modifier(SymbolVariantModifier(variant: variant)) } }

private enum ImageScaleKey: EnvironmentKey { static let defaultValue = Image.Scale.medium }
extension EnvironmentValues { public var imageScale: Image.Scale { get { self[ImageScaleKey.self] } set { self[ImageScaleKey.self] = newValue } } }
extension View { nonisolated public func imageScale(_ scale: Image.Scale) -> some View { environment(\.imageScale, scale) } }

public struct Label<Title: View, Icon: View>: View {
    nonisolated(unsafe) let title: Title
    nonisolated(unsafe) let icon: Icon
    nonisolated public init(@ViewBuilder title: () -> Title, @ViewBuilder icon: () -> Icon) {
        self.title = title()
        self.icon = icon()
    }
    @Environment(\.labelStyle) private var style
    public var body: some View { styled(style) }
    private func styled<S: LabelStyle>(_ style: S) -> AnyView {
        AnyView(style.makeBody(configuration: LabelStyleConfiguration(title: .init(view: AnyView(title)), icon: .init(view: AnyView(icon)))))
    }
}
@MainActor @preconcurrency public protocol LabelStyle {
    associatedtype Body: View
    typealias Configuration = LabelStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct LabelStyleConfiguration {
    public struct Title: View { let view: AnyView; public var body: some View { view } }
    public struct Icon: View { let view: AnyView; public var body: some View { view } }
    public let title: Title
    public let icon: Icon
}
public struct DefaultLabelStyle: LabelStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { IconAndTitle(configuration: configuration) }
}
public struct IconOnlyLabelStyle: LabelStyle {
    nonisolated public init() {}
    /// The title is still what a screen reader says.
    public func makeBody(configuration: Configuration) -> some View {
        Named(configuration.title.view) { name in configuration.icon.accessibility(name.map { ["accessibilityLabel": .string($0)] } ?? [:]) }
    }
}
public struct TitleOnlyLabelStyle: LabelStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { configuration.title }
}
extension LabelStyle where Self == DefaultLabelStyle { nonisolated public static var automatic: DefaultLabelStyle { DefaultLabelStyle() } }
extension LabelStyle where Self == IconOnlyLabelStyle { nonisolated public static var iconOnly: IconOnlyLabelStyle { IconOnlyLabelStyle() } }
extension LabelStyle where Self == TitleOnlyLabelStyle { nonisolated public static var titleOnly: TitleOnlyLabelStyle { TitleOnlyLabelStyle() } }
private enum LabelStyleKey: EnvironmentKey { static var defaultValue: any LabelStyle { MainActor.assumeIsolated { UncheckedBox(DefaultLabelStyle()) }.value } }
extension EnvironmentValues { var labelStyle: any LabelStyle { get { self[LabelStyleKey.self] } set { self[LabelStyleKey.self] = newValue } } }
extension View { nonisolated public func labelStyle<S: LabelStyle>(_ style: S) -> some View { environment(\.labelStyle, style) } }
extension Label where Title == Text, Icon == Image {
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage name: String) { self.init { Text(titleKey) } icon: { Image(systemName: name) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage name: String) { self.init { Text(title) } icon: { Image(systemName: name) } }
}
