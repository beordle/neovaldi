import Foundation

/// The place of a text in the view tree. It holds what the text comes to in its environment, and the pictures in it.
@MainActor final class TextNode: _TypedNode<Text> {
    private(set) var resolved = ResolvedText(Text(verbatim: ""), EnvironmentValues())
    private(set) var pictures: [_ViewNode] = []
    private var item: TextItem!
    private var wait: Task<Void, Never>?

    override init(_ view: Text, _ context: _NodeContext) {
        super.init(view, context)
        item = TextItem(self)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { [item] }
    override var children: [_ViewNode] { pictures }

    override func evaluate() {
        // The app's formats and styles may read objects.
        resolved = reading { ResolvedText(view, environment) }
        for (index, picture) in resolved.images.enumerated() {
            var environment = environment
            environment.font = picture.font
            if let foreground = picture.foreground { environment.foreground = foreground }
            if index < pictures.count, pictures[index].update(any: picture.image, environment) { continue }
            let node = makeNode(picture.image, _NodeContext(graph: graph, parent: self, environment: environment))
            if index < pictures.count { pictures[index].unmount(); pictures[index] = node } else { pictures.append(node) }
        }
        while pictures.count > resolved.images.count { pictures.removeLast().unmount() }
        follow(resolved.next)
    }
    /// Evaluates the text again once the time that it shows has gone on.
    private func follow(_ time: Date?) {
        wait?.cancel()
        wait = time.map { time in
            Task { @MainActor [weak self] in
                guard (try? await WallClock.wait(min(time.timeIntervalSince(WallClock.now()), WallClock.longestWait))) != nil, !Task.isCancelled, let self else { return }
                self.graph.invalidate(self)
            }
        }
    }
    override func unmount() {
        super.unmount()
        wait?.cancel()
    }
}

@MainActor private final class TextItem: LayoutItem {
    private unowned let node: TextNode
    private lazy var change = ContentChange(graph)
    override var isText: Bool { true }
    override func computeSpacing() -> ViewSpacing { .text }
    init(_ node: TextNode) {
        self.node = node
        super.init(node.graph)
    }
    private var text: ResolvedText { node.resolved }
    private var piece: TextPiece { text.pieces.first ?? ResolvedText(Text(verbatim: " "), node.environment).pieces[0] }

    /// Either the engine lays the text out as a whole, or it is laid out here in stretches.
    private enum Arrangement {
        case whole(Whole), stretches(Typesetter, Typesetter.Block)
        var size: CGSize { switch self { case .whole(let whole): whole.measure.size; case .stretches(_, let block): block.size } }
    }
    private struct Whole {
        var text, font: String
        var spacing: CGFloat
        var measure: TextMeasure
        /// How many lines it may have.
        var lines: Int
    }
    private var known: [ProposedViewSize: Arrangement] = [:], knownGeneration = 0

    /// The text as it is laid out in `proposal`: asked for by its size, its baselines and its drawing.
    private func layout(_ proposal: ProposedViewSize) -> Arrangement {
        if knownGeneration != graph.layoutGeneration { (known, knownGeneration) = ([:], graph.layoutGeneration) }
        if let arrangement = known[proposal] { return arrangement }
        let arrangement = arrange(proposal)
        known[proposal] = arrangement
        return arrangement
    }
    private func arrange(_ proposal: ProposedViewSize) -> Arrangement {
        let environment = node.environment, width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        if text.isUniform, environment.lineHeight == nil {
            let (whole, isDone) = whole(proposal, width)
            // Lines that stand as the font has them, or only one of them.
            if isDone, environment.lineSpacing == 0 && piece.font.leading == .standard || whole.measure.size.height < 1.5 * lineHeight(whole) { return .whole(whole) }
        }
        return stretches(proposal, width)
    }

    /// Counted from the left, whichever way the layout goes: a line runs as its letters do.
    private var alignment: TextAlignment {
        switch (node.environment.multilineTextAlignment, node.environment.layoutDirection) {
        case (.leading, .rightToLeft): .trailing
        case (.trailing, .rightToLeft): .leading
        case (let alignment, _): alignment
        }
    }
    private func measure(_ text: String, _ font: String, _ width: CGFloat?, _ lines: Int, _ spacing: CGFloat) -> TextMeasure {
        graph.backend.measureText(text, font: font, maxWidth: width, maxLines: lines, letterSpacing: spacing)
    }
    private func lineHeight(_ whole: Whole) -> CGFloat { measure(" ", whole.font, nil, 1, 0).size.height }

    /// Not done where the text is to be cut in a way that the engine cannot: it cuts at the end only.
    private func whole(_ proposal: ProposedViewSize, _ width: CGFloat?) -> (Whole, isDone: Bool) {
        let environment = node.environment, piece = piece
        // An empty text is one line high and has no width.
        let text = text.string.isEmpty ? " " : text.string
        /// Whether it matters here that the engine would cut the text.
        let cutsItself = environment.minimumScaleFactor < 1 || environment.allowsTightening || environment.leavesNoMark || environment.truncationMode != .tail
        func attempt(_ scale: CGFloat, tightening: CGFloat = 0) -> (result: Whole, fits: Bool) {
            var font = piece.font
            font.size *= scale
            let name = font.attribute, spacing = piece.spacing * scale - tightening * font.size
            let whole = measure(text, name, width, 0, spacing)
            var lines = environment.lineLimit ?? 0
            if let height = proposal.height, height.isFinite, whole.size.height > height + 0.5 {
                // Too high for its place: as many lines as fit, and one at the least.
                let least = max(1, Int(height / max(measure(text, name, nil, 1, spacing).size.height, 1)))
                lines = lines > 0 ? min(lines, least) : least
            }
            let shown = lines > 0 ? measure(text, name, width, lines, spacing) : whole
            var fits = shown.size.height >= whole.size.height - 0.5
            // A word that is wider than its place has no second line to go to: the engine cuts it.
            if fits, let width, cutsItself, whole.size.height < measure(text, name, nil, 1, spacing).size.height * 1.5 { fits = measure(text, name, nil, 0, spacing).size.width <= width + 0.5 }
            return (Whole(text: text, font: name, spacing: spacing, measure: shown, lines: lines), fits)
        }
        var (result, fits) = attempt(1)
        if !fits { (result, fits) = squeezed(result, attempt: attempt) }
        if !fits, environment.leavesNoMark { return (result, false) }
        if !fits, environment.truncationMode != .tail {
            guard result.lines == 1, let width else { return (result, false) }
            // One line is found here, and stays one label.
            cut(&result, width, environment.truncationMode)
        }
        if let width { result.measure.size.width = min(result.measure.size.width, max(width, 0)) }
        if self.text.string.isEmpty { result.measure.size.width = 0 }
        if environment.leastLines > 1 {
            result.measure.size.height = max(result.measure.size.height, lineHeight(result) * CGFloat(environment.leastLines))
        }
        return (result, true)
    }
    /// What does not fit has its letters stand closer, and then be smaller, as far as the view allows either.
    private func squeezed<Result>(_ result: Result, attempt: (_ scale: CGFloat, _ tightening: CGFloat) -> (result: Result, fits: Bool)) -> (Result, Bool) {
        let environment = node.environment
        var result = result, fits = false
        func search(_ low: CGFloat, _ high: CGFloat, _ attempt: (CGFloat) -> (result: Result, fits: Bool)) {
            // The largest that all of it fits with, to a sixteenth of what may be taken away.
            var low = low, high = high
            let least = attempt(low)
            (result, fits) = (least.result, least.fits)
            for _ in 0..<4 where fits {
                let middle = (low + high) / 2, next = attempt(middle)
                if next.fits { low = middle; result = next.result } else { high = middle }
            }
        }
        let most: CGFloat = environment.allowsTightening ? 0.05 : 0
        if most > 0 { search(-most, 0) { attempt(1, -$0) } }
        if !fits, environment.minimumScaleFactor < 1 { search(max(environment.minimumScaleFactor, 0.05), 1) { attempt($0, most) } }
        return (result, fits)
    }
    private func cut(_ result: inout Whole, _ width: CGFloat, _ mode: Text.TruncationMode) {
        let characters = Array(result.text)
        func with(_ count: Int) -> String {
            let head = mode == .middle ? (count + 1) / 2 : 0
            return String(characters.prefix(head)) + "…" + String(characters.suffix(count - head))
        }
        var low = 0, high = characters.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if measure(with(middle), result.font, nil, 1, result.spacing).size.width <= width { low = middle } else { high = middle - 1 }
        }
        result.text = with(low)
        result.measure = measure(result.text, result.font, nil, 1, result.spacing)
    }

    private func stretches(_ proposal: ProposedViewSize, _ width: CGFloat?) -> Arrangement {
        let environment = node.environment
        let pictures = node.pictures.map { picture -> Typesetter.Picture in
            guard let item = picture.items.first else { return Typesetter.Picture(size: .zero, baseline: 0) }
            let dimensions = item.dimensions(.unspecified)
            return Typesetter.Picture(size: dimensions.size, baseline: dimensions[explicit: .firstTextBaseline] ?? dimensions.height)
        }
        var setter = Typesetter(pieces: text.pieces.isEmpty ? [piece] : text.pieces, pictures: pictures, backend: graph.backend)
        setter.lineSpacing = environment.lineSpacing
        setter.lineHeight = environment.lineHeight
        setter.alignment = alignment
        (setter.truncation, setter.leavesNoMark) = (environment.truncationMode, environment.leavesNoMark)
        if environment.fillsLines { setter.fills = width }
        let height = proposal.height.flatMap { $0.isFinite ? $0 : nil }
        func attempt(_ scale: CGFloat, _ tightening: CGFloat) -> (result: (Typesetter, Typesetter.Block), fits: Bool) {
            var setter = setter
            (setter.scale, setter.tightening) = (scale, tightening)
            let block = setter.layout(width: width, height: height, maxLines: environment.lineLimit ?? 0)
            return ((setter, block), !block.isCut)
        }
        var (result, fits) = attempt(1, 0)
        if !fits { (result, fits) = squeezed(result, attempt: attempt) }
        if let width { result.1.size.width = min(result.1.size.width, max(width, 0)) }
        if let line = result.1.lines.last?.height, environment.leastLines > 1 {
            let lines = CGFloat(environment.leastLines)
            result.1.size.height = max(result.1.size.height, lines * line + (lines - 1) * environment.lineSpacing)
        }
        return .stretches(result.0, result.1)
    }

    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { layout(proposal).size }
    override func computeGuide(_ key: AlignmentKey, _ dimensions: ViewDimensions) -> CGFloat? {
        let isFirst = key.id == ObjectIdentifier(FirstTextBaselineID.self)
        if key.id == ObjectIdentifier(LeadingTextID.self) { return 0 }
        guard isFirst || key.id == ObjectIdentifier(LastTextBaselineID.self) else { return nil }
        switch layout(dimensions.proposal) {
        case .whole(let whole): return isFirst ? whole.measure.baseline : whole.measure.size.height - lineHeight(whole) + whole.measure.baseline
        case .stretches(_, let block): return (isFirst ? block.lines.first : block.lines.last).map { $0.top + $0.baseline }
        }
    }

    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let first = pass.elements.count, isRedacted = node.environment.isRedacted, transition = node.environment.contentTransition
        switch layout(proposal) {
        case .whole(let whole):
            if isRedacted { return drawPlaceholder(text.string.isEmpty ? 0 : max(1, Int((frame.height / max(lineHeight(whole), 1)).rounded())), piece.style, frame, &pass) }
            render(whole, frame, &pass)
            describe(&pass, from: first)
            change.follow(transition, [whole.text, whole.font], &pass, from: first)
            group(transition, node.environment, frame, &pass, from: first)
        case .stretches(let setter, let block):
            if isRedacted { return drawPlaceholder(block.lines.count, piece.style, frame, &pass) }
            render(setter, block, frame, &pass)
            describe(&pass, from: first)
            change.follow(transition, text.pieces.flatMap { [$0.string, $0.font.attribute] }, &pass, from: first)
            group(transition, node.environment, frame, &pass, from: first)
        }
    }
    /// How it is read, and what it is.
    private func describe(_ pass: inout RenderPass, from first: Int) {
        guard !text.speech.isEmpty || text.contentType != nil || text.heading != nil, first < pass.elements.count else { return }
        var details = SpokenDetails()
        (details.speech, details.contentType, details.level) = (text.speech, text.contentType, text.heading?.number)
        pass.elements[pass.elements.count - 1].details.add(details)
    }
    private func render(_ layout: Whole, _ frame: CGRect, _ pass: inout RenderPass) {
        let piece = piece, string = text.string
        var attributes = appearance(piece, layout.font, layout.spacing)
        attributes["value"] = .string(string.isEmpty ? "" : layout.text)
        attributes["numberOfLines"] = .number(Double(layout.lines))
        // A screen reader reads what was cut away, too.
        if !text.spoken.isEmpty, layout.text != text.spoken { attributes["accessibilityLabel"] = .string(text.spoken) }
        switch alignment {
        case .leading: break
        case .center: attributes["textAlign"] = .string("center")
        case .trailing: attributes["textAlign"] = .string("right")
        }
        if piece.underline != nil { attributes["textDecoration"] = .string("underline") }
        if piece.strikethrough != nil { attributes["textDecoration"] = .string("strikethrough") }
        drawText(attributes, piece.style, frame, &pass)
    }
    private func appearance(_ piece: TextPiece, _ font: String, _ spacing: CGFloat) -> [String: AttributeValue] {
        var attributes: [String: AttributeValue] = ["font": .string(font)]
        if spacing != 0 { attributes["letterSpacing"] = .number(Double(spacing)) }
        if node.environment.isTextSelectable { attributes["selectable"] = .bool(true) }
        return attributes
    }

    private func render(_ setter: Typesetter, _ block: Typesetter.Block, _ frame: CGRect, _ pass: inout RenderPass) {
        // Read as one text; the links in it are found one by one as well.
        let hasLinks = setter.pieces.contains { $0.link != nil }
        let attributes: [String: AttributeValue] = [
            "accessibilityCategory": .string("text"), "accessibilityLabel": .string(text.spoken), "accessibilityNavigation": .string(text.spoken.isEmpty ? "ignored" : hasLinks ? "cover" : "leaf"),
        ]
        pass.add(elementID("text"), "view", frame, attributes, isRightToLeft: false) { inside in
            for (row, line) in block.lines.enumerated() {
                for (column, fragment) in line.fragments.enumerated() { render(setter, line, fragment, "\(row) \(column)", &inside) }
            }
        }
    }
    private func render(_ setter: Typesetter, _ line: Typesetter.Line, _ fragment: Typesetter.Fragment, _ place: String, _ pass: inout RenderPass) {
        let piece = setter.pieces[fragment.piece], frame = fragment.frame.offsetBy(dx: 0, dy: line.top)
        if let background = piece.background {
            pass.add(elementID("back \(place)"), "view", CGRect(x: frame.minX, y: line.top, width: frame.width, height: line.height), ["background": .string(background.css)])
        }
        if case .image(let index) = piece.content {
            node.pictures[index].items.first?.render(frame, ProposedViewSize(frame.size), &pass)
            return
        }
        var font = piece.font
        font.size *= setter.scale
        var attributes = appearance(piece, font.attribute, setter.spacing(fragment.piece))
        attributes["value"] = .string(fragment.text)
        attributes["numberOfLines"] = .number(1)
        func draw(_ decoration: TextPiece.Line, _ name: String, at y: CGFloat) {
            // The engine's own line is solid and has the color of the letters.
            if decoration.color == nil, decoration.pattern == .solid, attributes["textDecoration"] == nil { attributes["textDecoration"] = .string(name); return }
            let thickness = max(1, (font.size / 14 * 2).rounded() / 2), box = CGRect(x: frame.minX, y: y, width: frame.width, height: thickness)
            let paint = decoration.color.map { Paint.color($0) } ?? piece.style.paint
            var path = Path()
            path.move(to: CGPoint(x: 0, y: thickness / 2))
            path.addLine(to: CGPoint(x: frame.width, y: thickness / 2))
            self.draw(path.strokedPath(StrokeStyle(lineWidth: thickness, dash: decoration.pattern.dash.map { $0 * thickness })), _ResolvedStyle(paint: paint), box, &pass, purpose: " \(name) \(place)")
        }
        if let underline = piece.underline { draw(underline, "underline", at: line.top + fragment.baseline + font.size * 0.09) }
        if let strikethrough = piece.strikethrough { draw(strikethrough, "strikethrough", at: line.top + fragment.baseline - font.size * 0.27) }
        // The engine is given the room that it measured: less would have it cut the text.
        var room = frame
        room.size.width = measure(fragment.text, font.attribute, nil, 1, setter.spacing(fragment.piece)).size.width
        let first = pass.elements.count
        if font.stretch == 1 { drawText(attributes, piece.style, room, &pass, purpose: " \(place)") } else {
            // Its middle stays where it is.
            let middle = room.minX + room.width * font.stretch / 2
            pass.add(elementID("stretched \(place)"), "view", CGRect(x: middle - room.width / 2, y: room.minY, width: room.width, height: room.height), ["scaleX": .number(Double(font.stretch))]) {
                drawText(attributes, piece.style, CGRect(origin: .zero, size: room.size), &$0, purpose: " \(place)")
            }
        }
        guard let link = piece.link, let label = pass.elements[first...].firstIndex(where: { $0.attributes["accessibilityNavigation"] != .string("ignored") }) else {
            for index in pass.elements.indices[first...] { pass.elements[index].attributes["accessibilityNavigation"] = .string("ignored") }
            return
        }
        pass.elements[label].attributes.merge(["accessibilityCategory": .string("link"), "accessibilityLabel": .string(fragment.text), "onTap": .event]) { $1 }
        pass.elements[label].handlers["onTap"] = { [weak node] _ in if let node, node.environment.isEnabled { node.environment.openURL(link) } }
    }
}
