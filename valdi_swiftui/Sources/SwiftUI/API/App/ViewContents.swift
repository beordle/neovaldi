import Foundation
import UIKit

/// The SwiftUI views that stand in the `UIView`s of one place, whether those are still there or were only measured. When that place goes, they go,
/// whoever keeps the `UIView`s.
@MainActor final class HostedViews {
    private struct Known { weak var view: HostedView? }
    private var all: [ObjectIdentifier: Known] = [:]
    func add(_ view: HostedView) {
        if all.count % 64 == 63 { all = all.filter { $0.value.view?.node != nil } }
        all[ObjectIdentifier(view)] = Known(view: view)
    }
    func leave(_ owner: _ViewNode) {
        for known in all.values { if let view = known.view, view.node?.parent === owner { view.leave() } }
        all = [:]
    }
}
/// A place in the tree that `UIView`s are shown at.
@MainActor protocol HostsViews: _ViewNode { var hostedViews: HostedViews { get } }

/// A SwiftUI view that stands in a `UIView`: that of a controller, or what a view of the system draws. It is made once it is known where in
/// the tree that is, and kept with the `UIView`.
@MainActor final class HostedView {
    private(set) var node: _TypedNode<AnyView>?
    private var overlap: OverlapItem?
    private var root: AnyView
    init(_ root: AnyView) { self.root = root }
    /// Brings it to where its owner stands now.
    func item(in owner: _ViewNode, _ environment: EnvironmentValues) -> LayoutItem {
        if let node, node.parent === owner, node.isMounted { node.update(root, environment) } else {
            node?.unmount()
            node = AnyView._makeNode(root, _NodeContext(graph: owner.graph, parent: owner, environment: environment))
            overlap = OverlapItem(owner.graph) { [unowned self] in node?.items ?? [] }
            (owner as? any HostsViews)?.hostedViews.add(self)
        }
        return overlap!
    }
    /// The next view in its place.
    func become(_ root: AnyView) {
        self.root = root
        if let node, node.isMounted { node.update(root, node.environment) }
    }
    /// As it was measured last.
    var known: LayoutItem? { overlap }
    func leave() {
        node?.unmount()
        (node, overlap) = (nil, nil)
    }
}

/// What a label or an image view shows, as SwiftUI draws it.
@MainActor final class ContentsHost {
    let hosted: HostedView
    private var contents: _ViewContents?
    init() { hosted = HostedView(AnyView(EmptyView())) }
    static func of(_ view: UIView) -> ContentsHost {
        if let host = view._host as? ContentsHost { return host }
        let host = ContentsHost()
        view._host = host
        return host
    }

    /// Nothing that SwiftUI says of the text and the symbols around it reaches into a `UIView`.
    private func surroundings(_ owner: _ViewNode, _ contents: _ViewContents, isRightToLeft: Bool) -> EnvironmentValues {
        var values = owner.environment
        (values.font, values.fontWeight, values.fontDesign, values.textStyle, values.textCase) = (nil, nil, nil, TextRunStyle(), nil)
        (values.lineSpacing, values.lineHeight, values.isTextSelectable, values.foregroundLevels) = (0, nil, false, ForegroundLevels())
        (values.symbolVariants, values.imageScale, values.symbolRenderingMode, values.symbolVariableValueMode, values.symbolColorRenderingMode) = (.none, .medium, nil, nil, nil)
        (values.leastLines, values.lineLimit, values.minimumScaleFactor, values.allowsTightening, values.leavesNoMark, values.fillsLines) = (0, nil, 1, false, false, false)
        (values.truncationMode, values.multilineTextAlignment) = (.tail, .leading)
        // Left is left in a `UIView`, whichever way the language goes.
        values.layoutDirection = .leftToRight
        func aligned(_ alignment: NSTextAlignment) -> TextAlignment {
            switch alignment {
            case .center: .center
            case .left: .leading
            case .right: .trailing
            case .natural, .justified: isRightToLeft ? .trailing : .leading
            }
        }
        switch contents {
        case .writing(let writing):
            values.lineLimit = writing.lines > 0 ? writing.lines : nil
            switch writing.breakMode {
            case .byWordWrapping, .byCharWrapping: values.leavesNoMark = true
            case .byClipping: values.leavesNoMark = writing.lines != 1
            case .byTruncatingHead: values.truncationMode = .head
            case .byTruncatingMiddle: values.truncationMode = .middle
            case .byTruncatingTail: break
            }
            // Only a single line gives way so.
            if writing.lines == 1 { (values.minimumScaleFactor, values.allowsTightening) = (writing.leastScale, writing.tightens) }
            values.multilineTextAlignment = aligned(writing.alignment)
            values.fillsLines = writing.isInParagraphs
        case .picture(let showing):
            values.font = .system(size: 17)
            if showing.image.renderingMode != .alwaysOriginal { values.foreground = AnyShapeStyle(Color(uiColor: showing.tint)) }
        case .typing(let typing): values.multilineTextAlignment = aligned(typing.alignment)
        case .reading(_, let isSelectable, _, let alignment): (values.isTextSelectable, values.multilineTextAlignment) = (isSelectable, aligned(alignment))
        }
        return values
    }
    private func item(_ contents: _ViewContents, in owner: _ViewNode, isRightToLeft: Bool) -> LayoutItem {
        let environment = surroundings(owner, contents, isRightToLeft: isRightToLeft)
        if contents != self.contents {
            self.contents = contents
            hosted.become(contents.view(isRightToLeft: isRightToLeft))
        } else if let known = hosted.known, let node = hosted.node, node.parent === owner, node.environment.isSame(as: environment) { return known }
        return hosted.item(in: owner, environment)
    }

    func measure(_ contents: _ViewContents, _ width: CGFloat?, _ height: CGFloat?, in owner: _ViewNode, isRightToLeft: Bool) -> _ContentsSize {
        var width = width
        if case .writing(let writing) = contents, writing.breakMode == .byClipping, writing.lines == 1 { width = nil }
        let dimensions = item(contents, in: owner, isRightToLeft: isRightToLeft).dimensions(ProposedViewSize(width: width, height: height))
        return _ContentsSize(size: dimensions.size, firstBaseline: dimensions[explicit: .firstTextBaseline], lastBaseline: dimensions[explicit: .lastTextBaseline])
    }
    func render(_ contents: _ViewContents, _ place: CGRect, in owner: _ViewNode, isRightToLeft: Bool, _ pass: inout RenderPass, clipID: @autoclosure () -> UInt32) {
        let item = item(contents, in: owner, isRightToLeft: isRightToLeft)
        guard case .writing(let writing) = contents else { return item.render(place, ProposedViewSize(place.size), &pass) }
        // A line that is cut off by the edge is written in full, and only the edge ends it.
        let isClipped = writing.breakMode == .byClipping && writing.lines == 1
        let proposal = isClipped ? ProposedViewSize.unspecified : ProposedViewSize(place.size), dimensions = item.dimensions(proposal)
        let share: CGFloat = switch writing.alignment {
        case .left: 0
        case .center: 0.5
        case .right: 1
        case .natural, .justified: isRightToLeft ? 1 : 0
        }
        var box = CGRect(x: place.minX + (place.width - dimensions.width) * share, y: place.minY + (place.height - dimensions.height) / 2, width: dimensions.width, height: dimensions.height)
        if writing.isInParagraphs { (box.origin.x, box.size.width) = (place.minX, place.width) }
        if writing.leastScale < 1, writing.lines == 1, let baseline = dimensions[explicit: .firstTextBaseline] {
            // It is laid out once more as if there were room, to know where the letters would have stood.
            let whole = item.dimensions(.unspecified)
            if dimensions.height < whole.height - 0.01, let before = whole[explicit: .firstTextBaseline] {
                switch writing.adjustment {
                case .alignBaselines: box.origin.y = place.midY - whole.height / 2 + before - baseline
                case .none: box.origin.y = place.midY - whole.height / 2
                case .alignCenters: break
                }
            }
        }
        guard isClipped, dimensions.width > place.width + 0.5 else { return item.render(box, proposal, &pass) }
        pass.add(clipID(), "view", place, ["slowClipping": .bool(true), "touchEnabled": .bool(false)]) { item.render(box.offsetBy(dx: -place.minX, dy: -place.minY), proposal, &$0) }
    }
}

extension _ViewContents {
    func view(isRightToLeft: Bool) -> AnyView {
        switch self {
        case .writing(let writing): AnyView(writing.view(isRightToLeft: isRightToLeft))
        case .picture(let showing): AnyView(showing.view)
        case .typing(let typing): AnyView(TypingView(typing: typing))
        case .reading(let text, _, let scrolls, let alignment): AnyView(ReadingView(text: _Writing(text: text, alignment: alignment, breakMode: .byWordWrapping, lines: 0).view(isRightToLeft: isRightToLeft), scrolls: scrolls))
        }
    }
}

// MARK: Typing

private struct ReadingView<Page: View>: View {
    let text: Page, scrolls: Bool
    @Environment(\.multilineTextAlignment) private var alignment
    var body: some View {
        let page = text.frame(maxWidth: .infinity, alignment: alignment == .center ? .top : alignment == .trailing ? .topTrailing : .topLeading)
        if scrolls { ScrollView { page } } else { page }
    }
}
/// The field of a `UITextField` or a `UITextView`, which says what it holds and hears what is typed.
private struct TypingView: View {
    let typing: _Typing
    @FocusState private var isFocused: Bool
    /// Where the caret is, as the user put it.
    @State private var place: TextSelection?
    var body: some View {
        let owner = typing.owner, text = typing.text
        let selected = Binding<TextSelection?> {
            typing.selection.map { TextSelection($0.location, $0.location + $0.length, in: text) } ?? place
        } set: { new in
            place = new
            if let range = new?.range(in: text) { owner?._selected(NSRange(location: Int(range[0]), length: Int(range[1] - range[0]))) }
        }
        TypedText(kind: typing.kind == .page ? .page : typing.kind == .secret ? .secret : .line, placeholder: typing.placeholder, name: typing.placeholder, value: text,
                  type: { owner?._typed(typing.capitals == .allCharacters ? $0.uppercased() : $0) }, selected: selected.wrappedValue, select: { selected.wrappedValue = $0 }, submit: { owner?._returned() })
            .font(Font(typing.font)).foregroundStyle(Color(uiColor: typing.color)).tint(Color(uiColor: typing.tint)).disabled(!typing.isEnabled).modifier(typing.traits)
            .focused($isFocused).onChange(of: typing.isFocused, initial: true) { if isFocused != typing.isFocused { isFocused = typing.isFocused } }
            .onChange(of: isFocused) {
                owner?._focused(isFocused)
                // The app may have refused.
                if let typing = (owner as? UIView).flatMap({ ($0 as? UITextField)?._typing ?? ($0 as? UITextView)?._typing }), typing.isFocused != isFocused { isFocused = typing.isFocused }
            }
            .frame(maxHeight: .infinity)
    }
}
struct TypingTraits: ViewModifier {
    let typing: _Typing
    func body(content: Content) -> some View {
        content.keyboardType(typing.keyboard).textContentType(typing.content).autocapitalization(typing.capitals).autocorrectionDisabled(!typing.corrects).submitLabel(label)
    }
    private var label: SubmitLabel {
        switch typing.returns {
        case .default, .emergencyCall: .return
        case .go: .go
        case .google, .yahoo, .search: .search
        case .join: .join
        case .next: .next
        case .route: .route
        case .send: .send
        case .done: .done
        case .continue: .continue
        }
    }
}
extension _Typing { var traits: TypingTraits { TypingTraits(typing: self) } }

// MARK: Writing

extension _Writing {
    private var styles: [NSParagraphStyle] {
        var all: [NSParagraphStyle] = []
        text.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: text.length), options: []) { value, _, _ in if let value = value as? NSParagraphStyle { all.append(value) } }
        return all
    }
    /// Whether its lines are told where to stand by more than one alignment and one way to end.
    var isInParagraphs: Bool {
        guard let first = styles.first else { return false }
        var plain = NSParagraphStyle._Values()
        (plain.alignment, plain.lineBreakMode) = (first.alignment, first.lineBreakMode)
        return first.alignment == .justified || first.lineBreakMode == .byCharWrapping || styles.contains { $0._values != plain }
    }

    func view(isRightToLeft: Bool) -> some View {
        var text = text(isRightToLeft: isRightToLeft, nil), shade: Text?
        if let shadow { shade = self.text(isRightToLeft: isRightToLeft, Color(uiColor: shadow.color)) }
        if self.text.length == 0 { text = Text(verbatim: "") }
        return text.background(alignment: .topLeading) {
            if let shade, let shadow { shade.offset(x: shadow.offset.width, y: shadow.offset.height).accessibilityHidden(true) }
        }.opacity(isEnabled ? 1 : 0.5)
    }
    /// In its own colors, or all of it in one.
    private func text(isRightToLeft: Bool, _ color: Color?) -> Text {
        var parts: [Text] = []
        let isInParagraphs = isInParagraphs
        text.enumerateAttributes(in: NSRange(location: 0, length: text.length), options: []) { said, range, _ in
            var part = Text(verbatim: text.attributedSubstring(from: range).string)
            part.style = TextRunStyle(said, isRightToLeft: isRightToLeft, isInParagraphs: isInParagraphs, growsWithUser: growsWithUser)
            if let color { (part.style.foreground, part.style.background) = (AnyShapeStyle(color), nil) }
            parts.append(part)
        }
        return parts.count == 1 ? parts[0] : Text(.joined(parts))
    }
}
extension TextRunStyle {
    init(_ said: [NSAttributedString.Key: Any], isRightToLeft: Bool, isInParagraphs: Bool, growsWithUser: Bool) {
        self.init()
        func number(_ name: NSAttributedString.Key) -> CGFloat? {
            switch said[name] {
            case let number as CGFloat: number
            case let number as Double: CGFloat(number)
            case let number as Float: CGFloat(number)
            case let number as Int: CGFloat(number)
            case let number as NSNumber: CGFloat(number.doubleValue)
            default: nil
            }
        }
        func line(_ name: NSAttributedString.Key, _ color: NSAttributedString.Key) -> Text.LineStyle?? {
            guard let style = (said[name] as? NSUnderlineStyle)?.rawValue ?? number(name).map({ Int($0) }), style & 0xF != 0 else { return nil }
            let pattern: Text.LineStyle.Pattern = switch style & 0x700 { case 0x100: .dot; case 0x200: .dash; case 0x300: .dashDot; case 0x400: .dashDotDot; default: .solid }
            return .some(Text.LineStyle(pattern: pattern, color: (said[color] as? UIColor).map { Color(uiColor: $0) }))
        }
        if let font = said[.font] as? UIFont {
            if growsWithUser, let style = font._textStyle.flatMap(Font.TextStyle.init) { self.font = .system(style, weight: Font.Weight(font._weight)) } else { self.font = Font(font) }
        }
        var color = (said[.foregroundColor] as? UIColor).map { Color(uiColor: $0) }
        (underline, strikethrough) = (line(.underlineStyle, .underlineColor), line(.strikethroughStyle, .strikethroughColor))
        // A link in a label looks like one, and does nothing.
        if said[.link] != nil { (color, underline) = (.accentColor, underline ?? .some(.single)) }
        foreground = color.map { AnyShapeStyle($0) }
        background = (said[.backgroundColor] as? UIColor).map { Color(uiColor: $0) }
        (kerning, tracking, baselineOffset) = (number(.kern), number(.tracking), number(.baselineOffset))
        if isInParagraphs { paragraph = TextParagraph((said[.paragraphStyle] as? NSParagraphStyle)?._values ?? .init(), isRightToLeft: isRightToLeft) }
    }
}
extension TextParagraph {
    init(_ style: NSParagraphStyle._Values, isRightToLeft: Bool) {
        self.init()
        self.isRightToLeft = switch style.baseWritingDirection { case .natural: isRightToLeft; case .leftToRight: false; case .rightToLeft: true }
        alignment = switch style.alignment { case .left: .left; case .center: .center; case .right: .right; case .justified: .justified; case .natural: self.isRightToLeft ? .right : .left }
        breaksWords = style.lineBreakMode == .byCharWrapping
        (lineSpacing, spacingBefore, spacingAfter) = (style.lineSpacing, style.paragraphSpacingBefore, style.paragraphSpacing)
        (firstIndent, indent, end) = (style.firstLineHeadIndent, style.headIndent, style.tailIndent)
        (leastHeight, mostHeight, heightFactor) = (style.minimumLineHeight, style.maximumLineHeight, style.lineHeightMultiple)
    }
}
extension Font.TextStyle {
    init?(_ style: UIFont.TextStyle) {
        let known: [UIFont.TextStyle: Font.TextStyle] = [
            .largeTitle: .largeTitle, .title1: .title, .title2: .title2, .title3: .title3, .headline: .headline, .subheadline: .subheadline, .body: .body, .callout: .callout,
            .footnote: .footnote, .caption1: .caption, .caption2: .caption2,
        ]
        guard let style = known[style] else { return nil }
        self = style
    }
}

// MARK: A picture

extension _Showing {
    @ViewBuilder var view: some View {
        let image = configured, picture = Image(uiImage: image)
        switch mode {
        case .scaleToFill, .redraw: filling(picture, image)
        case .scaleAspectFit: picture.resizable().aspectRatio(contentMode: .fit).frame(maxWidth: .infinity, maxHeight: .infinity)
        case .scaleAspectFill: Color.clear.overlay { picture.resizable().aspectRatio(contentMode: .fill) }
        case .center: standing(picture, .center)
        case .top: standing(picture, .top)
        case .bottom: standing(picture, .bottom)
        case .left: standing(picture, .leading)
        case .right: standing(picture, .trailing)
        case .topLeft: standing(picture, .topLeading)
        case .topRight: standing(picture, .topTrailing)
        case .bottomLeft: standing(picture, .bottomLeading)
        case .bottomRight: standing(picture, .bottomTrailing)
        }
    }
    private func filling(_ picture: Image, _ image: UIImage) -> Image {
        guard image._isResizable else { return picture.resizable() }
        let caps = image.capInsets
        return picture.resizable(capInsets: EdgeInsets(top: caps.top, leading: caps.left, bottom: caps.bottom, trailing: caps.right), resizingMode: image.resizingMode == .tile ? .tile : .stretch)
    }
    private func standing(_ picture: Image, _ alignment: Alignment) -> some View { Color.clear.overlay(alignment: alignment) { picture.fixedSize() } }
}
