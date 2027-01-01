import CoreGraphics
@testable import UIKit
import Testing

/// Views in a view of 300 by 200, and where their constraints put them.
@MainActor struct AutoLayoutTests {
    /// As large as it is told, with writing in it if it has a line.
    private final class Block: UIView {
        var size: CGSize { didSet { invalidateIntrinsicContentSize() } }
        var line: CGFloat?
        init(_ width: CGFloat = UIView.noIntrinsicMetric, _ height: CGFloat = UIView.noIntrinsicMetric, line: CGFloat? = nil) {
            (size, self.line) = (CGSize(width: width, height: height), line)
            super.init(frame: .zero)
        }
        override var intrinsicContentSize: CGSize { size }
        override var _baselines: (fromTop: CGFloat, fromBottom: CGFloat)? { line.map { ($0, size.height - $0) } }
    }
    private let home = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
    private func put(_ views: UIView..., in place: UIView? = nil) {
        for view in views {
            view.translatesAutoresizingMaskIntoConstraints = false
            (place ?? home).addSubview(view)
        }
    }

    @Test func edgesAndLengths() {
        let one = UIView(), two = UIView()
        put(one, two)
        NSLayoutConstraint.activate([
            one.leadingAnchor.constraint(equalTo: home.leadingAnchor, constant: 10), one.topAnchor.constraint(equalTo: home.topAnchor, constant: 20),
            one.widthAnchor.constraint(equalTo: home.widthAnchor, multiplier: 0.5, constant: -10), one.heightAnchor.constraint(equalToConstant: 30),
            two.leftAnchor.constraint(equalTo: one.rightAnchor, constant: 5), two.trailingAnchor.constraint(equalTo: home.trailingAnchor, constant: -5),
            two.centerYAnchor.constraint(equalTo: one.centerYAnchor), two.heightAnchor.constraint(equalTo: two.widthAnchor, multiplier: 0.5),
        ])
        home.layoutIfNeeded()
        #expect(one.frame == CGRect(x: 10, y: 20, width: 140, height: 30) && two.frame == CGRect(x: 155, y: 0, width: 140, height: 70), "\(one.frame) \(two.frame)")
        home.frame.size.width = 400
        home.layoutIfNeeded()
        #expect(one.frame.width == 190 && two.frame.minX == 205 && two.frame.width == 190)
        // Another constant, and one constraint less.
        one.constraints[0].constant = 50
        #expect(!one.hasAmbiguousLayout)
        home.layoutIfNeeded()
        #expect(one.frame.height == 50)
        let width = home.constraints.first { $0.secondAttribute == .width && $0.firstItem === one }!
        width.isActive = false
        #expect(one.hasAmbiguousLayout && one.widthAnchor.hasAmbiguousLayout && !one.heightAnchor.hasAmbiguousLayout)
        #expect(Set(two.constraintsAffectingLayout(for: .vertical).map(\.firstAttribute)) == [.centerY, .height, .top, .trailing, .left, .leading])
    }
    @Test func theItemsOfAConstraintAreInOneView() {
        let one = UIView(), two = UIView(), inside = UIView()
        put(one, two)
        put(inside, in: one)
        let far = inside.topAnchor.constraint(equalTo: two.topAnchor), near = inside.topAnchor.constraint(equalTo: one.topAnchor), own = inside.widthAnchor.constraint(equalToConstant: 5)
        NSLayoutConstraint.activate([far, near, own])
        #expect(home.constraints == [far] && one.constraints == [near] && inside.constraints == [own] && far.isActive)
        // With a view go those around it that are about what is in it.
        one.removeFromSuperview()
        #expect(home.constraints.isEmpty && !far.isActive && near.isActive && own.isActive)
        #expect(near.firstAnchor.item === inside && near.secondAnchor?.name.hasSuffix("top") == true && own.secondAnchor == nil && own.secondAttribute == .notAnAttribute)
    }
    @Test func theInteriorOfAView() {
        // Constraints inside of a view that itself has a frame, and one from there to the outside.
        let box = UIView(frame: CGRect(x: 40, y: 30, width: 100, height: 100)), dot = UIView(), beside = UIView()
        home.addSubview(box)
        put(dot, in: box)
        put(beside)
        NSLayoutConstraint.activate([
            dot.centerXAnchor.constraint(equalTo: box.centerXAnchor), dot.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -10), dot.widthAnchor.constraint(equalToConstant: 20),
            dot.heightAnchor.constraint(equalTo: dot.widthAnchor),
            beside.leadingAnchor.constraint(equalTo: dot.trailingAnchor), beside.topAnchor.constraint(equalTo: dot.topAnchor), beside.widthAnchor.constraint(equalToConstant: 7), beside.heightAnchor.constraint(equalToConstant: 7),
        ])
        home.layoutIfNeeded()
        #expect(dot.frame == CGRect(x: 40, y: 70, width: 20, height: 20) && beside.frame.origin == CGPoint(x: 100, y: 100))
        // It scrolls: what is in it stays where it is in its coordinates.
        box.bounds.origin.y = 15
        home.setNeedsLayout()
        beside.constraints[0].constant = 8
        home.layoutIfNeeded()
        #expect(dot.frame.minY == 70 && beside.frame.width == 8)
        // A share of a line is one within the view around.
        let half = UIView()
        put(half, in: box)
        NSLayoutConstraint(item: half, attribute: .leading, relatedBy: .equal, toItem: box, attribute: .trailing, multiplier: 0.25, constant: 0).isActive = true
        home.layoutIfNeeded()
        #expect(half.frame.minX == 25)
    }
    @Test func autoresizingGoesTogetherWithConstraints() {
        let middle = UIView(frame: CGRect(x: 50, y: 50, width: 200, height: 100)), beside = UIView()
        middle.autoresizingMask = [.flexibleWidth, .flexibleTopMargin, .flexibleBottomMargin]
        home.addSubview(middle)
        put(beside)
        NSLayoutConstraint.activate([beside.trailingAnchor.constraint(equalTo: middle.trailingAnchor), beside.topAnchor.constraint(equalTo: middle.bottomAnchor)])
        home.layoutIfNeeded()
        #expect(beside.frame.maxX == 250 && beside.frame.minY == 150)
        // The view around both is laid out by constraints, and gets another size only by them.
        let outer = UIView(frame: CGRect(x: 0, y: 0, width: 500, height: 400))
        put(home, in: outer)
        NSLayoutConstraint.activate([home.widthAnchor.constraint(equalToConstant: 340), home.heightAnchor.constraint(equalToConstant: 260), home.topAnchor.constraint(equalTo: outer.topAnchor), home.leftAnchor.constraint(equalTo: outer.leftAnchor)])
        outer.layoutIfNeeded()
        #expect(middle.frame == CGRect(x: 50, y: 80, width: 240, height: 100) && beside.frame.maxX == 290 && beside.frame.minY == 180, "\(middle.frame) \(beside.frame)")
        home.translatesAutoresizingMaskIntoConstraints = true
    }

    // MARK: What gives way

    @Test func prioritiesDecide() {
        let one = Block(200, 20), two = Block(200, 20)
        put(one, two)
        NSLayoutConstraint.activate([one.leftAnchor.constraint(equalTo: home.leftAnchor), two.leftAnchor.constraint(equalTo: one.rightAnchor), two.rightAnchor.constraint(equalTo: home.rightAnchor)])
        two.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        home.layoutIfNeeded()
        #expect(one.frame.width == 200 && two.frame.width == 100 && one.frame.height == 20)
        one.setContentCompressionResistancePriority(UILayoutPriority(100), for: .horizontal)
        home.layoutIfNeeded()
        #expect(one.frame.width == 100 && two.frame.width == 200)
        // Too much room: the one that minds less gets it.
        (one.size.width, two.size.width) = (50, 50)
        one.setContentHuggingPriority(UILayoutPriority(251), for: .horizontal)
        home.layoutIfNeeded()
        #expect(one.frame.width == 50 && two.frame.width == 250)
        // A wish holds up to where a rule begins.
        let wish = two.widthAnchor.constraint(equalToConstant: 100)
        wish.priority = .defaultHigh
        let least = two.widthAnchor.constraint(greaterThanOrEqualToConstant: 150)
        NSLayoutConstraint.activate([wish, least])
        home.layoutIfNeeded()
        #expect(two.frame.width == 150 && one.frame.width == 150)
    }
    @Test func whatCannotBeIsLeftOut() {
        let one = UIView()
        put(one)
        NSLayoutConstraint.activate([one.widthAnchor.constraint(equalToConstant: 50), one.leftAnchor.constraint(equalTo: home.leftAnchor, constant: 10), one.rightAnchor.constraint(equalTo: home.rightAnchor)])
        home.layoutIfNeeded()
        #expect(one.frame.minX == 10 && one.frame.width == 50)
        // There is nothing smaller than nothing.
        let two = UIView()
        put(two, in: one)
        NSLayoutConstraint.activate([two.leftAnchor.constraint(equalTo: one.leftAnchor, constant: 40), two.rightAnchor.constraint(equalTo: one.rightAnchor, constant: -40)])
        home.layoutIfNeeded()
        #expect(two.frame.width == 0)
    }
    @Test func baselinesAndMargins() {
        let small = Block(40, 20, line: 15), large = Block(40, 40, line: 30), plain = Block(10, 10)
        put(small, large, plain)
        home.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 5, leading: 12, bottom: 6, trailing: 20)
        NSLayoutConstraint.activate([
            large.topAnchor.constraint(equalTo: home.layoutMarginsGuide.topAnchor), small.firstBaselineAnchor.constraint(equalTo: large.firstBaselineAnchor),
            plain.lastBaselineAnchor.constraint(equalTo: large.lastBaselineAnchor), large.leadingAnchor.constraint(equalTo: home.layoutMarginsGuide.leadingAnchor),
            NSLayoutConstraint(item: small, attribute: .trailing, relatedBy: .equal, toItem: home, attribute: .trailingMargin, multiplier: 1, constant: 0),
            plain.leadingAnchor.constraint(equalToSystemSpacingAfter: large.trailingAnchor, multiplier: 2),
        ])
        home.layoutIfNeeded()
        #expect(large.frame.origin == CGPoint(x: 12, y: 5) && small.frame.minY == 20 && small.frame.maxX == 280 && plain.frame.maxY == 35 && plain.frame.minX == 68)
        #expect(home.layoutMarginsGuide.layoutFrame == CGRect(x: 12, y: 5, width: 268, height: 189))
        // From right to left the start is on the right.
        home._languageIsRightToLeft = true
        home.layoutIfNeeded()
        #expect(large.frame.maxX == 288 && small.frame.minX == 20 && plain.frame.maxX == 232, "\(large.frame) \(small.frame) \(plain.frame)")
        // Whatever the language, a player's buttons stay as they are.
        home.semanticContentAttribute = .playback
        [small, large, plain].forEach { $0.semanticContentAttribute = .playback }
        home.layoutIfNeeded()
        #expect(large.frame.minX == 12)
    }
    @Test func theSafeAreaIsThatOfTheViewAround() {
        let one = UIView()
        put(one)
        home._safeArea = UIEdgeInsets(top: 50, left: 0, bottom: 20, right: 0)
        NSLayoutConstraint.activate([
            one.topAnchor.constraint(equalTo: home.topAnchor, constant: 10), one.bottomAnchor.constraint(equalTo: home.safeAreaLayoutGuide.bottomAnchor),
            one.widthAnchor.constraint(equalTo: home.widthAnchor), one.leftAnchor.constraint(equalTo: home.leftAnchor),
        ])
        home.layoutIfNeeded()
        #expect(one.frame.maxY == 180 && one.safeAreaInsets == UIEdgeInsets(top: 40, left: 0, bottom: 0, right: 0) && one.layoutMargins.top == 48)
        one.insetsLayoutMarginsFromSafeArea = false
        one.preservesSuperviewLayoutMargins = true
        home.layoutMargins = UIEdgeInsets(top: 0, left: 30, bottom: 0, right: 3)
        #expect(one.layoutMargins == UIEdgeInsets(top: 40, left: 30, bottom: 8, right: 8))
        home.frame.size.width = 1000
        #expect(home.readableContentGuide.owningView === home)
        home.layoutIfNeeded()
        #expect(home.readableContentGuide.layoutFrame.width == 672 && abs(home.readableContentGuide.layoutFrame.midX - 513.5) <= 0.5)
    }
    /// A controller adds to what the bars take from its view, as Apple says of it, and the views in that have as much of it as reaches them.
    @Test func aControllerAddsToTheSafeArea() {
        final class Told: UIView { var count = 0; override func safeAreaInsetsDidChange() { count += 1 } }
        let controller = UIViewController(), inside = Told(frame: CGRect(x: 0, y: 60, width: 100, height: 140))
        controller.additionalSafeAreaInsets = UIEdgeInsets(top: 10, left: 4, bottom: 30, right: 0)
        let view = controller.view!
        view.frame = CGRect(x: 0, y: 0, width: 100, height: 200)
        view._safeArea = UIEdgeInsets(top: 50, left: 0, bottom: 20, right: 0)
        view.addSubview(inside)
        #expect(view.safeAreaInsets == UIEdgeInsets(top: 60, left: 4, bottom: 50, right: 0) && inside.safeAreaInsets == UIEdgeInsets(top: 0, left: 4, bottom: 50, right: 0))
        let pinned = UIView()
        pinned.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(pinned)
        NSLayoutConstraint.activate([pinned.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), pinned.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)])
        view.layoutIfNeeded()
        #expect(pinned.frame.minY == 60 && pinned.frame.maxY == 150)
        let before = inside.count
        controller.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 0, bottom: 40, right: 0)
        view.layoutIfNeeded()
        #expect(inside.count == before + 1 && pinned.frame.minY == 50 && pinned.frame.maxY == 140)
        controller.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 0, bottom: 40, right: 0)
        #expect(inside.count == before + 1)
    }
    @Test func guidesAndOffsets() {
        let one = Block(30, 10), two = Block(50, 10), left = UILayoutGuide(), right = UILayoutGuide()
        put(one, two)
        [left, right].forEach(home.addLayoutGuide)
        NSLayoutConstraint.activate([
            left.leadingAnchor.constraint(equalTo: home.leadingAnchor), one.leadingAnchor.constraint(equalTo: left.trailingAnchor), right.leadingAnchor.constraint(equalTo: one.trailingAnchor),
            two.leadingAnchor.constraint(equalTo: right.trailingAnchor), home.trailingAnchor.constraint(equalTo: two.trailingAnchor), left.widthAnchor.constraint(equalTo: right.widthAnchor),
            // Two rooms that are as large as each other, without a guide.
            home.topAnchor.anchorWithOffset(to: one.topAnchor).constraint(equalTo: one.bottomAnchor.anchorWithOffset(to: home.bottomAnchor), multiplier: 3),
        ])
        home.layoutIfNeeded()
        #expect(one.frame == CGRect(x: 110, y: 142.5.rounded(), width: 30, height: 10) || one.frame.minX == 110 && abs(one.frame.minY - 142.5) <= 0.5)
        #expect(two.frame.minX == 250 && right.layoutFrame.width == 110)
        home.removeLayoutGuide(right)
        #expect(!home.constraints.contains { $0.firstItem === right || $0.secondItem === right } && right.owningView == nil)
    }
    @Test func howLargeItWouldBe() {
        let one = Block(100, 40)
        put(one)
        NSLayoutConstraint.activate([
            one.leftAnchor.constraint(equalTo: home.leftAnchor, constant: 10), one.rightAnchor.constraint(equalTo: home.rightAnchor, constant: -10),
            one.topAnchor.constraint(equalTo: home.topAnchor, constant: 5), one.bottomAnchor.constraint(equalTo: home.bottomAnchor, constant: -5),
        ])
        #expect(home.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize) == CGSize(width: 120, height: 50))
        #expect(home.systemLayoutSizeFitting(CGSize(width: 250, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel) == CGSize(width: 250, height: 50))
        #expect(home.frame.size == CGSize(width: 300, height: 200) && one.systemLayoutSizeFitting(.zero) == CGSize(width: 100, height: 40))
    }

    @Test func constraintsThatAreDrawn() {
        let one = Block(30, 20, line: 15), two = Block(30, 40, line: 30), views = ["one": one, "two": two]
        put(one, two)
        func made(_ format: String, _ options: NSLayoutConstraint.FormatOptions = [], _ metrics: [String: Any]? = nil) -> [String] {
            NSLayoutConstraint.constraints(withVisualFormat: format, options: options, metrics: metrics, views: views).map(\.description)
        }
        #expect(made("H:|-[one(>=40@700)]-12-[two(one)]-|", .alignAllTop) == [
            "Block.width >= 40.0 @700.0", "Block.width == Block.width", "Block.leading == UIView.leadingMargin", "Block.leading == Block.trailing + 12.0", "UIView.trailingMargin == Block.trailing", "Block.top == Block.top",
        ])
        #expect(made("V:|[one][two(one.height*2+4)]") == ["Block.height == 2.0 * Block.height + 4.0", "Block.top == UIView.top", "Block.top == Block.bottom"])
        #expect(made("[one]-(>=gap,<=20)-[two]", .directionLeftToRight, ["gap": 5]) == ["Block.left >= Block.right + 5.0", "Block.left <= Block.right + 20.0"])
        #expect(made("|-gap@low-[one]", .directionRightToLeft, ["gap": 5.5, "low": 250]) == ["Block.right == UIView.right + -5.5 @250.0"])
        #expect(made("V:[one]-[two]", .spacingBaselineToBaseline) == ["Block.firstBaseline == Block.lastBaseline + 8.0"])
        #expect(made("[one(50,>=20)]") == ["Block.width == 50.0", "Block.width >= 20.0"])
        NSLayoutConstraint.activate(NSLayoutConstraint.constraints(withVisualFormat: "|-10-[one]-[two(100)]-|", options: [.alignAllBottom], metrics: nil, views: views)
            + NSLayoutConstraint.constraints(withVisualFormat: "V:[two]-20-|", metrics: nil, views: views))
        home.layoutIfNeeded()
        #expect(one.frame == CGRect(x: 10, y: 160, width: 174, height: 20) && two.frame == CGRect(x: 192, y: 140, width: 100, height: 40))
    }

    // MARK: Stacks

    private func stack(_ views: [UIView], _ change: (UIStackView) -> Void) -> [CGRect] {
        let stack = UIStackView(arrangedSubviews: views)
        stack.frame = CGRect(x: 0, y: 0, width: 300, height: 100)
        change(stack)
        stack.layoutIfNeeded()
        return views.map(\.frame)
    }
    private func widths(_ frames: [CGRect]) -> [CGFloat] { frames.map(\.width) }

    @Test func howAStackSharesItsRoom() {
        func blocks() -> [UIView] { [Block(30, 10), Block(60, 20), Block(90, 30)] }
        let filled = stack(blocks()) { $0.spacing = 15 }
        #expect(widths(filled) == [30, 60, 180] && filled[2].minX == 120 && filled.allSatisfy { $0.height == 100 })
        #expect(widths(stack(blocks()) { $0.arrangedSubviews[0].setContentHuggingPriority(UILayoutPriority(100), for: .horizontal) }) == [150, 60, 90])
        #expect(widths(stack(blocks()) { $0.distribution = .fillEqually; $0.spacing = 15 }) == [90, 90, 90])
        #expect(widths(stack(blocks()) { $0.distribution = .fillProportionally }) == [50, 100, 150])
        let spaced = stack(blocks()) { $0.distribution = .equalSpacing; $0.spacing = 5 }
        #expect(widths(spaced) == [30, 60, 90] && spaced[1].minX == 90 && spaced[2].minX == 210)
        let centered = stack(blocks()) { $0.distribution = .equalCentering }
        #expect(widths(centered) == [30, 60, 90] && centered[1].midX == 135 && centered[2].midX == 255)
        // Without the room it is the spacing that stays.
        let tight = stack([Block(200, 10), Block(200, 10)]) { $0.distribution = .equalSpacing; $0.spacing = 20; $0.arrangedSubviews[1].setContentCompressionResistancePriority(.defaultLow, for: .horizontal) }
        #expect(widths(tight) == [200, 80] && tight[1].minX == 220)
    }
    @Test func howAStackAlignsItsViews() {
        func blocks() -> [UIView] { [Block(30, 40, line: 30), Block(60, 20, line: 12)] }
        #expect(stack(blocks()) { $0.alignment = .top }.map(\.minY) == [0, 0])
        #expect(stack(blocks()) { $0.alignment = .bottom }.map(\.maxY) == [100, 100])
        #expect(stack(blocks()) { $0.alignment = .center }.map(\.midY) == [50, 50])
        #expect(stack(blocks()) { $0.alignment = .firstBaseline }.map(\.minY) == [0, 18])
        #expect(stack(blocks()) { $0.alignment = .lastBaseline }.map(\.minY) == [0, 18])
        let margins = stack(blocks()) { $0.isLayoutMarginsRelativeArrangement = true; $0.layoutMargins = UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4) }
        #expect(margins[0].origin == CGPoint(x: 2, y: 1) && margins[1].maxX == 296 && margins[0].height == 96)
        let column = stack(blocks()) { $0.axis = .vertical; $0.alignment = .trailing; $0.setCustomSpacing(10, after: $0.arrangedSubviews[0]) }
        #expect(column.map(\.maxX) == [300, 300] && column[0] == CGRect(x: 270, y: 0, width: 30, height: 40) && column[1].minY == 50 && column[1].maxY == 100)
        let lines = stack([Block(30, 40, line: 30), Block(60, 20, line: 12), UIView()]) { $0.axis = .vertical; $0.isBaselineRelativeArrangement = true; $0.spacing = 20 }
        #expect(lines[1].minY + 12 - 30 == 20)
        let mirrored = stack(blocks()) { $0._languageIsRightToLeft = true; $0.spacing = 5 }
        #expect(mirrored[0].maxX == 300 && mirrored[1].minX == 0 && mirrored[1].maxX == 265)
    }
    @Test func aStackIsAsLargeAsWhatIsInIt() {
        let one = Block(30, 40), two = Block(60, 20), stack = UIStackView(arrangedSubviews: [one, two])
        put(stack)
        (stack.spacing, stack.alignment) = (8, .center)
        NSLayoutConstraint.activate([stack.centerXAnchor.constraint(equalTo: home.centerXAnchor), stack.centerYAnchor.constraint(equalTo: home.centerYAnchor)])
        home.layoutIfNeeded()
        #expect(stack.frame == CGRect(x: 101, y: 80, width: 98, height: 40) && two.frame.minY == 10)
        one.isHidden = true
        home.layoutIfNeeded()
        #expect(stack.frame == CGRect(x: 120, y: 90, width: 60, height: 20), "\(stack.frame)")
        // One that is taken out of the row is still in the stack, and one that is taken out of the stack is in neither.
        one.isHidden = false
        stack.removeArrangedSubview(one)
        #expect(one.superview === stack && stack.arrangedSubviews == [two])
        two.removeFromSuperview()
        #expect(stack.arrangedSubviews.isEmpty)
        stack.insertArrangedSubview(two, at: 0)
        stack.insertArrangedSubview(one, at: 0)
        #expect(stack.arrangedSubviews == [one, two] && stack.subviews == [one, two])
        // Each in the other, with a rule of its own.
        let outer = UIStackView(arrangedSubviews: [stack, Block(10, 10)])
        outer.axis = .vertical
        one.heightAnchor.constraint(equalToConstant: 70).isActive = true
        #expect(outer.systemLayoutSizeFitting(.zero) == CGSize(width: 98, height: 80))
    }
    /// Nothing is held in a circle.
    @Test func viewsAreLetGoOf() {
        weak var gone: UIView?
        do {
            let view = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10)), inside = Block(5, 5)
            put(inside, in: view)
            inside.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor).isActive = true
            view.layoutIfNeeded()
            gone = view
        }
        #expect(gone == nil)
    }

    // MARK: What goes by where the views are

    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return (state ^ (state >> 31)) &* 0x9E37_79B9_7F4A_7C15
        }
    }
    /// Cards in each other under a bar, with something at each guide, and a row that lies within its margins.
    private struct Cards: CustomStringConvertible {
        var safe = CGFloat(50), offsets: [CGFloat] = [100, 0], margins: [CGFloat] = [8, 8], preserves = [false, false], insets = [true, true], isRowInside = true, heights: [CGFloat] = [20, 30], isTop = true
        mutating func change(_ random: inout Dice) {
            let which = Int.random(in: 0..<2, using: &random)
            switch Int.random(in: 0..<8, using: &random) {
            case 0: safe = CGFloat(Int.random(in: 0...80, using: &random))
            case 1, 2: offsets[which] = CGFloat(Int.random(in: 0...120, using: &random))
            case 3: margins[which] = CGFloat(Int.random(in: 0...30, using: &random))
            case 4: preserves[which].toggle()
            case 5: insets[which].toggle()
            case 6: isRowInside.toggle()
            default: (heights[which], isTop) = (CGFloat(Int.random(in: 10...50, using: &random)), .random(using: &random))
            }
        }
        var description: String { "\(safe) \(offsets) \(margins) \(preserves) \(insets) \(isRowInside) \(heights) \(isTop)" }
    }
    @MainActor private final class Shown {
        let home = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 600)), cards = [UIView(), UIView()], dots = (0..<6).map { _ in UIView() }, blocks = [Block(20, 20, line: 15), Block(20, 30, line: 9)], row: UIStackView
        var tops: [NSLayoutConstraint] = []
        init(_ state: Cards) {
            row = UIStackView(arrangedSubviews: blocks)
            home.addSubview(cards[0])
            cards[0].addSubview(cards[1])
            cards[1].addSubview(row)
            (cards + [row]).forEach { $0.translatesAutoresizingMaskIntoConstraints = false }
            for (card, around) in zip(cards, [home, cards[0]]) {
                tops.append(card.topAnchor.constraint(equalTo: around.topAnchor))
                NSLayoutConstraint.activate([tops.last!, card.leftAnchor.constraint(equalTo: around.leftAnchor, constant: 5), card.rightAnchor.constraint(equalTo: around.rightAnchor, constant: -5), card.heightAnchor.constraint(equalToConstant: 200)])
            }
            NSLayoutConstraint.activate([row.topAnchor.constraint(equalTo: cards[1].topAnchor), row.leftAnchor.constraint(equalTo: cards[1].leftAnchor)])
            for (index, dot) in dots.enumerated() {
                let card = cards[index / 3], top = [card.safeAreaLayoutGuide.topAnchor, card.layoutMarginsGuide.topAnchor, row.firstBaselineAnchor][index % 3]
                dot.translatesAutoresizingMaskIntoConstraints = false
                card.addSubview(dot)
                NSLayoutConstraint.activate([dot.topAnchor.constraint(equalTo: top), dot.leftAnchor.constraint(equalTo: card.layoutMarginsGuide.leftAnchor), dot.widthAnchor.constraint(equalToConstant: 5), dot.heightAnchor.constraint(equalToConstant: 5)])
            }
            show(state)
        }
        func show(_ state: Cards) {
            home._safeArea = UIEdgeInsets(top: state.safe, left: 0, bottom: 0, right: 0)
            for index in 0..<2 {
                tops[index].constant = state.offsets[index]
                cards[index].directionalLayoutMargins = NSDirectionalEdgeInsets(top: state.margins[index], leading: state.margins[index], bottom: 0, trailing: 0)
                (cards[index].preservesSuperviewLayoutMargins, cards[index].insetsLayoutMarginsFromSafeArea) = (state.preserves[index], state.insets[index])
                blocks[index].size.height = state.heights[index]
            }
            (row.isLayoutMarginsRelativeArrangement, row.alignment) = (state.isRowInside, state.isTop ? .top : .bottom)
            home.layoutIfNeeded()
        }
        var frames: [CGRect] { (cards + dots + blocks + [row]).map(\.frame) }
    }
    /// Whatever was there before, the views stand as if they had been made so.
    @Test(arguments: 1...60) func aLayoutGoesByWhereTheViewsAreNow(seed: Int) {
        var random = Dice(state: UInt64(seed)), state = Cards()
        let shown = Shown(state)
        for _ in 0..<12 {
            state.change(&random)
            shown.show(state)
            #expect(shown.frames == Shown(state).frames, "\(state)")
            for (index, card) in shown.cards.enumerated() {
                let top = state.offsets[0] + (index == 1 ? state.offsets[1] : 0)
                #expect(shown.dots[index * 3].frame.minY == max(state.safe - top, 0) && shown.dots[index * 3 + 1].frame.minY == card.layoutMargins.top, "\(state)")
            }
            // The baseline is that of the taller one.
            let tall = shown.blocks[state.heights[0] >= state.heights[1] ? 0 : 1]
            #expect(shown.row.forFirstBaselineLayout === tall && shown.row.forLastBaselineLayout === tall)
            #expect(shown.dots[5].frame.minY == tall.frame.minY + tall.line!, "\(state)")
        }
    }
    @Test func theBaselineOfAStackIsThatOfWhatSaysSo() {
        func row(_ axis: NSLayoutConstraint.Axis, _ views: [UIView]) -> UIStackView { let stack = UIStackView(arrangedSubviews: views); stack.axis = axis; return stack }
        let low = Block(10, 10, line: 8), high = Block(10, 40, line: 30), plain = Block(10, 50), all = row(.horizontal, [low, high])
        // Before a layout, where they all fill the stack, and where they do not.
        #expect(all.forFirstBaselineLayout === high && all.forLastBaselineLayout === high)
        for alignment in [UIStackView.Alignment.fill, .top, .center] {
            all.alignment = alignment
            (all.frame.size, high.isHidden) = (CGSize(width: 100, height: 60), false)
            all.layoutIfNeeded()
            #expect(all.forFirstBaselineLayout === high && all.forLastBaselineLayout === high)
            high.isHidden = true
            all.layoutIfNeeded()
            #expect(all.forFirstBaselineLayout === low)
        }
        high.isHidden = false
        // The tallest has no writing, and it is the tallest still. One in another says for that.
        #expect(row(.horizontal, [plain, row(.horizontal, [Block(5, 5)])]).forFirstBaselineLayout === plain)
        let nested = row(.vertical, [row(.horizontal, [low, high]), plain])
        #expect(nested.forFirstBaselineLayout === high && nested.forLastBaselineLayout === plain)
        #expect(row(.horizontal, [Block(10, 60), nested]).forLastBaselineLayout === plain && row(.horizontal, []).forFirstBaselineLayout is UIStackView)
    }
    /// A length that stands for no limit is in the way of nothing, wherever it is said.
    @Test(arguments: [CGFloat.greatestFiniteMagnitude, .infinity, 1e20, 1e7]) func aLengthWithoutEndTakesNothingFromTheOthers(endless: CGFloat) {
        let one = Block(30, 10), wide = Block(endless, endless), row = UIStackView(arrangedSubviews: [Block(20, 20), Block(40, 20)])
        put(one, wide, row)
        let far = row.widthAnchor.constraint(equalToConstant: endless)
        far.priority = UILayoutPriority(500)
        NSLayoutConstraint.activate([one, wide, row].flatMap { view in
            [view.leftAnchor.constraint(equalTo: home.leftAnchor, constant: 10), view.rightAnchor.constraint(lessThanOrEqualTo: home.rightAnchor, constant: -10), view.widthAnchor.constraint(lessThanOrEqualToConstant: endless),
             view.leftAnchor.constraint(greaterThanOrEqualTo: home.leftAnchor, constant: -endless), view.topAnchor.constraint(equalTo: home.topAnchor), view.bottomAnchor.constraint(lessThanOrEqualTo: home.bottomAnchor)]
        } + [far, one.rightAnchor.constraint(equalTo: home.rightAnchor, constant: -10)])
        home.layoutIfNeeded()
        #expect(one.frame == CGRect(x: 10, y: 0, width: 280, height: 10) && row.frame == CGRect(x: 10, y: 0, width: 280, height: 20), "\(one.frame) \(row.frame)")
        #expect(wide.frame == CGRect(x: 10, y: 0, width: 280, height: 200), "\(wide.frame)")
        #expect(row.systemLayoutSizeFitting(CGSize(width: endless, height: endless), withHorizontalFittingPriority: .fittingSizeLevel, verticalFittingPriority: .fittingSizeLevel).height >= 20)
    }
    /// What was changed in a view while it was in another one is known when it is alone, or somewhere else.
    @Test func aChangeIsNotForgottenOnTheWayOut() {
        for isElsewhere in [false, true] {
            let card = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100)), middle = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100)), inner = UIView(), other = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
            put(inner, in: card)
            let width = inner.widthAnchor.constraint(equalToConstant: 20)
            NSLayoutConstraint.activate([width, inner.leftAnchor.constraint(equalTo: card.leftAnchor), inner.topAnchor.constraint(equalTo: card.topAnchor), inner.heightAnchor.constraint(equalToConstant: 5)])
            card.layoutIfNeeded()
            middle.addSubview(card)
            home.addSubview(middle)
            width.constant = 50
            card.removeFromSuperview()
            if isElsewhere { other.addSubview(card) }
            card.layoutIfNeeded()
            #expect(inner.frame.width == 50)
        }
    }
    /// Four times as many rows cost less than the square of that, and no row costs what all of them are.
    @Test func whatALayoutCosts() {
        func work(_ count: Int, isFixed: Bool) -> Int {
            let rows = (0..<count).map { row in UIStackView(arrangedSubviews: (0..<3).map { Block(CGFloat(20 + (row * 7 + $0 * 13) % 40), CGFloat(10 + (row + $0) % 5)) }) }, column = UIStackView(arrangedSubviews: rows)
            column.axis = .vertical
            put(column)
            defer { column.removeFromSuperview() }
            NSLayoutConstraint.activate([column.topAnchor.constraint(equalTo: home.topAnchor), column.leftAnchor.constraint(equalTo: home.leftAnchor), column.rightAnchor.constraint(equalTo: home.rightAnchor)])
            if isFixed { column.bottomAnchor.constraint(equalTo: home.bottomAnchor).isActive = true }
            let system = LayoutSystem(home)
            system.solve()
            return system.work
        }
        for isFixed in [false, true] {
            let (few, many) = (work(15, isFixed: isFixed), work(60, isFixed: isFixed))
            #expect(many < few * 13 && many < 60 * 2500, "\(few) \(many)")
        }
    }
}
