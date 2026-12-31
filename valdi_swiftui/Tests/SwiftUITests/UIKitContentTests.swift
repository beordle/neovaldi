import Foundation
import Testing
@testable import CoreGraphics
@testable import SwiftUI
@testable import UIKit

/// What views of UIKit draw of what SwiftUI has: writing, pictures, symbols and glass.
@MainActor @Suite struct UIKitContentTests {
    /// Shows a view that is made once, and changes it.
    private struct Shown: UIViewRepresentable {
        var isSized = true
        let make: () -> UIView
        func makeUIView(context: Context) -> UIView { make() }
        func updateUIView(_ view: UIView, context: Context) {}
        func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIView, context: Context) -> CGSize? { isSized ? CGSize(width: 200, height: 400) : nil }
    }
    private func label(_ text: String, size: CGFloat = 10, _ change: (UILabel) -> Void = { _ in }) -> UILabel {
        let label = UILabel()
        (label.text, label.font) = (text, .systemFont(ofSize: size))
        change(label)
        return label
    }
    private func screen(_ view: UIView) -> Screen { Screen { Shown { view } } }
    /// In a view that is as large as the window.
    private func screen(_ views: [(UIView, CGRect)]) -> Screen {
        screen { root in for (view, frame) in views { view.frame = frame; root.addSubview(view) } }
    }
    private func screen(_ fill: @escaping (UIView) -> Void) -> Screen {
        Screen { Shown { let root = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 400)); fill(root); return root } }
    }
    private func glass(_ screen: Screen) -> [RecordingBackend.Node] { screen.all.filter { $0.name == "LiquidGlassView" } }

    /// Some of the views have another default than what they come from: a label ends at its edge, and neither it nor a picture takes a touch.
    @Test func whatAViewIsBeforeAnythingIsSaidOfIt() {
        for (view, clips, isTouched) in [(UIView(), false, true), (UILabel(), true, false), (UILabel(frame: CGRect(x: 0, y: 0, width: 9, height: 9)), true, false), (UIImageView(), false, false), (UIImageView(image: nil), false, false),
                                         (UIVisualEffectView(effect: nil), false, true), (UIStackView(), false, true)] {
            #expect(view.clipsToBounds == clips && view.isUserInteractionEnabled == isTouched, "\(type(of: view))")
        }
        let badged = label("four")
        badged.addSubview(UIView(frame: CGRect(x: 90, y: -5, width: 20, height: 20)))
        func cuts(_ screen: Screen) -> Bool { screen.all.contains { $0.attributes["slowClipping"] as? Bool == true && $0.children.contains { $0.frame.origin == CGPoint(x: 90, y: -5) } } }
        #expect(cuts(screen([(badged, CGRect(x: 0, y: 0, width: 100, height: 20))])))
        badged.clipsToBounds = false
        #expect(!cuts(screen([(badged, CGRect(x: 0, y: 0, width: 100, height: 20))])))
    }

    // MARK: Writing

    /// A letter is half as wide as the font is high here.
    @Test func aLabelWritesWhereItIsTold() {
        let box = CGRect(x: 20, y: 40, width: 100, height: 60)
        for (alignment, x) in [(NSTextAlignment.left, CGFloat(20)), (.natural, 20), (.center, 60), (.right, 100)] {
            let place = screen([(label("four") { $0.textAlignment = alignment }, box)]).text("four")
            #expect(place.minX == x && place.midY == 70 && place.width == 20, "\(alignment)")
        }
        // The language goes from the right, and left is left.
        let mirrored = Screen { Shown { let root = UIView(), one = label("four"), two = label("left") { $0.textAlignment = .left }; (one.frame, two.frame) = (box, box.offsetBy(dx: 0, dy: 100)); root.addSubview(one); root.addSubview(two); return root }.environment(\.layoutDirection, .rightToLeft) }
        #expect(mirrored.text("four").minX == 100 && mirrored.text("left").minX == 20)
    }
    @Test func whatIsSaidAroundALabelStaysOutside() {
        let screen = Screen { Shown { let root = UIView(); let one = label("four"); one.frame = CGRect(x: 0, y: 0, width: 100, height: 20); root.addSubview(one); return root }.font(.system(size: 40)).foregroundStyle(.red).textCase(.uppercase).lineLimit(3) }
        #expect(screen.text("four").width == 20)
    }
    @Test func aLabelIsAsLargeAsItsText() {
        let one = label("four"), many = label("eight by") { $0.numberOfLines = 0 }
        let screen = screen([(one, .zero), (many, .zero)])
        defer { withExtendedLifetime(screen) {} }
        #expect(one.intrinsicContentSize.width == 20 && one.sizeThatFits(CGSize(width: 5, height: 5)).width == 20)
        // A width that it is given is that of its lines.
        let fitted = many.sizeThatFits(CGSize(width: 30, height: 0)), whole = many.sizeThatFits(.zero)
        #expect(fitted.width <= 30 && fitted.height >= whole.height * 2 && whole.width == 40)
        many.preferredMaxLayoutWidth = 30
        #expect(many.intrinsicContentSize.height == fitted.height)
        #expect(label("four").textRect(forBounds: CGRect(x: 0, y: 0, width: 100, height: 100), limitedToNumberOfLines: 1).width == 20)
    }
    @Test func labelsStandInAStack() {
        let screen = screen { root in
            let stack = UIStackView(arrangedSubviews: [self.label("one"), self.label("three")])
            (stack.axis, stack.spacing, stack.alignment, stack.translatesAutoresizingMaskIntoConstraints) = (.vertical, 8, .center, false)
            root.addSubview(stack)
            NSLayoutConstraint.activate([stack.centerXAnchor.constraint(equalTo: root.centerXAnchor), stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 10)])
        }
        let (one, three) = (screen.text("one"), screen.text("three"))
        #expect(abs(one.midX - 100) <= 0.5 && abs(three.midX - 100) <= 0.5 && three.width == 25 && three.minY - one.maxY >= 8)
        #expect(one.minY >= 10)
    }
    /// A text that wraps makes the views below it move down.
    @Test func aLabelBetweenConstraintsWrapsAndGrows() {
        let long = label("aa bb cc dd ee ff") { $0.numberOfLines = 0 }, below = UIView()
        below.backgroundColor = UIColor(red: 1, green: 0, blue: 0, alpha: 1)
        let screen = screen { root in
            for view in [long, below] { view.translatesAutoresizingMaskIntoConstraints = false; root.addSubview(view) }
            NSLayoutConstraint.activate([
                long.topAnchor.constraint(equalTo: root.topAnchor), long.leadingAnchor.constraint(equalTo: root.leadingAnchor), long.widthAnchor.constraint(equalToConstant: 40),
                below.topAnchor.constraint(equalTo: long.bottomAnchor), below.leadingAnchor.constraint(equalTo: root.leadingAnchor), below.widthAnchor.constraint(equalToConstant: 5), below.heightAnchor.constraint(equalToConstant: 5),
            ])
        }
        let before = screen.boxes(Color(red: 1, green: 0, blue: 0))[0].minY
        #expect(before == long.frame.height && long.frame.height >= 30)
        long.text = "aa"
        screen.session.update()
        #expect(screen.boxes(Color(red: 1, green: 0, blue: 0))[0].minY < before)
    }
    @Test func aRepresentedLabelIsNoLargerThanItsText() {
        #expect(Screen { Shown(isSized: false) { label("four") }.fixedSize().background(Color(red: 1, green: 0, blue: 0)) }.boxes(Color(red: 1, green: 0, blue: 0))[0].width == 20)
    }
    @Test func aLineThatIsTooLongEndsAsItIsSaid() {
        func texts(_ mode: NSLineBreakMode, _ lines: Int = 1) -> [String] {
            screen([(label("abcdefgh ijkl") { ($0.lineBreakMode, $0.numberOfLines) = (mode, lines) }, CGRect(x: 0, y: 0, width: 40, height: 12))]).texts
        }
        #expect(texts(.byTruncatingHead).joined().hasPrefix("…") && texts(.byTruncatingMiddle).joined().contains("…") && texts(.byClipping) == ["abcdefgh ijkl"])
        #expect(!texts(.byWordWrapping).joined().contains("…") && !texts(.byCharWrapping).joined().contains("…"))
        #expect(texts(.byWordWrapping).joined().hasPrefix("abcdefgh"))
    }
    @Test func paragraphsStandAsTheirStyleSays() {
        let style = NSMutableParagraphStyle()
        (style.firstLineHeadIndent, style.headIndent, style.tailIndent, style.lineSpacing, style.paragraphSpacing) = (15, 5, -10, 4, 20)
        let text = NSAttributedString(string: "aa bb cc\ndd", attributes: [.font: UIFont.systemFont(ofSize: 10), .paragraphStyle: style])
        let screen = screen([(label("") { ($0.numberOfLines, $0.attributedText) = (0, text) }, CGRect(x: 0, y: 0, width: 50, height: 200))])
        let lines = screen.all.filter { ($0.attributes["value"] as? String).map { !$0.isEmpty } ?? false }.map(\.place)
        // 25 points for the first line, and 35 for the next: "aa bb", "cc", "dd".
        #expect(lines.map(\.minX) == [15, 5, 15])
        let (within, between) = (lines[1].minY - lines[0].minY, lines[2].minY - lines[1].minY)
        #expect(abs(between - within - 20) < 0.01)
        style.alignment = .justified
        let wide = self.screen([(label("") { ($0.numberOfLines, $0.attributedText) = (0, NSAttributedString(string: "aa bb cc", attributes: [.font: UIFont.systemFont(ofSize: 10), .paragraphStyle: style])) }, CGRect(x: 0, y: 0, width: 52, height: 200))])
        // The first line reaches to its end, from 15 to 42: its last word is 10 wide.
        #expect(wide.all.first { ($0.attributes["value"] as? String)?.hasPrefix("bb") == true }?.place.minX == 32)
    }
    @Test func aStackIsAsHighAsItsTextsAreInItsWidth() {
        let stack = UIStackView(arrangedSubviews: [label("one", size: 10), label("aaaa bbbb cccc", size: 10) { $0.numberOfLines = 0 }])
        stack.axis = .vertical
        // Something that shows views measures their texts.
        let shown = screen(UIView())
        defer { withExtendedLifetime(shown) {} }
        // The second one has two lines in a width of 50, and one line where it may be as wide as it likes.
        #expect(stack._fit(50).height.length == 3 * stack._fit(nil).height.length / 2)
        #expect(stack._fit(nil).width.length == 70 && stack._fit(nil).height.length >= 20)
    }
    @Test func attributesMayStandSideBySide() {
        let text = NSMutableAttributedString(string: "one two", attributes: [.font: UIFont.systemFont(ofSize: 16), .foregroundColor: UIColor.black, .paragraphStyle: NSParagraphStyle()])
        let (last, style) = (NSRange(location: 4, length: 3), NSMutableParagraphStyle())
        style.alignment = .right
        text.addAttribute(.font, value: UIFont.boldSystemFont(ofSize: 16), range: last)
        text.addAttribute(.foregroundColor, value: UIColor.white, range: last)
        text.addAttribute(.paragraphStyle, value: style, range: last)
        text.append(NSAttributedString(string: "!", attributes: [.font: UIFont.boldSystemFont(ofSize: 16), .foregroundColor: UIColor.white, .paragraphStyle: style]))
        var parts: [Int] = []
        text.enumerateAttributes(in: NSRange(location: 0, length: 8), options: []) { _, range, _ in parts.append(range.length) }
        // Equal ones are one part.
        #expect(parts == [4, 4])
    }
    @Test func partsOfATextHaveTheirOwnLook() {
        let text = NSMutableAttributedString(string: "red big")
        text.addAttribute(.foregroundColor, value: UIColor.red, range: NSRange(location: 0, length: 3))
        text.addAttributes([.font: UIFont.boldSystemFont(ofSize: 20), .underlineStyle: NSUnderlineStyle.single.rawValue], range: NSRange(location: 4, length: 3))
        let one = label("") { $0.attributedText = text }
        #expect(screen([(one, CGRect(x: 0, y: 0, width: 200, height: 40))]).text("big").width == 30)
        #expect(one.text == "red big" && one.textColor == .red)
    }
    @Test func aSmallerTextKeepsWhereItSays() {
        let fitted = screen([(label("eightlet", size: 20) { ($0.adjustsFontSizeToFitWidth, $0.minimumScaleFactor) = (true, 0.25) }, CGRect(x: 0, y: 0, width: 40, height: 40))])
        #expect(fitted.text("eightlet").width <= 40)
    }

    // MARK: Pictures

    @Test func aPictureFillsAsItsModeSays() {
        let image = UIImage(cgImage: CGImage(width: 20, height: 10, []))
        func place(_ mode: UIView.ContentMode) -> CGRect {
            let view = UIImageView(image: image)
            view.contentMode = mode
            let screen = screen([(view, CGRect(x: 10, y: 10, width: 100, height: 100))])
            return screen.all.first { $0.attributes["externalTextureId"] != nil || $0.name == "ExternalTextureView" }!.place
        }
        #expect(UIImageView(image: image).frame.size == CGSize(width: 20, height: 10))
        #expect(place(.scaleToFill) == CGRect(x: 10, y: 10, width: 100, height: 100))
        #expect(place(.scaleAspectFit) == CGRect(x: 10, y: 35, width: 100, height: 50))
        #expect(place(.scaleAspectFill) == CGRect(x: -40, y: 10, width: 200, height: 100))
        #expect(place(.center) == CGRect(x: 50, y: 55, width: 20, height: 10))
        #expect(place(.topLeft) == CGRect(x: 10, y: 10, width: 20, height: 10))
        #expect(place(.bottomRight) == CGRect(x: 90, y: 100, width: 20, height: 10))
    }
    @Test func aSymbolIsAsLargeAsItsConfiguration() {
        let small = UIImage(systemName: "star", withConfiguration: UIImage.SymbolConfiguration(pointSize: 10))!, large = UIImage(systemName: "star", withConfiguration: UIImage.SymbolConfiguration(pointSize: 30))!
        #expect(abs(large.size.width / small.size.width - 3) < 0.05)
        #expect(UIImage(systemName: "no such symbol") == nil)
        let view = UIImageView(image: large)
        view.contentMode = .center
        let drawn = screen([(view, CGRect(x: 0, y: 0, width: 100, height: 100))])
        #expect(drawn.all.count > 3)
        #expect(large.isSymbolImage && small.withConfiguration(UIImage.SymbolConfiguration(pointSize: 30)).size == large.size)
    }
    @Test func aFilmShowsOnePictureAfterAnother() {
        let pictures = (1...3).map { UIImage(cgImage: CGImage(width: $0 * 10, height: 10, [])) }, view = UIImageView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        (view.animationImages, view.animationDuration, view.animationRepeatCount) = (pictures, 3, 1)
        view.startAnimating()
        func width() -> Double? { if case .picture(let shown)? = view._contents()?.contents { Double(shown.image.size.width) } else { nil } }
        #expect(view.isAnimating && width() == 10)
        for (time, expected) in [(10.0, 10.0), (11.5, 20), (12.5, 30)] { view._display(at: time); #expect(width() == expected) }
        view._display(at: 13.1)
        #expect(!view.isAnimating && width() == nil)
    }

    // MARK: Glass

    @Test func glassHasTheShapeOfItsView() {
        func radius(_ change: (UIVisualEffectView) -> Void) -> Double? {
            let view = UIVisualEffectView(effect: UIGlassEffect())
            change(view)
            let screen = screen([(view, CGRect(x: 10, y: 20, width: 80, height: 40))]), panes = glass(screen)
            #expect(panes.count == 1 && panes.first?.place == CGRect(x: 10, y: 20, width: 80, height: 40))
            return panes.first?.attributes["borderRadius"] as? Double
        }
        // The same as SwiftUI's.
        let own = Screen { Color.clear.frame(width: 80, height: 40).glassEffect() }
        #expect(radius { _ in } == glass(own)[0].attributes["borderRadius"] as? Double)
        #expect(radius { $0.layer.cornerRadius = 12 } == 12)
        #expect(radius { $0.cornerConfiguration = .corners(radius: .fixed(7)) } == 7)
    }
    @Test func whatStandsInGlassIsOverIt() {
        let view = UIVisualEffectView(effect: UIGlassEffect(style: .clear)), text = label("on glass")
        text.frame = CGRect(x: 4, y: 4, width: 60, height: 20)
        view.contentView.addSubview(text)
        let screen = screen([(view, CGRect(x: 10, y: 20, width: 80, height: 40))]), all = screen.all
        #expect(all.firstIndex { $0.name == "LiquidGlassView" }! < all.firstIndex { $0.attributes["value"] as? String == "on glass" }!)
        // Without its effect it is a view like others.
        view.effect = nil
        screen.session.update()
        #expect(glass(screen).isEmpty && screen.texts.contains("on glass"))
    }
    @Test func glassInAContainerFlowsTogether() {
        for (spacing, joins) in [(CGFloat(20), true), (5, false)] {
            let effect = UIGlassContainerEffect()
            effect.spacing = spacing
            let container = UIVisualEffectView(effect: effect)
            for index in 0..<2 {
                let view = UIVisualEffectView(effect: UIGlassEffect())
                view.frame = CGRect(x: CGFloat(index) * 50, y: 0, width: 40, height: 40)
                container.contentView.addSubview(view)
            }
            let shown = screen([(container, CGRect(x: 10, y: 20, width: 150, height: 40))])
            let panes = glass(shown)
            #expect(panes.count == 2 && (panes[0].attributes["mergeGroup"] != nil) == joins)
            #expect(panes.map(\.place.minX) == [10, 60])
        }
    }
    @Test func aBlurIsTheMaterialOfThatName() {
        func look(_ screen: Screen) -> [String: String] { glass(screen).first.map { $0.attributes.filter { !["left", "top", "position"].contains($0.key) }.mapValues { "\($0)" } } ?? [:] }
        let view = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterialDark))
        let own = Screen { Color.clear.frame(width: 80, height: 40).background(.thinMaterial).environment(\.colorScheme, .dark) }
        let blur = look(screen([(view, CGRect(x: 0, y: 0, width: 80, height: 40))]))
        #expect(!blur.isEmpty && blur == look(own))
    }

    // MARK: Motion, reading, letting go

    @Test func changesInAnAnimationMove() {
        let box = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
        box.backgroundColor = UIColor(red: 1, green: 0, blue: 0, alpha: 1)
        let screen = screen([(box, box.frame)])
        var isDone = false
        #expect(screen.animates { box.frame.origin.x = 30 }.isEmpty)
        #expect(screen.animates { UIView.animate(withDuration: 0.3) { box.frame.origin.x = 60 } completion: { isDone = $0 } }.contains { $0.hasSuffix(".left") })
        #expect(!isDone)
        screen.settle()
        #expect(isDone && screen.boxes(Color(red: 1, green: 0, blue: 0))[0].minX == 60)
        #expect(screen.animates { UIView.animate(withDuration: 1) { UIView.performWithoutAnimation { box.frame.origin.x = 0 } } }.isEmpty)
        #expect(!screen.animates { UIView.animate(.spring) { box.alpha = 0.5 } }.isEmpty)
    }
    @Test func aScreenReaderHearsWhatTheViewsSay() {
        final class Counter: UIView { var count = 0; override func accessibilityIncrement() { count += 1 }; override func accessibilityDecrement() { count -= 1 } }
        let counter = Counter(), hidden = label("hidden"), title = label("title") { $0.accessibilityTraits = .header }, picture = UIImageView(image: UIImage(systemName: "star"))
        (counter.isAccessibilityElement, counter.accessibilityLabel, counter.accessibilityValue, counter.accessibilityTraits) = (true, "count", "three", .adjustable)
        hidden.accessibilityElementsHidden = true
        (picture.isAccessibilityElement, picture.accessibilityLabel) = (true, "a star")
        let screen = screen([(counter, CGRect(x: 0, y: 0, width: 30, height: 30)), (hidden, CGRect(x: 0, y: 40, width: 50, height: 20)), (title, CGRect(x: 0, y: 60, width: 50, height: 20)), (picture, CGRect(x: 0, y: 80, width: 50, height: 20))])
        func named(_ name: String) -> RecordingBackend.Node? { screen.all.first { $0.attributes["accessibilityLabel"] as? String == name } }
        #expect(named("count")?.attributes["accessibilityValue"] as? String == "three" && named("title")?.attributes["accessibilityCategory"] as? String == "header")
        #expect(named("a star")?.attributes["accessibilityCategory"] as? String == "image")
        #expect(screen.all.first { $0.attributes["value"] as? String == "hidden" }?.isRead == false)
        _ = screen.session.perform(.increment, on: named("count")!.id, index: 0)
        #expect(counter.count == 1)
    }
    @Test func aClosedWindowLetsItsViewsGo() async {
        final class Held: UIVisualEffectView { deinit { MainActor.assumeIsolated { Self.ended += 1 } }; nonisolated(unsafe) static var ended = 0 }
        Held.ended = 0
        do {
            let screen = screen { root in
                let container = Held(effect: UIGlassContainerEffect()), glass = Held(effect: UIGlassEffect()), text = self.label("held"), picture = UIImageView(image: UIImage(systemName: "star"))
                (text.isAccessibilityElement, text.accessibilityValue, picture.isAccessibilityElement) = (true, "value", true)
                container.frame = CGRect(x: 0, y: 0, width: 100, height: 100); glass.frame = CGRect(x: 0, y: 0, width: 50, height: 50); text.frame = glass.frame; picture.frame = glass.frame
                container.contentView.addSubview(glass)
                [text, picture].forEach(glass.contentView.addSubview)
                root.addSubview(container)
            }
            #expect(screen.texts.contains("held"))
            // It is let go with a finger on it.
            let root = screen.all.first { $0.attributes["onTouch"] != nil }!
            screen.session.event(element: root.id, name: "onTouch", arguments: "[{\"state\":0,\"x\":10,\"y\":10,\"eventTime\":1,\"pointerCount\":1,\"pointerLocations\":[{\"pointerId\":0,\"x\":10,\"y\":10}]}]")
        }
        for _ in 0..<5 { await Task.yield() }
        #expect(Held.ended == 2)
    }
}
