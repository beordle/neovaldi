import Foundation
import HostServices
import UIKit
import UniformTypeIdentifiers

/// Notifications that the app itself makes, shown by the browser once the user lets the page do so.
///
/// They come for as long as the page is there, seen or not: nothing of an app runs when its page is closed, so what is still to come then is lost, and the
/// app has to ask for it again when it starts. In a page that nobody looks at, a browser lets time pass in steps of up to a minute, and a phone may stop
/// the page altogether; what was due meanwhile comes when it goes on.
open class UNUserNotificationCenter: NSObject, @unchecked Sendable {
    private static let one = UNUserNotificationCenter()
    open class func current() -> UNUserNotificationCenter { one }
    private override init() { super.init() }

    /// One who is there when the app starts also hears what the user answers.
    open weak var delegate: (any UNUserNotificationCenterDelegate)? {
        get { onMainNow { Deliveries.delegate } }
        set { onMainNow { Deliveries.delegate = newValue } }
    }

    /// The browser asks the user; one that wants them to touch the page first does so with their next touch. False if there is nothing to be asked for, as in Safari
    /// on a phone until the user has put the page on the Home Screen.
    open func requestAuthorization(options: UNAuthorizationOptions = [], completionHandler: @escaping @Sendable (Bool, (any Error)?) -> Void) {
        onMain { HostServices.call("notifications.ask", answered: { _ in completionHandler(PageNotifications.status == .authorized, nil) }) }
    }
    open func requestAuthorization(options: UNAuthorizationOptions = []) async throws -> Bool {
        try await withCheckedThrowingContinuation { answer in requestAuthorization(options: options) { isAllowed, error in if let error { answer.resume(throwing: error) } else { answer.resume(returning: isAllowed) } } }
    }
    open func getNotificationSettings(completionHandler: @escaping @Sendable (UNNotificationSettings) -> Void) {
        // Never before this returns, as from another thread.
        Task { @MainActor in completionHandler(UNNotificationSettings(PageNotifications.self)) }
    }
    open func notificationSettings() async -> UNNotificationSettings { await UNNotificationSettings(PageNotifications.self) }

    open func add(_ request: UNNotificationRequest, withCompletionHandler completionHandler: (@Sendable ((any Error)?) -> Void)? = nil) {
        onMain {
            let error: UNError?
            do {
                try Deliveries.add(request)
                error = nil
            } catch let why as UNError { error = why } catch { return }
            if let completionHandler { Task { completionHandler(error) } }
        }
    }
    open func add(_ request: UNNotificationRequest) async throws { try await Deliveries.add(request) }
    open func getPendingNotificationRequests(completionHandler: @escaping @Sendable ([UNNotificationRequest]) -> Void) { Task { @MainActor in completionHandler(Deliveries.pending.map(\.request)) } }
    open func pendingNotificationRequests() async -> [UNNotificationRequest] { await Deliveries.pending.map(\.request) }
    open func removePendingNotificationRequests(withIdentifiers identifiers: [String]) { onMainNow { Deliveries.forget { identifiers.contains($0.request.identifier) } } }
    open func removeAllPendingNotificationRequests() { onMainNow { Deliveries.forget { _ in true } } }

    /// Those that this page showed and that are still there.
    open func getDeliveredNotifications(completionHandler: @escaping @Sendable ([UNNotification]) -> Void) { Task { @MainActor in completionHandler(Deliveries.shown.map(\.notification)) } }
    open func deliveredNotifications() async -> [UNNotification] { await Deliveries.shown.map(\.notification) }
    open func removeDeliveredNotifications(withIdentifiers identifiers: [String]) { onMainNow { Deliveries.shown.removeAll { identifiers.contains($0.notification.request.identifier) } } }
    open func removeAllDeliveredNotifications() { onMainNow { Deliveries.shown = [] } }

    open func setNotificationCategories(_ categories: Set<UNNotificationCategory>) { onMainNow { Deliveries.categories = categories } }
    open func getNotificationCategories(completionHandler: @escaping @Sendable (Set<UNNotificationCategory>) -> Void) { Task { @MainActor in completionHandler(Deliveries.categories) } }
    open func notificationCategories() async -> Set<UNNotificationCategory> { await Deliveries.categories }

    /// The number on the app's icon, which only a page has that the user installed as an app.
    open func setBadgeCount(_ newBadgeCount: Int, withCompletionHandler completionHandler: (@Sendable ((any Error)?) -> Void)? = nil) {
        guard newBadgeCount >= 0 else {
            if let completionHandler { Task { completionHandler(UNError(.badgeInputInvalid, "A badge has no number below 0")) } }
            return
        }
        onMain {
            HostServices.call("notifications.badge", ["count": newBadgeCount]) { result in
                if case .failure(let failure) = result { completionHandler?(UNError(.notificationsNotAllowed, failure.message)) } else { completionHandler?(nil) }
            }
        }
    }
    open func setBadgeCount(_ newBadgeCount: Int) async throws {
        try await withCheckedThrowingContinuation { (answer: CheckedContinuation<Void, any Error>) in setBadgeCount(newBadgeCount) { if let error = $0 { answer.resume(throwing: error) } else { answer.resume() } } }
    }
}

/// What an app does with its notifications; the system waits for the answer. An app has one of each two, and those with a handler are called on the main thread.
public protocol UNUserNotificationCenterDelegate: NSObjectProtocol {
    /// One came while the app is in front.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping @Sendable (UNNotificationPresentationOptions) -> Void)
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions
    /// The user opened one, or pressed one of its buttons.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping @Sendable () -> Void)
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async
}
extension UNUserNotificationCenterDelegate {
    public func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping @Sendable (UNNotificationPresentationOptions) -> Void) { completionHandler([]) }
    public func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        nonisolated(unsafe) let app = self
        return await withCheckedContinuation { answer in Task { @MainActor in app.userNotificationCenter(center, willPresent: notification) { answer.resume(returning: $0) } } }
    }
    public func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping @Sendable () -> Void) { completionHandler() }
    public func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        nonisolated(unsafe) let app = self
        await withCheckedContinuation { answer in Task { @MainActor in app.userNotificationCenter(center, didReceive: response) { answer.resume() } } }
    }
}

/// `provisional`, which shows notifications without a question, is not here: no browser does that.
public struct UNAuthorizationOptions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    /// The last two are nothing that a page can be given, as `UNNotificationSettings` says.
    public static let badge = Self(rawValue: 1), sound = Self(rawValue: 2), alert = Self(rawValue: 4), carPlay = Self(rawValue: 8), criticalAlert = Self(rawValue: 16)
}
public enum UNAuthorizationStatus: Int, Sendable { case notDetermined = 0, denied, authorized, provisional, ephemeral }
public enum UNNotificationSetting: Int, Sendable { case notSupported = 0, disabled, enabled }
public enum UNAlertStyle: Int, Sendable { case none = 0, banner, alert }
public enum UNShowPreviewsSetting: Int, Sendable { case always = 0, whenAuthenticated, never }
public struct UNNotificationPresentationOptions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let badge = Self(rawValue: 1), sound = Self(rawValue: 2), list = Self(rawValue: 8), banner = Self(rawValue: 16)
    @available(*, deprecated) public static let alert = Self(rawValue: 4)
    static let shows = Self(rawValue: 4 | 8 | 16)
}

/// What the browser lets the page do. Beyond whether it may show notifications, a page is not told what the system does with them.
open class UNNotificationSettings: NSObject, @unchecked Sendable {
    public let authorizationStatus: UNAuthorizationStatus
    private let canBadge: Bool
    @MainActor init(_ page: PageNotifications.Type) {
        (authorizationStatus, canBadge) = (page.status, page.canBadge)
        super.init()
    }
    private var setting: UNNotificationSetting { switch authorizationStatus { case .authorized: .enabled; case .denied: .disabled; default: .notSupported } }
    open var alertSetting: UNNotificationSetting { setting }
    open var soundSetting: UNNotificationSetting { setting }
    open var badgeSetting: UNNotificationSetting { canBadge ? setting : .notSupported }
    open var notificationCenterSetting: UNNotificationSetting { .notSupported }
    open var lockScreenSetting: UNNotificationSetting { .notSupported }
    open var carPlaySetting: UNNotificationSetting { .notSupported }
    open var criticalAlertSetting: UNNotificationSetting { .notSupported }
    open var announcementSetting: UNNotificationSetting { .notSupported }
    open var timeSensitiveSetting: UNNotificationSetting { .notSupported }
    open var scheduledDeliverySetting: UNNotificationSetting { .notSupported }
    open var alertStyle: UNAlertStyle { authorizationStatus == .authorized ? .banner : .none }
    open var showPreviewsSetting: UNShowPreviewsSetting { .always }
}

public let UNNotificationDefaultActionIdentifier = "com.apple.UNNotificationDefaultActionIdentifier", UNNotificationDismissActionIdentifier = "com.apple.UNNotificationDismissActionIdentifier"
/// What the user did with a notification.
open class UNNotificationResponse: NSObject, @unchecked Sendable {
    public let actionIdentifier: String
    public let notification: UNNotification
    @MainActor open var targetScene: UIScene? { UIApplication.shared.connectedScenes.first }
    init(_ notification: UNNotification, _ actionIdentifier: String) { (self.notification, self.actionIdentifier) = (notification, actionIdentifier) }
}

@MainActor enum PageNotifications {
    private struct Known: Decodable { let state: String, canBadge: Bool }
    private static var known: Known? { try? HostServices.now("notifications.known")?.read() }
    /// Where a page can never show one, it is as if the user had said no.
    static var status: UNAuthorizationStatus { switch known?.state { case "prompt": .notDetermined; case "granted": .authorized; default: .denied } }
    static var canBadge: Bool { known?.canBadge ?? false }
}

/// What is to come, and what has.
@MainActor enum Deliveries {
    static weak var delegate: (any UNUserNotificationCenterDelegate)?
    static var categories: Set<UNNotificationCategory> = []
    static private(set) var pending: [(request: UNNotificationRequest, date: Date)] = []
    /// The notification goes away with its call.
    static var shown: [(notification: UNNotification, call: HostCall)] = []
    private static var clock: Task<Void, Never>?
    /// The time, which a test may turn.
    static var now: () -> Date = Date.init
    /// A clock that is set, or a computer that slept, is noticed after this long.
    static let longestWait = 30.0

    static func add(_ request: UNNotificationRequest) throws(UNError) {
        guard PageNotifications.status == .authorized else { throw UNError(.notificationsNotAllowed, "Notifications are not allowed for this application") }
        guard !request.content.isEmpty || request.content.badge != nil || request.content.sound != nil else { throw UNError(.notificationInvalidNoContent, "There is nothing in the notification") }
        // One of the same name takes its place.
        pending.removeAll { $0.request.identifier == request.identifier }
        if let trigger = request.trigger {
            guard let date = trigger.next(after: now()) else { throw UNError(.notificationInvalidNoDate, "There is no such time to come") }
            pending.append((request, date))
        } else { deliver(request) }
        wait()
    }
    static func forget(_ isMeant: ((request: UNNotificationRequest, date: Date)) -> Bool) {
        pending.removeAll(where: isMeant)
        wait()
    }
    private static func wait() {
        clock?.cancel()
        guard let next = pending.map(\.date).min() else { return clock = nil }
        clock = Task {
            try? await Task.sleep(for: .seconds(min(max(next.timeIntervalSince(now()), 0), longestWait)))
            if !Task.isCancelled { ring() }
        }
    }
    static func ring() {
        let now = now()
        for (request, _) in pending.filter({ $0.date <= now }).sorted(by: { $0.date < $1.date }) {
            pending.removeAll { $0.request === request }
            // Of what came due several times while the page stood still, one is enough.
            if let trigger = request.trigger, trigger.repeats, let next = trigger.next(after: now) { pending.append((request, next)) }
            deliver(request)
        }
        wait()
    }

    private static func deliver(_ request: UNNotificationRequest) {
        let notification = UNNotification(request, now())
        guard UIApplication.shared.applicationState == .active, let delegate else { return show(notification, [.banner, .list, .sound, .badge]) }
        Task {
            let options = await delegate.userNotificationCenter(.current(), willPresent: notification)
            show(notification, options)
        }
    }
    private static func show(_ notification: UNNotification, _ options: UNNotificationPresentationOptions) {
        let request = notification.request, content = request.content
        if options.contains(.badge), let badge = content.badge { HostServices.tell("notifications.badge", ["count": badge.intValue]) }
        guard !options.isDisjoint(with: .shows), !content.isEmpty else { return }
        let isSilent = !options.contains(.sound) || content.sound == nil || content.interruptionLevel == .passive
        let category = categories.first { $0.identifier == content.categoryIdentifier }
        let picture = content.attachments.first { UTType($0.type)?.conforms(to: .image) == true }
        var values: [String: Any] = ["title": content.title.isEmpty ? content.subtitle : content.title, "body": [content.title.isEmpty ? "" : content.subtitle, content.body].filter { !$0.isEmpty }.joined(separator: "\n"),
                                     "isSilent": isSilent, "stays": content.interruptionLevel == .timeSensitive || content.interruptionLevel == .critical,
                                     "actions": (category?.actions ?? []).map { ["action": $0.identifier, "title": $0.title, "isQuiet": !$0.options.contains(.foreground)] as [String: Any] }]
        if let picture { values["picture"] = picture.url.path }
        // One of the same name that is still there goes.
        shown.removeAll { $0.notification.request.identifier == request.identifier }
        struct Event: Decodable { let what: String, action: String? }
        let call = HostServices.call("notifications.show", values) { event in
            if case .came(let answer) = event, let event = try? answer.read(Event.self) {
                if event.what == "opened" { respond(notification, event.action ?? UNNotificationDefaultActionIdentifier) }
                if event.what == "dismissed", category?.options.contains(.customDismissAction) == true { respond(notification, UNNotificationDismissActionIdentifier) }
            } else {
                if case .failed(let failure) = event { print("[UserNotifications] \(failure)") }
                shown.removeAll { $0.notification === notification }
            }
        }
        shown.append((notification, call))
    }
    private static func respond(_ notification: UNNotification, _ action: String) {
        Task { await delegate?.userNotificationCenter(.current(), didReceive: UNNotificationResponse(notification, action)) }
    }
}
