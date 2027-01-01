@_exported import UIKit
import SwiftUI

// What of the App Store an app outside of it can still use: the question for a review, which is asked "if appropriate" and never outside of the store,
// as in a test version of an app. What is bought, and what a store knows of its customers, is not here: a page has no store.

/// Asks for a review of the app where the App Store would. A page is not from there, so the user sees nothing, as in an app that is being tested.
@MainActor public struct RequestReviewAction: Sendable {
    nonisolated init() {}
    @MainActor public func callAsFunction() { say() }
}
private enum RequestReviewKey: EnvironmentKey { static let defaultValue = RequestReviewAction() }
extension EnvironmentValues { public var requestReview: RequestReviewAction { self[RequestReviewKey.self] } }

public enum AppStore {
    @MainActor public static func requestReview(in scene: UIWindowScene) { say() }
}
@available(*, deprecated) open class SKStoreReviewController: NSObject {
    open class func requestReview() { say() }
    @MainActor open class func requestReview(in windowScene: UIWindowScene) { say() }
}
private func say() { print("[StoreKit] The app asked for a review. A page is not from the App Store, so the user is not asked") }
