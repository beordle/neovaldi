import Foundation
import Testing
@testable import XCUITest

@MainActor struct QueryTests {
    private func node(_ number: Int, _ role: String, _ name: String, id: String = "", value: String = "", in container: Int? = nil, selected: Bool = false) -> Page.Node {
        Page.Node(node: "\(number)", container: container.map(String.init), role: role, id: id, name: name, value: value, selected: selected, disabled: false, hittable: true, x: 0, y: 0, w: 10, h: 10)
    }

    @Test func whatIsInAnElementIsFoundAtAnyDepth() {
        let tree = [node(1, "alertdialog", "Delete?"), node(2, "group", "", in: 1), node(3, "button", "Yes", in: 2), node(4, "button", "Behind"), node(5, "radio", "Left", in: 6), node(6, "radiogroup", "")]
        #expect(tree.inside(tree[0]).map(\.name) == ["", "Yes"])
        #expect(tree.inside(.window(Page.Size(w: 1, h: 1))).count == 6)
        #expect(tree.inside(tree[5]).filter { $0.matches(.button) }.map(\.name) == ["Left"])
    }

    @Test func aPredicateReadsAsApplesDoes() {
        let button = node(1, "button", "Keep Original", id: "row.h3c.gcode")
        func holds(_ predicate: FormatPredicate) -> Bool { predicate.holds(button.property) }
        #expect(holds(FormatPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@", "保持原", "keep original")))
        #expect(!holds(FormatPredicate(format: "label CONTAINS %@", "keep original")))
        #expect(holds(FormatPredicate(format: "identifier BEGINSWITH %@ AND identifier CONTAINS %@", "row.", "gcode")))
        #expect(!holds(FormatPredicate(format: "identifier BEGINSWITH %@ AND identifier CONTAINS %@", "row.", "3mf")))
        #expect(holds(FormatPredicate(format: "isEnabled == true")) && !holds(FormatPredicate(format: "isSelected == true")))
    }

    @Test func valuesAreThoseThatApplesGives() {
        #expect(node(1, "checkbox", "", selected: true).shownValue == "1")
        #expect(node(1, "textbox", "Name").shownValue == "Name" && node(1, "textbox", "Name", value: "Bo").shownValue == "Bo")
    }
}
