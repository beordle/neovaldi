import Foundation
import UIKit

extension UIView {
    /// What the block changes gets there with an animation of SwiftUI.
    public static func animate(_ animation: Animation, changes: () -> Void, completion: (() -> Void)? = nil) {
        withAnimation(animation, completionCriteria: .removed, changes) { completion?() }
    }
    static func answerForAnimations() {
        UIDisplay._animate = { duration, changes, completion in
            let animation: Animation? = duration > 0 ? .easeInOut(duration: duration) : nil
            guard let completion else { return withAnimation(animation, changes) }
            withAnimation(animation, completionCriteria: .removed, changes, completion: completion)
        }
    }
}
