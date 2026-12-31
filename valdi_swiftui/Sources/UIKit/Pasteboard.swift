import CoreGraphics
import CoreTransferable
import Foundation
import HostServices
#if os(WASI)
import RunLoops
#endif

/// What was copied, for this app and others.
///
/// A page may not look at what others copied unless the user pastes it. So the general one has what the app put there, for as long as nothing else can have taken
/// its place, and what the user pasted into the page, by the keys or with a `PasteButton`. Otherwise it is empty, as where the user does not allow an app to paste.
open class UIPasteboard: NSObject, @unchecked Sendable {
    public struct Name: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public init(_ rawValue: String) { self.rawValue = rawValue }
        public static let general = Name("com.apple.UIKit.pboard.general")
    }
    public static let general = UIPasteboard(.general)
    /// Those of the app's own, which no other app sees.
    nonisolated(unsafe) private static var own: [Name: UIPasteboard] = [:]
    public let name: Name
    open var changeCount: Int { keeper.changes }
    private var changes = 0
    private var contents: [[String: Any]] = []
    private var listening: HostCall?
    /// Until when they are there, for those that the app gave a date.
    private var expiry: Task<Void, Never>?
    private init(_ name: Name) {
        self.name = name
        super.init()
        if name == .general { _listen() }
    }
    public convenience init?(name pasteboardName: Name, create: Bool) {
        // An initializer cannot return one that is there; it shares what that has.
        guard pasteboardName != .general, create || Self.own[pasteboardName] != nil else { return nil }
        self.init(pasteboardName)
        shared = Self.own[pasteboardName] ?? self
        if Self.own[pasteboardName] == nil { Self.own[pasteboardName] = self }
    }
    /// The one of the same name that came first and has the contents.
    private weak var shared: UIPasteboard?
    private var keeper: UIPasteboard { shared ?? self }
    open class func withUniqueName() -> UIPasteboard { UIPasteboard(name: Name(UUID().uuidString), create: true)! }
    open class func remove(withName pasteboardName: Name) {
        guard let removed = own.removeValue(forKey: pasteboardName) else { return }
        NotificationCenter.default.post(name: removedNotification, object: removed)
        removed.contents = []
    }
    public static let changedNotification = NSNotification.Name("UIPasteboardChangedNotification"), removedNotification = NSNotification.Name("UIPasteboardRemovedNotification")
    public static let changedTypesAddedUserInfoKey = "UIPasteboardChangedTypesAddedKey", changedTypesRemovedUserInfoKey = "UIPasteboardChangedTypesRemovedKey"

    // MARK: Items

    /// Each in the forms that it has, by the identifiers of their types.
    open var items: [[String: Any]] {
        get { keeper.contents }
        set {
            keeper.become(newValue)
            keeper.give()
        }
    }
    public struct OptionsKey: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let expirationDate = Self(rawValue: "UIPasteboardOptionExpirationDate"), localOnly = Self(rawValue: "UIPasteboardOptionLocalOnly")
    }
    /// What may not go to other devices stays in the app: a page cannot ask the system to keep it on this one. At its date everything is taken back, from the system too as
    /// long as the user did not leave the page; after that a page cannot know whose the contents are.
    open func setItems(_ items: [[String: Any]], options: [OptionsKey: Any] = [:]) {
        let isLocal = options[.localOnly] as? Bool ?? (options[.localOnly] as? NSNumber)?.boolValue ?? false
        keeper.set(items, isLocal, (options[.expirationDate] as? Date) ?? (options[.expirationDate] as? NSDate).map { $0 as Date })
    }
    private func set(_ items: [[String: Any]], _ isLocal: Bool, _ expirationDate: Date?) {
        become(items)
        if !isLocal { give() } else if name == .general { print("UIPasteboard: what was copied for this device alone is only to be pasted in this app, since a browser cannot tell that to the system") }
        guard let expirationDate else { return }
        let change = changes
        expiry = Task { @MainActor [weak self] in
            // In steps: a clock may be set, and a computer may sleep.
            while expirationDate.timeIntervalSinceNow > 0 {
                try? await Task.sleep(for: .seconds(min(expirationDate.timeIntervalSinceNow, 30)))
                if Task.isCancelled || self == nil { return }
            }
            guard let self, changes == change else { return }
            become([])
            if !isLocal { give() }
        }
    }
    open func addItems(_ items: [[String: Any]]) { self.items += items }
    open var numberOfItems: Int { items.count }
    open var types: [String] { items.first.map { Array($0.keys).sorted() } ?? [] }
    open func types(forItemSet itemSet: IndexSet?) -> [[String]]? { chosen(itemSet)?.map { Array($0.keys).sorted() } }
    open func contains(pasteboardTypes: [String]) -> Bool { contains(pasteboardTypes: pasteboardTypes, inItemSet: items.isEmpty ? nil : [0]) }
    open func contains(pasteboardTypes: [String], inItemSet itemSet: IndexSet?) -> Bool { chosen(itemSet)?.contains { item in pasteboardTypes.contains { item[$0] != nil } } ?? false }
    open func itemSet(withPasteboardTypes pasteboardTypes: [String]) -> IndexSet? { IndexSet(items.indices.filter { index in pasteboardTypes.contains { items[index][$0] != nil } }) }
    private func chosen(_ set: IndexSet?) -> [[String: Any]]? {
        let items = items
        guard let set else { return items }
        return set.allSatisfy(items.indices.contains) ? set.map { items[$0] } : nil
    }
    open func value(forPasteboardType pasteboardType: String) -> Any? { items.first?[pasteboardType] }
    open func values(forPasteboardType pasteboardType: String, inItemSet itemSet: IndexSet?) -> [Any]? { chosen(itemSet)?.compactMap { $0[pasteboardType] } }
    open func setValue(_ value: Any, forPasteboardType pasteboardType: String) { items = [[pasteboardType: value]] }
    open func data(forPasteboardType pasteboardType: String) -> Data? { items.first?[pasteboardType].flatMap(Self.data) }
    open func data(forPasteboardType pasteboardType: String, inItemSet itemSet: IndexSet?) -> [Data]? { chosen(itemSet)?.compactMap { $0[pasteboardType].flatMap(Self.data) } }
    open func setData(_ data: Data, forPasteboardType pasteboardType: String) { items = [[pasteboardType: data]] }
    private static func data(_ value: Any) -> Data? {
        switch value { case let data as Data: data; case let text as String: Data(text.utf8); case let url as URL: Data(url.absoluteString.utf8); case let image as UIImage: image.pngData(); default: nil }
    }

    // MARK: Texts, links, pictures and colors

    private static let colorType = "com.apple.uikit.color"
    /// What an item is as one of a type of Swift, whichever form says so.
    private func all<T>(_ type: UTType, _ make: (Any) -> T?) -> [T] {
        items.compactMap { item in
            for form in item.keys.sorted() where UTType(form)?.conforms(to: type) == true { if let made = item[form].flatMap(make) { return made } }
            return nil
        }
    }
    open var strings: [String]? {
        get { some(all(.text) { $0 as? String ?? ($0 as? Data).map { String(decoding: $0, as: UTF8.self) } }) }
        set { items = (newValue ?? []).map { [UTType.utf8PlainText.identifier: $0] } }
    }
    open var urls: [URL]? {
        get { some(all(.url) { $0 as? URL ?? ($0 as? Data).flatMap { URL(string: String(decoding: $0, as: UTF8.self)) } }) }
        set { items = (newValue ?? []).map { [UTType.url.identifier: $0] } }
    }
    open var images: [UIImage]? {
        get { some(all(.image) { $0 as? UIImage ?? ($0 as? Data).flatMap { UIImage(data: $0) } }) }
        set { items = (newValue ?? []).map { [UTType.png.identifier: $0] } }
    }
    open var colors: [UIColor]? {
        get { some(items.compactMap { $0[Self.colorType] as? UIColor }) }
        set { items = (newValue ?? []).map { [Self.colorType: $0] } }
    }
    private func some<T>(_ found: [T]) -> [T]? { found.isEmpty ? nil : found }
    open var string: String? { get { strings?.first } set { strings = newValue.map { [$0] } } }
    open var url: URL? { get { urls?.first } set { urls = newValue.map { [$0] } } }
    open var image: UIImage? { get { images?.first } set { images = newValue.map { [$0] } } }
    open var color: UIColor? { get { colors?.first } set { colors = newValue.map { [$0] } } }
    /// Of what is known: another app may have copied some that the user did not paste.
    open var hasStrings: Bool { strings != nil }
    open var hasURLs: Bool { urls != nil }
    open var hasImages: Bool { images != nil }
    open var hasColors: Bool { colors != nil }

    #if !canImport(Darwin)
    open var itemProviders: [NSItemProvider] { items.map(Self.provider) }
    /// Objects that have their forms at once.
    open func setObjects(_ objects: [any NSItemProviderWriting]) { setObjects(objects, localOnly: false, expirationDate: nil) }
    open func setObjects(_ objects: [any NSItemProviderWriting], localOnly: Bool, expirationDate: Date?) {
        keeper.set(objects.map { object in
            switch object {
            case let text as NSString: return [UTType.utf8PlainText.identifier: text as String]
            case let url as NSURL: return [UTType.url.identifier: url as URL]
            case let image as UIImage: return [UTType.png.identifier: image]
            default:
                let forms = Forms()
                for type in object.writableTypeIdentifiersForItemProvider { _ = object.loadData(withTypeIdentifier: type) { data, _ in if let data { forms.found[type] = data } } }
                return forms.found
            }
        }, localOnly, expirationDate)
    }
    /// The same for the types of Swift that stand for a class: `String`, `URL`.
    public func setObjects<T: _ObjectiveCBridgeable>(_ objects: [T]) where T._ObjectiveCType: NSItemProviderWriting { setObjects(objects, localOnly: false, expirationDate: nil) }
    public func setObjects<T: _ObjectiveCBridgeable>(_ objects: [T], localOnly: Bool, expirationDate: Date?) where T._ObjectiveCType: NSItemProviderWriting {
        setObjects(objects.map { $0._bridgeToObjectiveC() }, localOnly: localOnly, expirationDate: expirationDate)
    }
    /// They are there once all of their forms were loaded.
    open func setItemProviders(_ itemProviders: [NSItemProvider], localOnly: Bool, expirationDate: Date?) {
        Task { @MainActor in
            var items: [[String: Any]] = []
            for provider in itemProviders {
                var item: [String: Any] = [:]
                for type in provider.registeredContentTypes { if let data = try? await provider._data(type) { item[type.identifier] = data } }
                items.append(item)
            }
            keeper.set(items, localOnly, expirationDate)
        }
    }
    private final class Forms: @unchecked Sendable { var found: [String: Any] = [:] }
    private static func provider(_ item: [String: Any]) -> NSItemProvider {
        let provider = NSItemProvider()
        for (type, value) in item.sorted(by: { $0.key < $1.key }) {
            switch value {
            case let text as String where type == UTType.utf8PlainText.identifier: provider.registerObject(text as NSString, visibility: .all)
            case let url as URL where type == UTType.url.identifier: provider.registerObject(url as NSURL, visibility: .all)
            case let image as UIImage: provider.registerObject(image, visibility: .all)
            default:
                guard let data = data(value) else { continue }
                provider.registerDataRepresentation(forTypeIdentifier: type, visibility: .all) { $0(data, nil); return nil }
            }
        }
        return provider
    }

    /// What there is in one of the types, which the browser may ask the user for, or show them a button to allow. None if they say no.
    @MainActor public func _paste(_ types: [UTType]) async -> [NSItemProvider] {
        func isWanted(_ type: UTType) -> Bool { types.contains { type.conforms(to: $0) } }
        // What the app itself copied is still there, in all of its forms.
        if items.isEmpty {
            // A browser has no more kinds than these for everybody, and a link among the texts.
            let kinds: [(UTType, String)] = [(.png, "image/png"), (.html, "text/html"), (.utf8PlainText, "text/plain")]
            let wanted = kinds.filter { isWanted($0.0) || $0.0 == .utf8PlainText && isWanted(.url) }
            guard !wanted.isEmpty else { return [] }
            struct Form: Decodable { let item: Int, type: String }
            var read: [Int: [String: Any]] = [:]
            _ = try? await HostServices.ask("clipboard.read", ["types": wanted.map(\.1)]) { answer in
                guard let form = try? answer.read(Form.self), let kind = kinds.first(where: { $0.1 == form.type }) else { return }
                if form.type == "text/plain" { read[form.item, default: [:]].merge(Self.forms(String(decoding: answer.content, as: UTF8.self))) { $1 } } else { read[form.item, default: [:]][kind.0.identifier] = answer.content }
            }
            if !read.isEmpty { become(read.sorted { $0.key < $1.key }.map(\.value)) }
        }
        return items.filter { $0.keys.contains { isWanted(UTType(importedAs: $0)) } }.map(Self.provider)
    }
    #endif
    /// A text of another app; one that is nothing but a link is that as well.
    private static func forms(_ text: String) -> [String: Any] {
        var forms: [String: Any] = [UTType.utf8PlainText.identifier: text]
        if !text.contains(where: \.isWhitespace), let url = URL(string: text), url.scheme != nil, url.host != nil { forms[UTType.url.identifier] = url }
        return forms
    }

    // MARK: The host

    private func become(_ new: [[String: Any]]) {
        let (old, now) = (Set(contents.flatMap(\.keys)), Set(new.flatMap(\.keys)))
        contents = new
        changes += 1
        expiry?.cancel()
        expiry = nil
        NotificationCenter.default.post(name: Self.changedNotification, object: self, userInfo: [Self.changedTypesAddedUserInfoKey: now.subtracting(old).sorted(), Self.changedTypesRemovedUserInfoKey: old.subtracting(now).sorted()])
    }
    /// Gives the system what others can read of it: the texts and links, line by line, and the first picture.
    private func give() {
        guard name == .general else { return }
        let lines = contents.compactMap { item -> String? in
            let text = item.keys.sorted().lazy.filter { UTType($0)?.conforms(to: .text) == true }.compactMap { item[$0].flatMap(Self.data) }.first
            return (text ?? (item[UTType.url.identifier].flatMap(Self.data))).map { String(decoding: $0, as: UTF8.self) }
        }
        let picture = images?.first?.pngData(), text = lines.joined(separator: "\n")
        onMain {
            // A browser that does not let the page do it, as it may without a touch before, leaves what was there.
            HostServices.call("clipboard.write", ["text": text], content: picture ?? Data()) { [weak self] in if case .failure = $0 { self?.wasLeft() } }
        }
    }
    private func wasLeft() { if !contents.isEmpty { become([]) } }
    /// Hears when something else may be there, and what the user pastes.
    func _listen() {
        onMain { [self] in
            listening = HostServices.call("clipboard.changes") { [weak self] event in
                guard let self, case .came(let answer) = event else { return }
                if let text = try? answer.read(String.self) { become([Self.forms(text)]) } else { wasLeft() }
            }
        }
    }
}
