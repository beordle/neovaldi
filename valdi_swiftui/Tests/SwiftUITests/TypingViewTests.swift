import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

private extension Screen {
    /// Tells the first element of a kind what the engine would.
    func send(_ element: String, _ event: String, _ values: [String: Any] = [:]) {
        let arguments = String(decoding: try! JSONSerialization.data(withJSONObject: [values]), as: UTF8.self)
        let node = all.first { $0.name == element }!
        // The engine has what was typed before anyone is told.
        if event == "onChange" { node.attributes["value"] = values["text"] }
        session.event(element: node.id, name: event, arguments: arguments)
        session.update()
    }
    func has(_ text: String) -> Bool { texts.contains(text) }
}

/// The fields and pages of UIKit, and its views that scroll.
@MainActor @Suite struct TypingViewTests {
    private final class Ear: NSObject, UITextFieldDelegate, UITextViewDelegate {
        var heard: [String] = [], refuses: (String) -> Bool = { _ in false }
        func textFieldDidBeginEditing(_ textField: UITextField) { heard.append("begin") }
        func textFieldDidEndEditing(_ textField: UITextField) { heard.append("end") }
        func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
            heard.append("\(range.location),\(range.length) \(string)")
            return !refuses(string)
        }
        func textFieldShouldReturn(_ textField: UITextField) -> Bool { textField.resignFirstResponder() }
        func textViewDidBeginEditing(_ textView: UITextView) { heard.append("begin") }
        func textViewDidEndEditing(_ textView: UITextView) { heard.append("end") }
        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool { !refuses(text) }
        func textViewDidChange(_ textView: UITextView) { heard.append(textView.text) }
        func textViewDidChangeSelection(_ textView: UITextView) { heard.append("at \(textView.selectedRange.location)") }
        func scrollViewDidScroll(_ scrollView: UIScrollView) { heard.append("\(Int(scrollView.contentOffset.x)),\(Int(scrollView.contentOffset.y))") }
        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) { heard.append(decelerate ? "thrown" : "let go") }
        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { heard.append("rests") }
        func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { heard.append("there") }
        func changed(_ field: UITextField) { heard.append("now \(field.text!)") }
    }
    private struct Shown<V: UIView>: UIViewRepresentable {
        let view: V
        var size: CGSize?
        func makeUIView(context: Context) -> V { view }
        func updateUIView(_ view: V, context: Context) {}
        func sizeThatFits(_ proposal: ProposedViewSize, uiView: V, context: Context) -> CGSize? { size }
    }

    @Test func aFieldTellsWhatIsTypedAndCanRefuseIt() {
        let field = UITextField(frame: .zero), ear = Ear()
        (field.placeholder, field.font, field.delegate, field.keyboardType) = ("Name", .systemFont(ofSize: 10), ear, .emailAddress)
        field.addTarget(ear, action: Selector(Ear.changed(_:)), for: .editingChanged)
        let screen = Screen { Shown(view: field, size: CGSize(width: 200, height: 40)) }
        func shown() -> RecordingBackend.Node { screen.all.first { $0.name == "textfield" }! }
        #expect(shown().attributes["placeholder"] as? String == "Name" && shown().attributes["contentType"] as? String == "email" && shown().place.midY == 200)
        screen.send("textfield", "onEditBegin")
        #expect(field.isFirstResponder && field.isEditing)
        screen.send("textfield", "onChange", ["text": "Anna"])
        screen.send("textfield", "onChange", ["text": "Anja"])
        #expect(field.text == "Anja" && shown().attributes["value"] as? String == "Anja")
        ear.refuses = { $0 == "!" }
        screen.send("textfield", "onChange", ["text": "Anja!"])
        // The engine has what was typed until it is told otherwise.
        #expect(field.text == "Anja" && shown().attributes["value"] as? String == "Anja" && screen.backend.allAnimated.isEmpty)
        screen.send("textfield", "onReturn")
        #expect(ear.heard == ["begin", "0,0 Anna", "now Anna", "2,1 j", "now Anja", "4,0 !", "end"] && !field.isFirstResponder)
        field.text = "other"
        #expect(shown().attributes["value"] as? String == "other" && ear.heard.count == 7)
    }
    @Test func theAppGivesAndTakesTheKeyboard() {
        let first = UITextField(frame: .zero), second = UITextField(frame: .zero)
        second.isSecureTextEntry = true
        let screen = Screen { VStack { Shown(view: first, size: CGSize(width: 100, height: 20)); Shown(view: second, size: CGSize(width: 100, height: 20)) } }
        func focused() -> [Bool?] { screen.all.filter { $0.name == "textfield" }.map { $0.attributes["focused"] as? Bool } }
        _ = screen.all
        first.becomeFirstResponder()
        #expect(focused() == [true, false])
        second.becomeFirstResponder()
        #expect(focused() == [false, true] && !first.isEditing)
        #expect(UIApplication.shared.sendAction(Selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil))
        #expect(focused() == [false, false])
        var ended = false
        UIWindow._endEditing = { ended = true }
        // That of a SwiftUI view.
        UIApplication.shared.sendAction(Selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        #expect(ended)
    }
    @Test func aPageIsEditedByTheUserAndTheApp() {
        let page = UITextView(frame: .zero), ear = Ear()
        (page.text, page.font, page.delegate) = ("one two", .systemFont(ofSize: 10), ear)
        let screen = Screen { Shown(view: page) }
        func shown() -> RecordingBackend.Node { screen.all.first { $0.name == "textview" }! }
        #expect(shown().place == CGRect(x: 5, y: 8, width: 190, height: 384))
        screen.send("textview", "onEditBegin")
        screen.send("textview", "onSelectionChange", ["text": "one two", "selectionStart": 3, "selectionEnd": 3])
        page.insertText(",")
        #expect(page.text == "one, two" && page.selectedRange == NSRange(location: 4, length: 0) && shown().attributes["selection"] as? [Double] == [4, 4])
        page.deleteBackward()
        #expect(page.text == "one two" && ear.heard == ["begin", "at 3", "one, two", "one two"])
        page.selectedRange = NSRange(location: 4, length: 30)
        #expect(page.selectedRange == NSRange(location: 4, length: 3) && shown().attributes["selection"] as? [Double] == [4, 7])
        page.insertText("👩‍👩‍👧"); page.deleteBackward()
        #expect(page.text == "one ")
    }
    @Test func aPageThatIsOnlyReadKeepsItsStyles() {
        let page = UITextView(frame: .zero)
        page.attributedText = NSAttributedString(string: "red", attributes: [.font: UIFont.systemFont(ofSize: 20), .foregroundColor: UIColor.red])
        page.isEditable = false
        let screen = Screen { Shown(view: page) }
        #expect(!screen.all.contains { $0.name == "textview" } && screen.text("red") == CGRect(x: 5, y: 8, width: 30, height: 20))
        // One that does not scroll is as high as it needs.
        page.isScrollEnabled = false
        #expect(page.sizeThatFits(CGSize(width: 30, height: 1000)).height == 56)
    }
    @Test func whatIsLargerThanItsPlaceScrolls() {
        let view = UIScrollView(frame: .zero), ear = Ear(), inside = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 900))
        inside.backgroundColor = .red
        view.addSubview(inside)
        (view.contentSize, view.delegate, view.contentInset.top) = (CGSize(width: 100, height: 900), ear, 10)
        let screen = Screen { Shown(view: view, size: CGSize(width: 100, height: 300)) }
        func scrolls() -> [RecordingBackend.Node] { screen.all.filter { $0.name == "scroll" } }
        #expect(scrolls().count == 1 && scrolls()[0].children[0].frame.size == CGSize(width: 100, height: 910) && scrolls()[0].attributes["horizontal"] as? Bool == false)
        screen.send("scroll", "onDragStart", [:])
        screen.send("scroll", "onScroll", ["x": 0, "y": 60])
        screen.send("scroll", "onDragEnd", ["velocityX": 0, "velocityY": -300])
        screen.send("scroll", "onScrollEnd", [:])
        #expect(ear.heard == ["0,50", "thrown", "rests"] && view.bounds.origin.y == 50)
        ear.heard = []
        view.setContentOffset(CGPoint(x: 0, y: 200), animated: true)
        #expect(scrolls()[0].attributes["contentOffsetY"] as? Double == 210 && scrolls()[0].attributes["contentOffsetAnimated"] as? Bool == true && ear.heard.isEmpty)
        screen.send("scroll", "onScroll", ["x": 0, "y": 210])
        screen.send("scroll", "onScrollEnd", [:])
        #expect(ear.heard == ["0,200", "there"])
        view.scrollRectToVisible(CGRect(x: 0, y: 800, width: 10, height: 50), animated: false)
        #expect(view.contentOffset.y == 550)
        // To the sides as well it stands in one that goes up and down.
        view.contentSize.width = 400
        #expect(scrolls().count == 2 && scrolls()[1].attributes["horizontal"] as? Bool == true)
    }

    // MARK: Presenting

    private final class Dismissed: NSObject, UIAdaptivePresentationControllerDelegate {
        var count = 0
        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { count += 1 }
    }
    @Test func aControllerIsShownOverTheApp() throws {
        let screen = Screen(CGSize(width: 400, height: 800)) { Text(verbatim: "app") }, root = try #require(UIApplication.shared.keyWindow?.rootViewController)
        _ = screen.all
        let first = UIHostingController(rootView: Text(verbatim: "first")), second = UIHostingController(rootView: Text(verbatim: "second")), ear = Dismissed()
        first.presentationController?.delegate = ear
        var isThere = false
        root.present(first, animated: true) { isThere = true }
        #expect(screen.has("first") && screen.has("app") && isThere && root.presentedViewController === first && first.presentingViewController === root)
        second.modalPresentationStyle = .fullScreen
        first.present(second, animated: true)
        #expect(screen.has("second"))
        second.dismiss(animated: true)
        screen.settle()
        #expect(!screen.has("second") && screen.has("first") && first.presentedViewController == nil)
        root.dismiss(animated: true)
        screen.settle()
        #expect(!screen.has("first") && ear.count == 0)
    }
    @Test func anAlertOfUIKitAsks() {
        let screen = Screen(CGSize(width: 400, height: 800)) { Text(verbatim: "app") }, alert = UIAlertController(title: "Name it", message: "Anything", preferredStyle: .alert)
        var chosen: [String] = []
        alert.addTextField { $0.placeholder = "Name" }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Save", style: .default) { _ in chosen.append(alert.textFields![0].text!) })
        _ = screen.all
        UIApplication.shared.keyWindow?.rootViewController?.present(alert, animated: true)
        #expect(screen.has("Name it") && screen.has("Anything"))
        screen.send("textfield", "onChange", ["text": "Rex"])
        screen.send("onTap", to: "Save")
        screen.settle()
        #expect(chosen == ["Rex"] && !screen.has("Name it") && UIApplication.shared.keyWindow?.rootViewController?.presentedViewController == nil)
    }
}
