import Foundation

#if !canImport(Darwin)
/// What can be taken back, and what of that can be done again. The changes of one event are one step.
open class UndoManager: NSObject {
    private struct Change {
        weak var target: AnyObject?
        let perform: () -> Void
    }
    private struct Group {
        var changes: [Change] = []
        var name = ""
    }
    private var undone: [Group] = [], done: [Group] = [], open: [Group] = []
    private var isOpenForEvent = false
    private var disabled = 0

    open private(set) var isUndoing = false
    open private(set) var isRedoing = false
    /// How many steps are kept, or 0 for any number.
    open var levelsOfUndo = 0 { didSet { trim() } }
    open var groupsByEvent = true
    open var groupingLevel: Int { open.count }
    open var isUndoRegistrationEnabled: Bool { disabled == 0 }
    open func disableUndoRegistration() { disabled += 1 }
    open func enableUndoRegistration() {
        precondition(disabled > 0, "enableUndoRegistration() without disableUndoRegistration() before it")
        disabled -= 1
    }
    open var canUndo: Bool { !done.isEmpty || open.contains { !$0.changes.isEmpty } }
    open var canRedo: Bool { !undone.isEmpty }
    open var undoCount: Int { done.count }
    open var redoCount: Int { undone.count }

    open func beginUndoGrouping() { open.append(Group()) }
    open func endUndoGrouping() {
        guard let group = open.popLast() else { preconditionFailure("endUndoGrouping() without beginUndoGrouping() before it") }
        if !open.isEmpty {
            open[open.count - 1].changes += group.changes
            if !group.name.isEmpty { open[open.count - 1].name = group.name }
        } else if !group.changes.isEmpty {
            // What takes a step back registers how to do it again.
            if isUndoing { undone.append(group) } else { done.append(group); trim() }
        }
        post(.NSUndoManagerDidCloseUndoGroup)
    }
    /// Foundation has only notifications by type on a web page: nobody can hear one by its name there.
    private func post(_ name: NSNotification.Name) {
        #if !os(WASI)
        NotificationCenter.default.post(name: name, object: self)
        #endif
    }
    /// The event is over whose changes are one step.
    func endEvent() {
        guard isOpenForEvent else { return }
        isOpenForEvent = false
        while !open.isEmpty { endUndoGrouping() }
    }
    private func trim() { if levelsOfUndo > 0, done.count > levelsOfUndo { done.removeFirst(done.count - levelsOfUndo) } }

    open func registerUndo<TargetType: AnyObject>(withTarget target: TargetType, handler: @escaping (TargetType) -> Void) {
        guard isUndoRegistrationEnabled else { return }
        if open.isEmpty {
            precondition(groupsByEvent, "registerUndo needs beginUndoGrouping() where groupsByEvent is off")
            isOpenForEvent = true
            beginUndoGrouping()
        }
        open[open.count - 1].changes.append(Change(target: target) { [weak target] in if let target { handler(target) } })
        // A change of its own ends what could have been done again.
        if !isUndoing, !isRedoing { undone = [] }
    }
    open func setActionName(_ actionName: String) {
        if !open.isEmpty { open[open.count - 1].name = actionName } else if !done.isEmpty { done[done.count - 1].name = actionName }
    }
    open var undoActionName: String { canUndo ? open.last { !$0.changes.isEmpty }?.name ?? done.last?.name ?? "" : "" }
    open var redoActionName: String { undone.last?.name ?? "" }

    open func undo() {
        endEvent()
        guard let group = done.popLast() else { return }
        run(group, \.isUndoing, .NSUndoManagerWillUndoChange, .NSUndoManagerDidUndoChange)
    }
    open func redo() {
        endEvent()
        guard let group = undone.popLast() else { return }
        run(group, \.isRedoing, .NSUndoManagerWillRedoChange, .NSUndoManagerDidRedoChange)
    }
    private func run(_ group: Group, _ way: ReferenceWritableKeyPath<UndoManager, Bool>, _ before: NSNotification.Name, _ after: NSNotification.Name) {
        post(before)
        self[keyPath: way] = true
        beginUndoGrouping()
        for change in group.changes.reversed() { change.perform() }
        // The step keeps its name on the other side.
        if open[open.count - 1].name.isEmpty { setActionName(group.name) }
        endUndoGrouping()
        self[keyPath: way] = false
        post(after)
    }
    /// Groups that are open stay open, with nothing in them: whoever began one is still to end it.
    open func removeAllActions() { (done, undone, open, disabled) = ([], [], open.map { _ in Group() }, 0) }
    open func removeAllActions(withTarget target: Any) {
        let target = target as AnyObject
        func without(_ groups: [Group]) -> [Group] {
            groups.map { group in Group(changes: group.changes.filter { $0.target != nil && $0.target !== target }, name: group.name) }
        }
        (done, undone, open) = (without(done).filter { !$0.changes.isEmpty }, without(undone).filter { !$0.changes.isEmpty }, without(open))
    }
}
extension NSNotification.Name {
    public static let NSUndoManagerDidCloseUndoGroup = NSNotification.Name("NSUndoManagerDidCloseUndoGroupNotification")
    public static let NSUndoManagerWillUndoChange = NSNotification.Name("NSUndoManagerWillUndoChangeNotification")
    public static let NSUndoManagerDidUndoChange = NSNotification.Name("NSUndoManagerDidUndoChangeNotification")
    public static let NSUndoManagerWillRedoChange = NSNotification.Name("NSUndoManagerWillRedoChangeNotification")
    public static let NSUndoManagerDidRedoChange = NSNotification.Name("NSUndoManagerDidRedoChangeNotification")
}
#endif

private enum UndoManagerKey: EnvironmentKey { static var defaultValue: UndoManager? { nil } }
extension EnvironmentValues {
    /// The window's. The changes that a view registers while it handles one event are taken back together.
    public internal(set) var undoManager: UndoManager? { get { self[UndoManagerKey.self] } set { self[UndoManagerKey.self] = newValue } }
}
