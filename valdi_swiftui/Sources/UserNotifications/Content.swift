@_exported import Foundation
import UniformTypeIdentifiers

/// What a notification says.
open class UNNotificationContent: NSObject, NSCopying, NSMutableCopying, @unchecked Sendable {
    fileprivate struct Fields {
        var title = "", subtitle = "", body = "", thread = "", category = "", target: String?
        var attachments: [UNNotificationAttachment] = [], userInfo: [AnyHashable: Any] = [:]
        var badge: NSNumber?, sound: UNNotificationSound?, level = UNNotificationInterruptionLevel.active, relevance = 0.0
    }
    fileprivate var fields = Fields()
    public override init() { super.init() }
    fileprivate init(_ fields: Fields) { self.fields = fields }

    open var title: String { fields.title }
    /// Stands above the body: a browser has no place of its own for it.
    open var subtitle: String { fields.subtitle }
    open var body: String { fields.body }
    /// The first picture is shown.
    open var attachments: [UNNotificationAttachment] { fields.attachments }
    open var userInfo: [AnyHashable: Any] { fields.userInfo }
    open var badge: NSNumber? { fields.badge }
    /// A notification without one comes in silence.
    open var sound: UNNotificationSound? { fields.sound }
    /// By which the app knows its notifications of one kind. A browser shows each by itself.
    open var threadIdentifier: String { fields.thread }
    open var categoryIdentifier: String { fields.category }
    open var targetContentIdentifier: String? { fields.target }
    /// A passive one comes in silence, and one that cannot wait stays until the user has seen to it, where the browser does so.
    open var interruptionLevel: UNNotificationInterruptionLevel { fields.level }
    open var relevanceScore: Double { fields.relevance }

    open func copy(with zone: NSZone? = nil) -> Any { UNNotificationContent(fields) }
    open func mutableCopy(with zone: NSZone? = nil) -> Any { UNMutableNotificationContent(fields) }
    var isEmpty: Bool { title.isEmpty && subtitle.isEmpty && body.isEmpty }
}
open class UNMutableNotificationContent: UNNotificationContent, @unchecked Sendable {
    open override var title: String { get { fields.title } set { fields.title = newValue } }
    open override var subtitle: String { get { fields.subtitle } set { fields.subtitle = newValue } }
    open override var body: String { get { fields.body } set { fields.body = newValue } }
    open override var attachments: [UNNotificationAttachment] { get { fields.attachments } set { fields.attachments = newValue } }
    open override var userInfo: [AnyHashable: Any] { get { fields.userInfo } set { fields.userInfo = newValue } }
    open override var badge: NSNumber? { get { fields.badge } set { fields.badge = newValue } }
    open override var sound: UNNotificationSound? { get { fields.sound } set { fields.sound = newValue } }
    open override var threadIdentifier: String { get { fields.thread } set { fields.thread = newValue } }
    open override var categoryIdentifier: String { get { fields.category } set { fields.category = newValue } }
    open override var targetContentIdentifier: String? { get { fields.target } set { fields.target = newValue } }
    open override var interruptionLevel: UNNotificationInterruptionLevel { get { fields.level } set { fields.level = newValue } }
    open override var relevanceScore: Double { get { fields.relevance } set { fields.relevance = newValue } }
}
public enum UNNotificationInterruptionLevel: UInt, Sendable { case passive = 0, active, timeSensitive, critical }

public struct UNNotificationSoundName: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
}
/// A browser plays the sound that its system has for notifications, which is also what is heard where a file with a sound is not to be had.
open class UNNotificationSound: NSObject, @unchecked Sendable {
    open class var `default`: UNNotificationSound { UNNotificationSound() }
    override init() { super.init() }
    public convenience init(named name: UNNotificationSoundName) {
        self.init()
        print("[UserNotifications] A browser plays its own sound for notifications, not \(name.rawValue)")
    }
}

open class UNNotificationAttachment: NSObject, @unchecked Sendable {
    public let identifier: String
    public let url: URL
    /// The identifier of the kind of file.
    public let type: String
    public init(identifier: String, url URL: URL, options: [AnyHashable: Any]? = nil) throws {
        guard URL.isFileURL, FileManager.default.isReadableFile(atPath: URL.path) else { throw UNError(.attachmentInvalidURL, "There is no file at \(URL)") }
        let hint = options?[UNNotificationAttachmentOptionsTypeHintKey] as? String
        guard let type = hint.flatMap({ UTType($0) }) ?? UTType(filenameExtension: URL.pathExtension), [UTType.image, .audio, .movie].contains(where: type.conforms) else {
            throw UNError(.attachmentUnrecognizedType, "\(URL.lastPathComponent) is no picture, sound or video")
        }
        (self.identifier, url, self.type) = (identifier.isEmpty ? UUID().uuidString : identifier, URL, type.identifier)
    }
}
public let UNNotificationAttachmentOptionsTypeHintKey = "UNNotificationAttachmentOptionsTypeHintKey"

// MARK: When

open class UNNotificationTrigger: NSObject, @unchecked Sendable {
    public let repeats: Bool
    init(repeats: Bool) { self.repeats = repeats }
    /// The first time after this one.
    func next(after date: Date) -> Date? { nil }
}
open class UNTimeIntervalNotificationTrigger: UNNotificationTrigger, @unchecked Sendable {
    public let timeInterval: TimeInterval
    public init(timeInterval: TimeInterval, repeats: Bool) {
        precondition(timeInterval > 0, "The time interval must be greater than 0")
        precondition(!repeats || timeInterval >= 60, "The time interval must be at least 60 if it repeats")
        self.timeInterval = timeInterval
        super.init(repeats: repeats)
    }
    override func next(after date: Date) -> Date? { date.addingTimeInterval(timeInterval) }
    open func nextTriggerDate() -> Date? { next(after: Date()) }
}
/// Each time that the clock and the calendar say what the components do.
open class UNCalendarNotificationTrigger: UNNotificationTrigger, @unchecked Sendable {
    public let dateComponents: DateComponents
    public init(dateMatching dateComponents: DateComponents, repeats: Bool) {
        self.dateComponents = dateComponents
        super.init(repeats: repeats)
    }
    override func next(after date: Date) -> Date? {
        var calendar = dateComponents.calendar ?? .current
        if let zone = dateComponents.timeZone { calendar.timeZone = zone }
        var wanted = dateComponents
        (wanted.calendar, wanted.timeZone) = (nil, nil)
        guard wanted != DateComponents() else { return nil }
        return calendar.nextDate(after: date, matching: wanted, matchingPolicy: .nextTime)
    }
    open func nextTriggerDate() -> Date? { next(after: Date()) }
}

// MARK: Requests and answers

open class UNNotificationRequest: NSObject, @unchecked Sendable {
    public let identifier: String
    public let content: UNNotificationContent
    public let trigger: UNNotificationTrigger?
    /// What the app does with the content afterwards is not for this one.
    public init(identifier: String, content: UNNotificationContent, trigger: UNNotificationTrigger?) {
        (self.identifier, self.content, self.trigger) = (identifier, content.copy() as! UNNotificationContent, trigger)
    }
}
open class UNNotification: NSObject, @unchecked Sendable {
    public let request: UNNotificationRequest
    public let date: Date
    init(_ request: UNNotificationRequest, _ date: Date) { (self.request, self.date) = (request, date) }
}

/// Without `foreground` the page hears of the action where it is, and does not come to the front.
public struct UNNotificationActionOptions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let authenticationRequired = Self(rawValue: 1), destructive = Self(rawValue: 2), foreground = Self(rawValue: 4)
}
/// A button of a notification, in browsers that show them.
open class UNNotificationAction: NSObject, @unchecked Sendable {
    public let identifier, title: String
    public let options: UNNotificationActionOptions
    public init(identifier: String, title: String, options: UNNotificationActionOptions = []) { (self.identifier, self.title, self.options) = (identifier, title, options) }
}
public struct UNNotificationCategoryOptions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let customDismissAction = Self(rawValue: 1), allowInCarPlay = Self(rawValue: 2), hiddenPreviewsShowTitle = Self(rawValue: 4), hiddenPreviewsShowSubtitle = Self(rawValue: 8)
}
open class UNNotificationCategory: NSObject, @unchecked Sendable {
    public let identifier: String
    public let actions: [UNNotificationAction]
    public let intentIdentifiers: [String]
    public let hiddenPreviewsBodyPlaceholder: String
    public let options: UNNotificationCategoryOptions
    public convenience init(identifier: String, actions: [UNNotificationAction], intentIdentifiers: [String], options: UNNotificationCategoryOptions = []) {
        self.init(identifier: identifier, actions: actions, intentIdentifiers: intentIdentifiers, hiddenPreviewsBodyPlaceholder: "", options: options)
    }
    public init(identifier: String, actions: [UNNotificationAction], intentIdentifiers: [String], hiddenPreviewsBodyPlaceholder: String, options: UNNotificationCategoryOptions = []) {
        (self.identifier, self.actions, self.intentIdentifiers, self.hiddenPreviewsBodyPlaceholder, self.options) = (identifier, actions, intentIdentifiers, hiddenPreviewsBodyPlaceholder, options)
    }
    // A set has one of each name.
    open override func isEqual(_ object: Any?) -> Bool { (object as? UNNotificationCategory)?.identifier == identifier }
    open override var hash: Int { identifier.hashValue }
}

public let UNErrorDomain = "UNErrorDomain"
public struct UNError: Error, Hashable, Sendable, LocalizedError, CustomNSError {
    public enum Code: Int, Sendable {
        case notificationsNotAllowed = 1, attachmentInvalidURL = 100, attachmentUnrecognizedType, notificationInvalidNoDate = 1400, notificationInvalidNoContent, badgeInputInvalid = 1600
        /// For `catch UNError.notificationsNotAllowed`.
        public static func ~= (code: Self, error: any Error) -> Bool { (error as? UNError)?.code == code }
    }
    public let code: Code
    private let reason: String
    public init(_ code: Code) { self.init(code, "The operation couldn’t be completed.") }
    init(_ code: Code, _ reason: String) { (self.code, self.reason) = (code, reason) }
    public static var errorDomain: String { UNErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { [NSLocalizedDescriptionKey: reason] }
    public var errorDescription: String? { reason }
}
extension UNError {
    public static var notificationsNotAllowed: Code { .notificationsNotAllowed }
    public static var attachmentInvalidURL: Code { .attachmentInvalidURL }
    public static var attachmentUnrecognizedType: Code { .attachmentUnrecognizedType }
    public static var notificationInvalidNoDate: Code { .notificationInvalidNoDate }
    public static var notificationInvalidNoContent: Code { .notificationInvalidNoContent }
    public static var badgeInputInvalid: Code { .badgeInputInvalid }
}
