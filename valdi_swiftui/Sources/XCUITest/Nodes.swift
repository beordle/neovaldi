import Foundation

extension Page.Node {
    /// The app itself, around everything.
    static func window(_ size: Page.Size) -> Self {
        Self(node: "", container: nil, role: "window", id: "", name: "", value: "", selected: false, disabled: false, hittable: true, x: 0, y: 0, w: size.w, h: size.h)
    }
    var middle: CGPoint { CGPoint(x: x + w / 2, y: y + h / 2) }
    var isHittableNow: Bool { hittable }
    var type: XCUIElement.ElementType {
        switch role {
        // A segment of a control is one of its buttons.
        case "button", "radio": .button
        case "checkbox": .switch
        case "textbox": .textField
        case "slider": .slider
        case "link": .link
        case "img": .image
        case "text", "heading": .staticText
        case "navigation": .tabBar
        case "radiogroup": .segmentedControl
        case "dialog": .sheet
        case "alertdialog": .alert
        case "banner": .navigationBar
        case "list": .collectionView
        case "region": .scrollView
        default: .other
        }
    }
    func matches(_ type: XCUIElement.ElementType) -> Bool { type == .any || type == self.type }
    /// A switch says whether it is on, and an empty field its placeholder.
    var shownValue: String {
        switch type {
        case .switch: selected ? "1" : "0"
        case .textField: value.isEmpty ? name : value
        default: value
        }
    }
    func property(_ key: String) -> String {
        switch key {
        case "label": name
        case "identifier": id
        case "value": shownValue
        case "isEnabled", "enabled": "\(!disabled)"
        case "isSelected", "selected": "\(selected)"
        case "isHittable", "hittable": "\(isHittableNow)"
        case "exists": "true"
        default: fatalError("FormatPredicate does not know \(key)")
        }
    }
}

extension [Page.Node] {
    /// What is in an element, at any depth. Everything is in the app.
    func inside(_ outer: Page.Node) -> [Page.Node] {
        if outer.role == "window" { return self }
        let containers = Dictionary(map { ($0.node, $0.container) }) { first, _ in first }
        return filter { node in
            var next = node.container
            while let container = next {
                if container == outer.node { return true }
                next = containers[container] ?? nil
            }
            return false
        }
    }
}
