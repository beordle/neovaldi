import CoreTransferable
import Foundation
import HostServices
import Testing
@testable import UIKit
@testable import UserNotifications

extension SystemModules {
    @MainActor @Suite struct NotificationTests {
        final class Heard: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
            var said: [String] = [], options: UNNotificationPresentationOptions = [.banner]
            func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
                said.append("will \(notification.request.identifier)")
                return options
            }
            func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping @Sendable () -> Void) {
                said.append("\(response.actionIdentifier) \(response.notification.request.content.userInfo["id"] ?? "")")
                completionHandler()
            }
        }
        private let center = UNUserNotificationCenter.current()
        private func page(_ state: String = "granted") -> FakePage {
            let page = FakePage()
            page.known["notifications.known"] = { ["state": state, "canBadge": true] }
            center.removeAllPendingNotificationRequests()
            center.removeAllDeliveredNotifications()
            center.delegate = nil
            Deliveries.now = Date.init
            return page
        }
        private func request(_ name: String, _ trigger: UNNotificationTrigger? = nil) -> UNNotificationRequest {
            let content = UNMutableNotificationContent()
            (content.title, content.subtitle, content.body, content.userInfo, content.categoryIdentifier) = ("Tea", "Green", "It is ready", ["id": 7], "tea")
            content.sound = .default
            defer { content.title = "changed later" }
            return UNNotificationRequest(identifier: name, content: content, trigger: trigger)
        }

        @Test func nothingIsShownThatTheUserDidNotAllow() async throws {
            let page = page("prompt")
            #expect(await center.notificationSettings().authorizationStatus == .notDetermined)
            await #expect(throws: UNError.self) { try await center.add(request("a")) }
            let asked = Task { try await center.requestAuthorization(options: [.alert, .sound]) }
            await soon { !page.asked("notifications.ask").isEmpty }
            page.known["notifications.known"] = { ["state": "denied", "canBadge": true] }
            page.end("notifications.ask", "denied")
            #expect(try await !asked.value)
            do { try await center.add(request("a")) } catch UNError.notificationsNotAllowed {} catch { Issue.record(error) }
            #expect(page.asked("notifications.show").isEmpty)
            page.known["notifications.known"] = { ["state": "unable", "canBadge": false] }
            #expect(await center.notificationSettings().authorizationStatus == .denied)
        }
        @Test func oneComesWhenItIsTimeAndAnswersToTheApp() async throws {
            let page = page()
            var now = Date(timeIntervalSince1970: 1_000_000)
            Deliveries.now = { now }
            try await center.add(request("once", UNTimeIntervalNotificationTrigger(timeInterval: 90, repeats: false)))
            try await center.add(request("often", UNTimeIntervalNotificationTrigger(timeInterval: 60, repeats: true)))
            try await center.add(request("gone", UNTimeIntervalNotificationTrigger(timeInterval: 60, repeats: false)))
            center.removePendingNotificationRequests(withIdentifiers: ["gone"])
            Deliveries.ring()
            #expect(page.asked("notifications.show").isEmpty)
            // The page stood still for a while: each comes once.
            now += 200
            Deliveries.ring()
            let shown = page.asked("notifications.show")
            #expect(shown.count == 2 && shown[0].values["title"] as? String == "Tea" && shown[0].values["body"] as? String == "Green\nIt is ready" && shown[0].values["isSilent"] as? Bool == false)
            #expect(await center.pendingNotificationRequests().map(\.identifier) == ["often"] && Deliveries.pending[0].date == now + 60)
            #expect(await center.deliveredNotifications().count == 2)

            let heard = Heard()
            center.delegate = heard
            page.tell("notifications.show", ["what": "opened"], to: shown[1].number)
            page.tell("notifications.show", ["what": "opened", "action": "later"], to: shown[0].number)
            // Nobody asked to hear of those that are put away.
            page.tell("notifications.show", ["what": "dismissed"], to: shown[0].number)
            HostServices.answer(shown[0].number, .ended(HostAnswer()))
            await soon { heard.said.count > 1 }
            #expect(heard.said.sorted() == ["\(UNNotificationDefaultActionIdentifier) 7", "later 7"])
            #expect(await center.deliveredNotifications().count == 1)
            center.removeAllDeliveredNotifications()
            #expect(page.cancelled.contains(shown[1].number))
        }
        @Test func anAppInFrontSaysWhatIsShown() async throws {
            let page = page(), heard = Heard()
            center.delegate = heard
            center.setNotificationCategories([UNNotificationCategory(identifier: "tea", actions: [UNNotificationAction(identifier: "later", title: "Later"), UNNotificationAction(identifier: "open", title: "Open", options: .foreground)], intentIdentifiers: [], options: .customDismissAction)])
            try await center.add(request("a"))
            await soon { !page.asked("notifications.show").isEmpty }
            #expect(heard.said == ["will a"] && page.asked("notifications.show")[0].values["isSilent"] as? Bool == true)
            let actions = page.asked("notifications.show")[0].values["actions"] as? [[String: Any]] ?? []
            #expect(actions.map { $0["action"] as? String } == ["later", "open"] && actions.map { $0["isQuiet"] as? Bool } == [true, false])
            page.tell("notifications.show", ["what": "dismissed"])
            await soon { heard.said.count > 1 }
            #expect(heard.said.last == "\(UNNotificationDismissActionIdentifier) 7")
            heard.options = []
            try await center.add(request("b"))
            await soon { heard.said.count > 2 }
            #expect(page.asked("notifications.show").count == 1)
            center.setNotificationCategories([])
        }
        @Test func aCalendarSaysWhen() async throws {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "UTC")!
            var time = DateComponents(calendar: calendar, hour: 8, minute: 30)
            let daily = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
            let noon = Date(timeIntervalSince1970: 86400 * 100 + 43200)
            #expect(daily.next(after: noon) == noon + 86400 - 3.5 * 3600)
            time.year = 1999
            _ = page()
            do { try await center.add(request("past", UNCalendarNotificationTrigger(dateMatching: time, repeats: false))) } catch UNError.notificationInvalidNoDate {} catch { Issue.record(error) }
            #expect(await center.pendingNotificationRequests().isEmpty)
        }
        @Test func theNumberOnTheIcon() async throws {
            let page = page()
            async let set: Void = center.setBadgeCount(3)
            await soon { !page.asked("notifications.badge").isEmpty }
            page.end("notifications.badge")
            try await set
            #expect(page.asked("notifications.badge")[0].values["count"] as? Int == 3)
            await #expect(throws: UNError.self) { try await center.setBadgeCount(-1) }
        }
    }

    @MainActor @Suite struct PasteboardTests {
        /// The app has one, which looks for its page when it is made.
        private func page() -> (FakePage, UIPasteboard) {
            let page = FakePage(), board = UIPasteboard.general
            board._listen()
            board.items = []
            return (page, board)
        }
        @Test func whatIsCopiedIsThereForAsLongAsItMayBe() {
            let (page, board) = page()
            let before = board.changeCount
            board.string = "word"
            #expect(page.asked("clipboard.write").last?.values["text"] as? String == "word" && board.string == "word" && board.hasStrings && !board.hasURLs && board.changeCount == before + 1)
            page.tell("clipboard.changes", NSNull())
            #expect(board.string == nil && board.items.isEmpty)
            // What the user pastes into the page is read as what it is.
            page.tell("clipboard.changes", "https://example.com/a")
            #expect(board.string == "https://example.com/a" && board.url?.host == "example.com" && board.hasURLs)
            page.tell("clipboard.changes", "two words: a")
            #expect(board.url == nil && board.strings == ["two words: a"])
            board.string = "again"
            page.fail("clipboard.write", "NotAllowedError")
            #expect(board.string == nil)
        }
        @Test func itHasManyThingsInManyForms() {
            let (page, board) = page()
            board.items = [["public.utf8-plain-text": "a", "com.example.thing": Data([1, 2])], ["public.url": URL(string: "https://example.com")!]]
            #expect(board.numberOfItems == 2 && board.data(forPasteboardType: "com.example.thing") == Data([1, 2]) && board.contains(pasteboardTypes: ["com.example.thing"]) && !board.contains(pasteboardTypes: ["public.url"]))
            #expect(board.itemSet(withPasteboardTypes: ["public.url"]) == [1] && board.urls?.count == 1 && page.asked("clipboard.write").last?.values["text"] as? String == "a\nhttps://example.com")
            board.color = .red
            #expect(board.color == .red && board.hasColors)
            board.image = UIImage(data: onePixel)
            #expect(board.hasImages && page.asked("clipboard.write").last!.content.starts(with: [0x89, 0x50]))
        }
        @Test func theAppHasSomeOfItsOwn() {
            let (page, _) = page()
            let writes = page.asked("clipboard.write").count
            #expect(UIPasteboard(name: .init("mine"), create: false) == nil)
            let one = UIPasteboard(name: .init("mine"), create: true)!, other = UIPasteboard(name: .init("mine"), create: false)!
            one.string = "own"
            #expect(other.string == "own" && page.asked("clipboard.write").count == writes)
            other.string = "changed"
            #expect(one.string == "changed" && one.changeCount == other.changeCount)
            UIPasteboard.remove(withName: .init("mine"))
            #expect(UIPasteboard(name: .init("mine"), create: false) == nil && one.string == nil)
            #expect(UIPasteboard.withUniqueName().name != UIPasteboard.withUniqueName().name)
        }
        @Test func someStaysInTheAppAndSomeGoesAgain() async {
            let (page, board) = page()
            let writes = { page.asked("clipboard.write").map { $0.values["text"] as? String } }, before = writes().count
            board.setItems([["public.utf8-plain-text": "code"]], options: [.localOnly: true])
            #expect(board.string == "code" && writes().count == before)
            board.setItems([["public.utf8-plain-text": "code"]], options: [.localOnly: NSNumber(value: true), .expirationDate: Date(timeIntervalSinceNow: 0.03)])
            #expect(board.string == "code")
            await soon { board.string == nil }
            #expect(board.string == nil && writes().count == before)

            board.setObjects(["a", "b"], localOnly: false, expirationDate: Date(timeIntervalSinceNow: 0.03))
            #expect(board.strings == ["a", "b"] && writes().last == "a\nb")
            await soon { board.string == nil }
            #expect(board.string == nil && writes().last == "")
            // What was copied since then stays.
            board.setItems([["public.utf8-plain-text": "short"]], options: [.expirationDate: Date(timeIntervalSinceNow: 0.03)])
            board.setObjects([URL(string: "https://example.com")!])
            try? await Task.sleep(for: .milliseconds(80))
            #expect(board.url?.host == "example.com" && writes().last == "https://example.com")
            board.setItemProviders([NSItemProvider(object: "given" as NSString)], localOnly: true, expirationDate: nil)
            await soon { board.string == "given" }
            #expect(board.string == "given" && writes().last == "https://example.com")
        }
        @Test func pastingAsksThePage() async throws {
            let (page, board) = page()
            page.tell("clipboard.changes", NSNull())
            let pasted = Task { await board._paste([.url]) }
            await soon { !page.asked("clipboard.read").isEmpty }
            #expect(page.asked("clipboard.read")[0].values["types"] as? [String] == ["text/plain"])
            let call = page.asked("clipboard.read")[0].number
            HostServices.answer(call, .came(HostAnswer(values: Data(#"{"item":0,"type":"text/plain"}"#.utf8), content: Data("https://example.com/x".utf8))))
            page.end("clipboard.read")
            let providers = await pasted.value
            #expect(providers.count == 1 && providers[0].canLoadObject(ofClass: URL.self) && board.string == "https://example.com/x")
            // It is there now, and nobody is asked again; what is not of the kind is not given.
            #expect(await board._paste([.plainText]).count == 1 && page.asked("clipboard.read").count == 1)
            #expect(await board._paste([.image]).isEmpty)
            page.tell("clipboard.changes", NSNull())
            page.refused["clipboard.read"] = "NotAllowedError"
            #expect(await board._paste([.text]).isEmpty)
        }
    }
}
