import Foundation

public struct AccessibilityTraits: SetAlgebra, Sendable {
    fileprivate var bits: UInt64
    fileprivate init(bit: UInt64) { bits = 1 << bit }
    public init() { bits = 0 }
    public static let isButton = AccessibilityTraits(bit: 0), isHeader = AccessibilityTraits(bit: 1), isSelected = AccessibilityTraits(bit: 2)
    public static let isLink = AccessibilityTraits(bit: 3), isImage = AccessibilityTraits(bit: 4), isStaticText = AccessibilityTraits(bit: 5)
    public static let isKeyboardKey = AccessibilityTraits(bit: 6), isToggle = AccessibilityTraits(bit: 7), isTabBar = AccessibilityTraits(bit: 8)
    /// What is behind it is not read.
    public static let isModal = AccessibilityTraits(bit: 9)
    /// Its value changes all the time, so it has to be asked for whenever it is read. That is so of every value here: what a screen
    /// reader reads is brought up to date with each frame.
    public static let updatesFrequently = AccessibilityTraits(bit: 10)
    public static let isSearchField = AccessibilityTraits(bit: 11)
    /// Fingers and keys go through to it, past the screen reader: `accessibilityDirectTouch`.
    public static let allowsDirectInteraction = AccessibilityTraits(bit: 12)
    /// How things are, to be read when the app comes.
    public static let isSummaryElement = AccessibilityTraits(bit: 13)
    /// It is heard once it was pressed, for a moment or for as long as something is played or recorded: what there is to announce waits
    /// until the user goes on from it.
    public static let playsSound = AccessibilityTraits(bit: 14), startsMediaSession = AccessibilityTraits(bit: 15)
    /// Who has read it goes on to the next page: its `accessibilityScrollAction` is told so, and it is read again if there
    /// is something else in it then: after the last page the reader goes on to what follows. No page of a browser learns that a screen
    /// reader is done, so that happens when the reader goes on from it, or by the button that follows it.
    public static let causesPageTurn = AccessibilityTraits(bit: 16)

    public func contains(_ member: AccessibilityTraits) -> Bool { bits & member.bits == member.bits }
    @discardableResult public mutating func insert(_ newMember: AccessibilityTraits) -> (inserted: Bool, memberAfterInsert: AccessibilityTraits) {
        defer { bits |= newMember.bits }
        return (!contains(newMember), newMember)
    }
    @discardableResult public mutating func remove(_ member: AccessibilityTraits) -> AccessibilityTraits? {
        defer { bits &= ~member.bits }
        return bits & member.bits == 0 ? nil : intersection(member)
    }
    @discardableResult public mutating func update(with newMember: AccessibilityTraits) -> AccessibilityTraits? {
        defer { bits |= newMember.bits }
        return bits & newMember.bits == 0 ? nil : intersection(newMember)
    }
    public func union(_ other: AccessibilityTraits) -> AccessibilityTraits { changed { $0.bits |= other.bits } }
    public func intersection(_ other: AccessibilityTraits) -> AccessibilityTraits { changed { $0.bits &= other.bits } }
    public func symmetricDifference(_ other: AccessibilityTraits) -> AccessibilityTraits { changed { $0.bits ^= other.bits } }
    public mutating func formUnion(_ other: AccessibilityTraits) { bits |= other.bits }
    public mutating func formIntersection(_ other: AccessibilityTraits) { bits &= other.bits }
    public mutating func formSymmetricDifference(_ other: AccessibilityTraits) { bits ^= other.bits }
    private func changed(_ change: (inout Self) -> Void) -> Self { var copy = self; change(&copy); return copy }

    /// What the engine calls them. An element is of one kind only: of several, the last here is said.
    fileprivate static let kinds: [(AccessibilityTraits, String)] = [
        (.isStaticText, "text"), (.isImage, "image"), (.isHeader, "header"), (.isTabBar, "tab-list"), (.isModal, "dialog"),
        (.isKeyboardKey, "keyboard-key"), (.isLink, "link"), (.isButton, "button"), (.isToggle, "checkbox"),
    ]
    /// The kind of an element that has these.
    var category: String? { Self.kinds.last { contains($0.0) }?.1 }
    init(_ traits: UIAccessibilityTraits) {
        self.init()
        let same: [(UIAccessibilityTraits, AccessibilityTraits)] = [
            (.button, .isButton), (.header, .isHeader), (.selected, .isSelected), (.link, .isLink), (.image, .isImage), (.staticText, .isStaticText), (.keyboardKey, .isKeyboardKey), (.toggleButton, .isToggle),
            (.tabBar, .isTabBar), (.updatesFrequently, .updatesFrequently), (.searchField, .isSearchField), (.allowsDirectInteraction, .allowsDirectInteraction), (.summaryElement, .isSummaryElement),
            (.playsSound, .playsSound), (.startsMediaSession, .startsMediaSession),
        ]
        for (theirs, own) in same where traits.contains(theirs) { insert(own) }
    }
    /// What the page is told, where the engine has no word for it.
    var marks: SpokenDetails.Marks {
        var marks: SpokenDetails.Marks = []
        if contains(.isSearchField) { marks.insert(.searches) }
        if contains(.isSummaryElement) { marks.insert(.sumsUp) }
        if contains(.causesPageTurn) { marks.insert(.turnsPage) }
        if !isDisjoint(with: [.playsSound, .startsMediaSession]) { marks.insert(.isHeard) }
        return marks
    }
}

public struct AccessibilityChildBehavior: Hashable, Sendable {
    private let number: Int
    public static let ignore = AccessibilityChildBehavior(number: 0), contain = AccessibilityChildBehavior(number: 1), combine = AccessibilityChildBehavior(number: 2)
}

/// What is said of a view to those who do not see it. Said several times of one view, it is one modifier.
public struct AccessibilityAttachmentModifier: ViewModifier {
    enum Statement: Equatable {
        case attribute(String, AttributeValue), text(String, Text), adds(AccessibilityTraits), removes(AccessibilityTraits), hidden(Bool), group(AccessibilityChildBehavior)
        case heading(AccessibilityHeadingLevel), inputLabels([Text]), custom(AccessibilityCustomContentKey, Text?, isImportant: Bool), responds(Bool), activationPoint(ActivationPoint)
        case action(AccessibilityActionKind, Handler<() -> Void>), adjusts(Handler<(AccessibilityAdjustmentDirection) -> Void>), focus(Handler<FocusLink>), chart(ChartTable)
        case zooms(Handler<(AccessibilityZoomGestureAction) -> Void>), scrolls(Handler<(Edge) -> Void>), status(Text), dragPoint(UnitPoint, Text), dropPoint(UnitPoint, Text)
        case directTouch(AccessibilityDirectTouchOptions?), contentType(AccessibilityTextContentType), belongs(SpokenLink.Kind, SpokenGoal.Place), goal(SpokenGoal.Place), rotor(Rotor)
    }
    var statements: [Statement]
    nonisolated init(_ statement: Statement?) { statements = statement.map { [$0] } ?? [] }
}
extension AccessibilityAttachmentModifier: PrimitiveModifier, Equatable {
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { AccessibilityItem(self, inner, node) }
}
@MainActor private final class AccessibilityItem: ModifierItem<AccessibilityAttachmentModifier> {
    /// Where it was laid out last.
    private var place: WindowPlace?
    private var own: SpokenGoal.Place { .view(ObjectIdentifier(self)) }

    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let goal = graph.spokenGoal.now?.place
        for case .goal(let place) in modifier.statements where place == goal { return draw(place, frame, &pass) { describe(frame, proposal, &$0) } }
        guard goal == own else { return describe(frame, proposal, &pass) }
        draw(own, frame, &pass) { describe(frame, proposal, &$0) }
    }
    private func zoom(_ direction: AccessibilityZoomGestureAction.Direction, at point: CGPoint?) {
        guard let place, case .zooms(let action)? = modifier.statements.last(where: { if case .zooms = $0 { true } else { false } }) else { return }
        let size = place.laid.frame.size, inside = point ?? CGPoint(x: size.width / 2, y: size.height / 2)
        action.call(AccessibilityZoomGestureAction(direction: direction, location: UnitPoint(x: inside.x / max(size.width, 1), y: inside.y / max(size.height, 1)), point: place.now.coordinates.outside(inside)))
    }
    private func describe(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        var rotors: [AccessibilityAttachmentModifier.Rotor] = []
        var said: [String: AttributeValue] = [:], unsaid: [(String, AttributeValue)] = [], details = SpokenDetails()
        let isChinese = node.environment.locale.identifier.hasPrefix("zh")
        for statement in modifier.statements {
            switch statement {
            case .attribute(let name, let value): said[name] = value
            case .text(let name, let text):
                let text = ResolvedText(text, node.environment)
                said[name] = .string(text.spoken)
                if name == "accessibilityLabel" { details.speech = text.speech }
            case .adds(let traits):
                for (trait, name) in AccessibilityTraits.kinds where traits.contains(trait) { said["accessibilityCategory"] = .string(name) }
                if traits.contains(.isSelected) { said["accessibilityStateSelected"] = .bool(true) }
                details.marks.formUnion(traits.marks)
                if traits.contains(.allowsDirectInteraction) { details.directTouch = details.directTouch ?? [] }
            case .removes(let traits):
                for (trait, name) in AccessibilityTraits.kinds where traits.contains(trait) { unsaid.append(("accessibilityCategory", .string(name))) }
                if traits.contains(.isSelected) { unsaid.append(("accessibilityStateSelected", .bool(true))) }
                for (name, value) in unsaid where said[name] == value { said[name] = nil }
                details.marks.subtract(traits.marks)
                if traits.contains(.allowsDirectInteraction) { details.directTouch = nil }
            case .hidden(let isHidden):
                said["accessibilityNavigation"] = isHidden ? .string("ignored") : nil
                if !isHidden { unsaid.append(("accessibilityNavigation", .string("ignored"))) }
            case .group(let children):
                wrap(frame, proposal, &pass, ["accessibilityNavigation": .string(children == .contain ? "group" : "leaf")])
                if children == .combine { pass.elements[pass.elements.count - 1].combine() }
                return
            case .heading(let level): details.level = level.number
            case .inputLabels(let labels): details.inputLabels = labels.map { $0.spoken(in: node.environment) }
            case .custom(let key, let value, let isImportant):
                details.notes.removeAll { $0.id == key.id }
                if let value { details.notes.append(SpokenDetails.Note(id: key.id, label: key.label.spoken(in: node.environment), value: value.spoken(in: node.environment), isImportant: isImportant)) }
            case .responds(let responds): details.responds = responds
            case .activationPoint(let point): details.point = point.place(in: frame.size)
            case .action(let kind, let action):
                switch kind.kind {
                case .default: details.activate = action.call
                case .escape: details.escape = action.call
                case .magicTap: details.actions.append((node.environment.locale.word("主要操作", "Main Action"), action.call))
                case .named(let name): details.actions.append((name.spoken(in: node.environment), action.call))
                }
            case .adjusts(let action): details.adjust = action.call
            case .focus(let link): details.focus.append(link.call)
            case .zooms:
                place = pass.place(of: frame)
                details.zoom = SpokenZoom(isChinese: isChinese) { [weak self, point = details.point] in self?.zoom($0, at: point) }
            case .scrolls(let action): details.scroll = SpokenScroll(isChinese: isChinese, perform: action.call)
            case .status(let status):
                let text = ResolvedText(status, node.environment)
                details.status = (text.spoken, text.waits)
            case .dragPoint(let point, let name): details.dragPoints.take([NamedPoint(point: point, name: name.spoken(in: node.environment))])
            case .dropPoint(let point, let name): details.dropPoints.take([NamedPoint(point: point, name: name.spoken(in: node.environment))])
            case .directTouch(let options): details.directTouch = options
            case .contentType(let type): details.contentType = type
            case .belongs(let kind, let key): details.links.append(SpokenLink(kind: kind, key: key))
            case .goal: break
            case .rotor(let rotor): rotors.append(rotor)
            case .chart(let table):
                details.chart = table
                if let title = table.title, said["accessibilityLabel"] == nil { said["accessibilityLabel"] = .string(title) }
            }
        }
        if !node.environment.isEnabled { details.goOutOfUse() }
        // The names of some entries are parts of the text in here.
        defer { if !rotors.isEmpty { add(rotors, &pass) } }
        // What is said of dragging belongs to what is dragged, be that around this or in it.
        let points = (details.dragPoints, details.dropPoints)
        (details.dragPoints, details.dropPoints) = ([], [])
        defer { if !points.0.isEmpty || !points.1.isEmpty { pass.elements[pass.elements.count - 1].take(dragPoints: points.0, dropPoints: points.1) } }
        // From everything in the view, not only from the one thing in it that is a control.
        let last = pass.elements.count, escape = details.escape
        details.escape = nil
        defer { if escape != nil { pass.elements[last].details.escape = escape } }
        guard said["accessibilityCategory"] != nil else {
            // Said of a control, it is the control that says it.
            wrap(frame, proposal, &pass, [:])
            pass.elements[last].describe(said, removing: unsaid, details)
            return
        }
        wrap(frame, proposal, &pass, said)
        if !node.environment.isEnabled { pass.elements[last].attributes["accessibilityStateDisabled"] = .bool(true) }
        pass.elements[last].details.add(details)
        pass.elements[last].takeRole(isDisabled: !node.environment.isEnabled)
        // A control without a name of its own is called what is in it.
        if said["accessibilityLabel"] == nil, let name = pass.elements[last].controlName { pass.elements[last].attributes["accessibilityLabel"] = .string(name) }
        // What is in a control is read as the control, so what the app calls that is what it calls this.
        if let identifier = pass.elements[last].takeInnerIdentifier(), said["accessibilityId"] == nil { pass.elements[last].attributes["accessibilityId"] = identifier }
    }
    private func add(_ rotors: [AccessibilityAttachmentModifier.Rotor], _ pass: inout RenderPass) {
        let last = pass.elements.count - 1, text = pass.elements[last].spokenText ?? pass.elements[last].typedText ?? ""
        var details = SpokenDetails()
        details.groups = rotors.map { rotor in
            SpokenDetails.Group(name: rotor.name(in: node.environment), isRotor: true, actions: rotor.entries.map { entry in
                (entry.name(in: node.environment, of: text), { [weak self, own] in
                    entry.prepare()
                    guard let self else { return }
                    // Of a text with no place of its own, it is the one in here.
                    graph.spokenGoal.go(to: entry.place ?? own, entry.range(in: text), graph)
                })
            })
        }
        pass.elements[last].describe([:], details)
    }
}

// Each of these is there twice: on any view, and on one of which something was said already.
extension View {
    nonisolated func accessibility(_ attributes: [String: AttributeValue]) -> some View {
        var modifier = AccessibilityAttachmentModifier(nil)
        modifier.statements = attributes.map { .attribute($0, $1) }
        return self.modifier(modifier)
    }
    nonisolated func saying(_ statement: AccessibilityAttachmentModifier.Statement, _ isEnabled: Bool = true) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
        modifier(AccessibilityAttachmentModifier(isEnabled ? statement : nil))
    }
    nonisolated public func accessibilityLabel(_ label: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.text("accessibilityLabel", label)) }
    nonisolated public func accessibilityLabel(_ label: Text, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.text("accessibilityLabel", label), isEnabled) }
    nonisolated public func accessibilityLabel(_ labelKey: LocalizedStringKey) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityLabel(Text(labelKey)) }
    nonisolated public func accessibilityLabel(_ labelKey: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityLabel(Text(labelKey), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityLabel(_ label: LocalizedStringResource) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityLabel(Text(label)) }
    @_disfavoredOverload
    nonisolated public func accessibilityLabel(_ label: LocalizedStringResource, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityLabel(Text(label), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityLabel<S: StringProtocol>(_ label: S) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityLabel(Text(label)) }
    @_disfavoredOverload
    nonisolated public func accessibilityLabel<S: StringProtocol>(_ label: S, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityLabel(Text(label), isEnabled: isEnabled) }

    /// The name is what is read of these views, of which the one that stands for this view says what it is called already.
    nonisolated public func accessibilityLabel<V: View>(@ViewBuilder content: (PlaceholderContentView<Self>) -> V) -> some View {
        let label = content(PlaceholderContentView(view: self))
        return Named(label) { name in modifier(AccessibilityAttachmentModifier(name.map { .text("accessibilityLabel", Text(verbatim: $0)) })) }
    }

    nonisolated public func accessibilityValue(_ valueDescription: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.text("accessibilityValue", valueDescription)) }
    nonisolated public func accessibilityValue(_ valueDescription: Text, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.text("accessibilityValue", valueDescription), isEnabled) }
    nonisolated public func accessibilityValue(_ valueKey: LocalizedStringKey) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityValue(Text(valueKey)) }
    nonisolated public func accessibilityValue(_ valueKey: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityValue(Text(valueKey), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityValue(_ valueResource: LocalizedStringResource) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityValue(Text(valueResource)) }
    @_disfavoredOverload
    nonisolated public func accessibilityValue(_ valueResource: LocalizedStringResource, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityValue(Text(valueResource), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityValue<S: StringProtocol>(_ value: S) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityValue(Text(value)) }
    @_disfavoredOverload
    nonisolated public func accessibilityValue<S: StringProtocol>(_ value: S, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityValue(Text(value), isEnabled: isEnabled) }

    nonisolated public func accessibilityHint(_ hint: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.text("accessibilityHint", hint)) }
    nonisolated public func accessibilityHint(_ hint: Text, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.text("accessibilityHint", hint), isEnabled) }
    nonisolated public func accessibilityHint(_ hintKey: LocalizedStringKey) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityHint(Text(hintKey)) }
    nonisolated public func accessibilityHint(_ hintKey: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityHint(Text(hintKey), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityHint(_ hint: LocalizedStringResource) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityHint(Text(hint)) }
    @_disfavoredOverload
    nonisolated public func accessibilityHint(_ hint: LocalizedStringResource, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityHint(Text(hint), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityHint<S: StringProtocol>(_ hint: S) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityHint(Text(hint)) }
    @_disfavoredOverload
    nonisolated public func accessibilityHint<S: StringProtocol>(_ hint: S, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityHint(Text(hint), isEnabled: isEnabled) }

    nonisolated public func accessibilityIdentifier(_ identifier: String) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.attribute("accessibilityId", .string(identifier))) }
    nonisolated public func accessibilityIdentifier(_ identifier: String, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.attribute("accessibilityId", .string(identifier)), isEnabled) }
    nonisolated public func accessibilityHidden(_ hidden: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.hidden(hidden)) }
    nonisolated public func accessibilityHidden(_ hidden: Bool, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.hidden(hidden), isEnabled) }
    nonisolated public func accessibilityAddTraits(_ traits: AccessibilityTraits) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.adds(traits)) }
    nonisolated public func accessibilityRemoveTraits(_ traits: AccessibilityTraits) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.removes(traits)) }
    /// Those with a higher number are read first, among those beside each other.
    nonisolated public func accessibilitySortPriority(_ sortPriority: Double) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.attribute("accessibilityPriority", .number(sortPriority))) }

    /// Whether what is in the view is read as one, one by one, or not at all.
    nonisolated public func accessibilityElement(children: AccessibilityChildBehavior = .ignore) -> some View { saying(.group(children)) }
}

extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    nonisolated func saying(_ statement: AccessibilityAttachmentModifier.Statement, _ isEnabled: Bool = true) -> Self {
        // What is read as one is an element of its own, and more is said of that. Nobody but this module makes one.
        var copy = self
        if isEnabled { copy.modifier.statements.append(statement) }
        return copy
    }
    nonisolated public func accessibilityLabel(_ label: Text) -> ModifiedContent<Content, Modifier> { saying(.text("accessibilityLabel", label)) }
    nonisolated public func accessibilityLabel(_ label: Text, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { saying(.text("accessibilityLabel", label), isEnabled) }
    nonisolated public func accessibilityLabel(_ labelKey: LocalizedStringKey) -> ModifiedContent<Content, Modifier> { accessibilityLabel(Text(labelKey)) }
    nonisolated public func accessibilityLabel(_ labelKey: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityLabel(Text(labelKey), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityLabel(_ label: LocalizedStringResource) -> ModifiedContent<Content, Modifier> { accessibilityLabel(Text(label)) }
    @_disfavoredOverload
    nonisolated public func accessibilityLabel(_ label: LocalizedStringResource, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityLabel(Text(label), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityLabel<S: StringProtocol>(_ label: S) -> ModifiedContent<Content, Modifier> { accessibilityLabel(Text(label)) }
    @_disfavoredOverload
    nonisolated public func accessibilityLabel<S: StringProtocol>(_ label: S, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityLabel(Text(label), isEnabled: isEnabled) }

    nonisolated public func accessibilityValue(_ valueDescription: Text) -> ModifiedContent<Content, Modifier> { saying(.text("accessibilityValue", valueDescription)) }
    nonisolated public func accessibilityValue(_ valueDescription: Text, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { saying(.text("accessibilityValue", valueDescription), isEnabled) }
    nonisolated public func accessibilityValue(_ valueKey: LocalizedStringKey) -> ModifiedContent<Content, Modifier> { accessibilityValue(Text(valueKey)) }
    nonisolated public func accessibilityValue(_ valueKey: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityValue(Text(valueKey), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityValue(_ valueResource: LocalizedStringResource) -> ModifiedContent<Content, Modifier> { accessibilityValue(Text(valueResource)) }
    @_disfavoredOverload
    nonisolated public func accessibilityValue(_ valueResource: LocalizedStringResource, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityValue(Text(valueResource), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityValue<S: StringProtocol>(_ value: S) -> ModifiedContent<Content, Modifier> { accessibilityValue(Text(value)) }
    @_disfavoredOverload
    nonisolated public func accessibilityValue<S: StringProtocol>(_ value: S, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityValue(Text(value), isEnabled: isEnabled) }

    nonisolated public func accessibilityHint(_ hint: Text) -> ModifiedContent<Content, Modifier> { saying(.text("accessibilityHint", hint)) }
    nonisolated public func accessibilityHint(_ hint: Text, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { saying(.text("accessibilityHint", hint), isEnabled) }
    nonisolated public func accessibilityHint(_ hintKey: LocalizedStringKey) -> ModifiedContent<Content, Modifier> { accessibilityHint(Text(hintKey)) }
    nonisolated public func accessibilityHint(_ hintKey: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityHint(Text(hintKey), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityHint(_ hint: LocalizedStringResource) -> ModifiedContent<Content, Modifier> { accessibilityHint(Text(hint)) }
    @_disfavoredOverload
    nonisolated public func accessibilityHint(_ hint: LocalizedStringResource, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityHint(Text(hint), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityHint<S: StringProtocol>(_ hint: S) -> ModifiedContent<Content, Modifier> { accessibilityHint(Text(hint)) }
    @_disfavoredOverload
    nonisolated public func accessibilityHint<S: StringProtocol>(_ hint: S, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityHint(Text(hint), isEnabled: isEnabled) }

    nonisolated public func accessibilityIdentifier(_ identifier: String) -> ModifiedContent<Content, Modifier> { saying(.attribute("accessibilityId", .string(identifier))) }
    nonisolated public func accessibilityIdentifier(_ identifier: String, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { saying(.attribute("accessibilityId", .string(identifier)), isEnabled) }
    nonisolated public func accessibilityHidden(_ hidden: Bool) -> ModifiedContent<Content, Modifier> { saying(.hidden(hidden)) }
    nonisolated public func accessibilityHidden(_ hidden: Bool, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { saying(.hidden(hidden), isEnabled) }
    nonisolated public func accessibilityAddTraits(_ traits: AccessibilityTraits) -> ModifiedContent<Content, Modifier> { saying(.adds(traits)) }
    nonisolated public func accessibilityRemoveTraits(_ traits: AccessibilityTraits) -> ModifiedContent<Content, Modifier> { saying(.removes(traits)) }
    nonisolated public func accessibilitySortPriority(_ sortPriority: Double) -> ModifiedContent<Content, Modifier> { saying(.attribute("accessibilityPriority", .number(sortPriority))) }
}

/// A text that is read otherwise than it is written, and can still be a part of others.
extension Text {
    nonisolated public func accessibilityLabel(_ label: Text) -> Text { var copy = self; copy.label = [label]; return copy }
    nonisolated public func accessibilityLabel(_ labelKey: LocalizedStringKey) -> Text { accessibilityLabel(Text(labelKey)) }
    @_disfavoredOverload
    nonisolated public func accessibilityLabel(_ label: LocalizedStringResource) -> Text { accessibilityLabel(Text(label)) }
    @_disfavoredOverload
    nonisolated public func accessibilityLabel<S: StringProtocol>(_ label: S) -> Text { accessibilityLabel(Text(label)) }
}

// What these were called before iOS 14.
extension View {
    @available(*, deprecated, renamed: "accessibilityLabel(_:)")
    nonisolated public func accessibility(label: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityLabel(label) }
    @available(*, deprecated, renamed: "accessibilityValue(_:)")
    nonisolated public func accessibility(value: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityValue(value) }
    @available(*, deprecated, renamed: "accessibilityHint(_:)")
    nonisolated public func accessibility(hint: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityHint(hint) }
    @available(*, deprecated, renamed: "accessibilityHidden(_:)")
    nonisolated public func accessibility(hidden: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityHidden(hidden) }
    @available(*, deprecated, renamed: "accessibilityIdentifier(_:)")
    nonisolated public func accessibility(identifier: String) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityIdentifier(identifier) }
    @available(*, deprecated, renamed: "accessibilityInputLabels(_:)")
    nonisolated public func accessibility(inputLabels: [Text]) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityInputLabels(inputLabels) }
    @available(*, deprecated, renamed: "accessibilityAddTraits(_:)")
    nonisolated public func accessibility(addTraits traits: AccessibilityTraits) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityAddTraits(traits) }
    @available(*, deprecated, renamed: "accessibilityRemoveTraits(_:)")
    nonisolated public func accessibility(removeTraits traits: AccessibilityTraits) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityRemoveTraits(traits) }
    @available(*, deprecated, renamed: "accessibilitySortPriority(_:)")
    nonisolated public func accessibility(sortPriority: Double) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilitySortPriority(sortPriority) }
    @available(*, deprecated, renamed: "accessibilityActivationPoint(_:)")
    nonisolated public func accessibility(activationPoint: CGPoint) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityActivationPoint(activationPoint) }
    @available(*, deprecated, renamed: "accessibilityActivationPoint(_:)")
    nonisolated public func accessibility(activationPoint: UnitPoint) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityActivationPoint(activationPoint) }
}
extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    @available(*, deprecated, renamed: "accessibilityLabel(_:)")
    nonisolated public func accessibility(label: Text) -> ModifiedContent<Content, Modifier> { accessibilityLabel(label) }
    @available(*, deprecated, renamed: "accessibilityValue(_:)")
    nonisolated public func accessibility(value: Text) -> ModifiedContent<Content, Modifier> { accessibilityValue(value) }
    @available(*, deprecated, renamed: "accessibilityHint(_:)")
    nonisolated public func accessibility(hint: Text) -> ModifiedContent<Content, Modifier> { accessibilityHint(hint) }
    @available(*, deprecated, renamed: "accessibilityHidden(_:)")
    nonisolated public func accessibility(hidden: Bool) -> ModifiedContent<Content, Modifier> { accessibilityHidden(hidden) }
    @available(*, deprecated, renamed: "accessibilityIdentifier(_:)")
    nonisolated public func accessibility(identifier: String) -> ModifiedContent<Content, Modifier> { accessibilityIdentifier(identifier) }
    @available(*, deprecated, renamed: "accessibilityInputLabels(_:)")
    nonisolated public func accessibility(inputLabels: [Text]) -> ModifiedContent<Content, Modifier> { accessibilityInputLabels(inputLabels) }
    @available(*, deprecated, renamed: "accessibilityAddTraits(_:)")
    nonisolated public func accessibility(addTraits traits: AccessibilityTraits) -> ModifiedContent<Content, Modifier> { accessibilityAddTraits(traits) }
    @available(*, deprecated, renamed: "accessibilityRemoveTraits(_:)")
    nonisolated public func accessibility(removeTraits traits: AccessibilityTraits) -> ModifiedContent<Content, Modifier> { accessibilityRemoveTraits(traits) }
    @available(*, deprecated, renamed: "accessibilitySortPriority(_:)")
    nonisolated public func accessibility(sortPriority: Double) -> ModifiedContent<Content, Modifier> { accessibilitySortPriority(sortPriority) }
    @available(*, deprecated, renamed: "accessibilityActivationPoint(_:)")
    nonisolated public func accessibility(activationPoint: CGPoint) -> ModifiedContent<Content, Modifier> { accessibilityActivationPoint(activationPoint) }
    @available(*, deprecated, renamed: "accessibilityActivationPoint(_:)")
    nonisolated public func accessibility(activationPoint: UnitPoint) -> ModifiedContent<Content, Modifier> { accessibilityActivationPoint(activationPoint) }
}

// MARK: Children

/// Views that are read in place of what is in a view, and never seen.
private struct AccessibilityChildrenModifier: PrimitiveModifier {
    let children: any View
    /// Whether they are all that is read, and not in a container.
    let isInstead: Bool
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { AccessibilityChildrenItem(self, inner, node) }
}
@MainActor private final class AccessibilityChildrenItem: ModifierItem<AccessibilityChildrenModifier> {
    private let side = SideView()
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let area = CGRect(origin: .zero, size: frame.size), room = ProposedViewSize(frame.size), item = side.item(modifier.children, .center, node)
        pass.add(elementID("view"), "view", frame, modifier.isInstead ? [:] : ["accessibilityNavigation": .string("group")]) { inside in
            inside.add(elementID("seen"), "view", area, ["accessibilityNavigation": .string("ignored")]) { inner.render(area, proposal, &$0) }
            // The engine reads nothing of what is transparent, unless it is told to go on inside.
            inside.add(elementID("read"), "view", area, ["opacity": .number(0), "touchEnabled": .bool(false), "accessibilityNavigation": .string("passthrough")]) { unseen in
                let size = item.measure(room)
                item.render(CGRect(x: (area.width - size.width) / 2, y: (area.height - size.height) / 2, width: size.width, height: size.height), room, &unseen)
            }
        }
        // No finger gets at what is not seen: what is done to it comes to it by name.
        let last = pass.elements.count - 1
        pass.elements[last].children[1].actWithoutTouch()
        // What was said of the view is said of the container.
        guard !modifier.isInstead else { return }
        for (name, value) in pass.elements[last].children[0].takeDescription() where pass.elements[last].attributes[name] == nil { pass.elements[last].attributes[name] = value }
    }
    override func unmount() {
        super.unmount()
        side.unmount()
    }
}
extension View {
    /// The view is read as a container of these views, which nobody sees.
    nonisolated public func accessibilityChildren<V: View>(@ViewBuilder children: () -> V) -> some View { modifier(AccessibilityChildrenModifier(children: children(), isInstead: false)) }
    /// These views are read and used in place of the view, and nobody sees them.
    nonisolated public func accessibilityRepresentation<V: View>(@ViewBuilder representation: () -> V) -> some View { modifier(AccessibilityChildrenModifier(children: representation(), isInstead: true)) }
}
// What a view is for. Only a screen reader says it: where there are fingers nothing is shown beside a view.
extension View {
    nonisolated public func help(_ text: Text) -> some View { accessibilityHint(text) }
    nonisolated public func help(_ textKey: LocalizedStringKey) -> some View { help(Text(textKey)) }
    @_disfavoredOverload
    nonisolated public func help(_ textKey: LocalizedStringResource) -> some View { help(Text(textKey)) }
    @_disfavoredOverload
    nonisolated public func help<S: StringProtocol>(_ text: S) -> some View { help(Text(text)) }
}
