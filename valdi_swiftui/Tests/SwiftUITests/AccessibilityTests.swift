import Foundation
import Testing
@testable import SwiftUI

@MainActor struct AccessibilityTests {
    /// What is said of each element that anything is said of.
    private func said(@ViewBuilder _ view: @escaping () -> some View) -> [String] {
        Screen { view() }.all.compactMap { node in
            let names = ["accessibilityCategory", "accessibilityNavigation", "accessibilityId", "accessibilityLabel", "accessibilityValue", "accessibilityHint", "accessibilityStateSelected", "accessibilityPriority"]
            let parts = names.compactMap { name in node.attributes[name].map { "\(name.dropFirst(13))=\($0)" } }
            return parts.isEmpty ? nil : parts.joined(separator: " ")
        }
    }

    @Test func whatIsSaidTogetherIsOneElement() {
        #expect(said { Color.red.accessibilityLabel("a").accessibilityValue(Text("b")).accessibilityHint("c" as String).accessibilityIdentifier("d").accessibilitySortPriority(2) }
            == ["Id=d Label=a Value=b Hint=c Priority=2.0"])
        #expect(said { Text("x").accessibilityLabel("old").accessibilityLabel("new") } == ["Label=new"])
        #expect(said { Text("x").accessibilityLabel("no", isEnabled: false).accessibilityHidden(true, isEnabled: false) }.isEmpty)
    }
    @Test func traitsComeAndGo() {
        #expect(said { Text("Title").accessibilityAddTraits(.isHeader) } == ["Category=header Label=Title"])
        #expect(said { Button("a") {}.accessibilityAddTraits(.isSelected) } == ["Category=button Label=a StateSelected=true"])
        #expect(said { Button("a") {}.accessibilityRemoveTraits(.isButton) } == ["Label=a"])
        #expect(said { Button("a") {}.accessibilityRemoveTraits(.isImage) } == ["Category=button Label=a"])
        #expect(said { Color.red.accessibilityAddTraits([.isToggle, .isSelected]).accessibilityRemoveTraits(.isSelected).accessibilityLabel("a") } == ["Category=checkbox Label=a"])
        var traits: AccessibilityTraits = [.isButton, .isSelected]
        #expect(traits.contains(.isButton) && !traits.contains(.isHeader))
        traits.remove(.isButton)
        #expect(traits == .isSelected && traits.union(.isHeader) == [.isHeader, .isSelected])
    }
    @Test func hiddenViewsAreNotRead() {
        #expect(said { Text("x").hidden() } == ["Navigation=ignored"])
        #expect(said { Text("x").accessibilityHidden(true) } == ["Navigation=ignored"])
        #expect(said { Text("x").accessibilityHidden(true).accessibilityHidden(false) }.isEmpty)
    }
    /// The views are never seen, and the engine leaves out what is transparent by itself.
    @Test func whatNobodySeesIsReadAllTheSame() {
        let screen = Screen { Color.red.accessibilityChildren { Color.blue.accessibilityLabel("child") }; Color.red.accessibilityLabel("gone").opacity(0) }
        #expect(screen.all.filter(\.isRead).compactMap { $0.attributes["accessibilityLabel"] as? String } == ["child"])
    }
    @Test func aPictureIsReadAsWhatItsAuthorSays() {
        #expect(said { Color.red.frame(width: 90, height: 40).accessibilityLabel("chart").accessibilityChildren { HStack { ForEach(1..<3) { Rectangle().accessibilityLabel("bar \($0)") } } } }
            == ["Navigation=group Label=chart", "Navigation=ignored", "Navigation=passthrough", "Label=bar 1", "Label=bar 2"])
        #expect(said { VStack { Text("a"); Text("b") }.accessibilityElement(children: .combine).accessibilityLabel("both") } == ["Navigation=leaf Label=both"])
        #expect(said { HStack { Text("a"); Text("b").accessibilityHidden(true) }.accessibilityElement(children: .combine) }.first == "Navigation=leaf Label=a")
        #expect(said { Text("Hello").accessibilityLabel("**bold** \(3)") } == ["Label=bold 3"])
    }
}
