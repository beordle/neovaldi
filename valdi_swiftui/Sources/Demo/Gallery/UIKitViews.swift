import CoreText
import SwiftUI
import UIKit

/// Views of UIKit between constraints: writing, pictures and glass; and letters as shapes.
struct UIKitGallery: View {
    @State private var isWide = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(verbatim: "Glass").font(.headline)
                Hosted(isWide: isWide) { GlassBoard() }.frame(height: 210)
                Button(isWide ? "Narrow" : "Wide") { isWide.toggle() }.accessibilityIdentifier("wide")
                Text(verbatim: "Labels").font(.headline)
                Hosted(isWide: isWide) { LabelBoard() }
                Text(verbatim: "Pictures").font(.headline)
                Hosted(isWide: isWide) { PictureBoard() }.frame(height: 150)
                Text(verbatim: "Letters as shapes").font(.headline)
                Letters(text: "Glyphs", name: "Inter-Bold", size: 90).fill(.linearGradient(colors: [.indigo, .pink], startPoint: .leading, endPoint: .trailing)).frame(height: 90)
                Letters(text: "To. AV 1\u{2044}2 é", name: "Inter-Light", size: 60).stroke(.blue, lineWidth: 1.5).frame(height: 60)
                ZStack {
                    LinearGradient(colors: [.orange, .teal, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Color.clear.glassEffect(.regular, in: Letters(text: "GLASS", name: "Inter-Black", size: 80))
                }
                .frame(height: 120).clipShape(.rect(cornerRadius: 20))
                Text(verbatim: "The same line, by the engine and as shapes").font(.caption).foregroundStyle(.secondary)
                Text(verbatim: "Shapes of a -> line, 3x4").font(.system(size: 24))
                Letters(text: "Shapes of a -> line, 3x4", name: "Inter-Regular", size: 24, fits: false).fill(.primary).frame(height: 30)
            }
            .padding(16)
        }
    }
}

@MainActor private protocol Board: UIView { func set(isWide: Bool) }
/// A board that moves to where it is told, with an animation of UIKit.
private struct Hosted<Content: Board>: UIViewRepresentable {
    let isWide: Bool
    let make: () -> Content
    func makeUIView(context: Context) -> Content { make() }
    func updateUIView(_ view: Content, context: Context) {
        UIView.animate(withDuration: 0.4) {
            view.set(isWide: isWide)
            view.layoutIfNeeded()
        }
    }
}

/// Three panes in a container, which flow together when they come near.
private final class GlassBoard: UIView, Board {
    private let stack = UIStackView()
    init() {
        super.init(frame: .zero)
        let picture = UIImageView(image: UIImage(systemName: "circle.hexagongrid.fill"))
        (picture.contentMode, picture.tintColor) = (.scaleAspectFill, .systemOrange)
        (picture.clipsToBounds, picture.layer.cornerRadius) = (true, 20)
        backgroundColor = .systemIndigo
        layer.cornerRadius = 20

        let flow = UIGlassContainerEffect()
        flow.spacing = 24
        let container = UIVisualEffectView(effect: flow)
        (stack.axis, stack.spacing, stack.alignment) = (.horizontal, 40, .center)
        for (index, name) in ["heart.fill", "star.fill", "bolt.fill"].enumerated() {
            let glass = UIGlassEffect(style: index == 1 ? .clear : .regular)
            glass.isInteractive = true
            if index == 2 { glass.tintColor = .systemPink }
            let pane = UIVisualEffectView(effect: glass), symbol = UIImageView(image: UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold)))
            (symbol.contentMode, symbol.tintColor, symbol.isAccessibilityElement, symbol.accessibilityLabel) = (.center, .white, true, ["Heart", "Star", "Bolt"][index])
            symbol.translatesAutoresizingMaskIntoConstraints = false
            pane.contentView.addSubview(symbol)
            NSLayoutConstraint.activate([
                pane.widthAnchor.constraint(equalToConstant: 60), pane.heightAnchor.constraint(equalTo: pane.widthAnchor),
                symbol.centerXAnchor.constraint(equalTo: pane.contentView.centerXAnchor), symbol.centerYAnchor.constraint(equalTo: pane.contentView.centerYAnchor),
            ])
            stack.addArrangedSubview(pane)
        }
        let bar = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial)), title = UILabel()
        bar.cornerConfiguration = .corners(radius: .fixed(14))
        (title.text, title.textAlignment, title.font) = ("A blur with a label", .center, .preferredFont(forTextStyle: .headline))
        for view in [picture, container, bar] { view.translatesAutoresizingMaskIntoConstraints = false; addSubview(view) }
        stack.translatesAutoresizingMaskIntoConstraints = false
        title.translatesAutoresizingMaskIntoConstraints = false
        container.contentView.addSubview(stack)
        bar.contentView.addSubview(title)
        NSLayoutConstraint.activate([
            picture.topAnchor.constraint(equalTo: topAnchor), picture.bottomAnchor.constraint(equalTo: bottomAnchor), picture.leadingAnchor.constraint(equalTo: leadingAnchor), picture.trailingAnchor.constraint(equalTo: trailingAnchor),
            container.topAnchor.constraint(equalTo: topAnchor, constant: 24), container.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.topAnchor.constraint(equalTo: container.contentView.topAnchor), stack.bottomAnchor.constraint(equalTo: container.contentView.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: container.contentView.leadingAnchor), stack.trailingAnchor.constraint(equalTo: container.contentView.trailingAnchor),
            bar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20), bar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            bar.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -20), bar.heightAnchor.constraint(equalToConstant: 56),
            title.centerXAnchor.constraint(equalTo: bar.contentView.centerXAnchor), title.centerYAnchor.constraint(equalTo: bar.contentView.centerYAnchor),
        ])
    }
    required init?(coder: NSCoder) { nil }
    func set(isWide: Bool) { stack.spacing = isWide ? 40 : 14 }
}

private final class LabelBoard: UIStackView, Board {
    init() {
        super.init(frame: .zero)
        (axis, spacing, alignment) = (.vertical, 8, .fill)
        func add(_ text: String, _ change: (UILabel) -> Void) {
            let label = UILabel()
            label.text = text
            change(label)
            addArrangedSubview(label)
        }
        add("Centered, 居中") { $0.textAlignment = .center }
        add("Right, in a color") { ($0.textAlignment, $0.textColor) = (.right, .systemRed) }
        add("A text that is much too long for the one line that it is given here ends so") { $0.lineBreakMode = .byTruncatingMiddle }
        add("Smaller, so that all of it stands in the one line that there is for it here") { ($0.adjustsFontSizeToFitWidth, $0.minimumScaleFactor) = (true, 0.5) }
        let style = NSMutableParagraphStyle()
        (style.alignment, style.firstLineHeadIndent, style.lineSpacing, style.paragraphSpacing) = (.justified, 20, 3, 8)
        let text = NSMutableAttributedString(string: "A paragraph between two edges: the first line begins farther in, and every line but the last reaches from one side to the other.\n第二段也一样，两端对齐。", attributes: [.font: UIFont.systemFont(ofSize: 15), .paragraphStyle: style])
        text.addAttributes([.foregroundColor: UIColor.systemBlue, .underlineStyle: NSUnderlineStyle.single.rawValue], range: (text.string as NSString).range(of: "between two edges"))
        add("") { ($0.numberOfLines, $0.attributedText) = (0, text) }
    }
    required init(coder: NSCoder) { fatalError() }
    func set(isWide: Bool) {}
}

private final class PictureBoard: UIView, Board {
    private let views: [UIImageView]
    init() {
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 40)).image { context in
            for column in 0..<8 { context.cgContext.setFillColor(UIColor(hue: CGFloat(column) / 8, saturation: 0.7, brightness: 0.9, alpha: 1).cgColor); context.cgContext.fill(CGRect(x: column * 10, y: 0, width: 10, height: 40)) }
        }
        views = [UIView.ContentMode.scaleToFill, .scaleAspectFit, .scaleAspectFill, .bottomRight].map { mode in
            let view = UIImageView(image: picture)
            (view.contentMode, view.clipsToBounds, view.backgroundColor, view.layer.cornerRadius) = (mode, true, .secondarySystemBackground, 10)
            return view
        } + [UIImage.SymbolConfiguration(paletteColors: [.systemRed, .systemTeal]), .init(hierarchicalColor: .systemBlue), .preferringMulticolor(), .init(weight: .black)].map { colors in
            let view = UIImageView(image: UIImage(systemName: "cloud.sun"))
            (view.contentMode, view.preferredSymbolConfiguration) = (.center, UIImage.SymbolConfiguration(pointSize: 34).applying(colors))
            return view
        }
        super.init(frame: .zero)
        let rows = [views[..<4], views[4...]].map { row in
            let stack = UIStackView(arrangedSubviews: Array(row))
            (stack.spacing, stack.distribution) = (8, .fillEqually)
            return stack
        }
        let all = UIStackView(arrangedSubviews: rows)
        (all.axis, all.spacing, all.distribution, all.translatesAutoresizingMaskIntoConstraints) = (.vertical, 8, .fillEqually, false)
        addSubview(all)
        NSLayoutConstraint.activate(NSLayoutConstraint.constraints(withVisualFormat: "H:|[all]|", options: [], metrics: nil, views: ["all": all]) + NSLayoutConstraint.constraints(withVisualFormat: "V:|[all]|", options: [], metrics: nil, views: ["all": all]))
    }
    required init?(coder: NSCoder) { nil }
    func set(isWide: Bool) {}
}

/// The outlines of a line, as large as there is room, or as large as the font says.
private struct Letters: Shape {
    let text: String, name: String, size: CGFloat
    var fits = true
    func path(in rect: CGRect) -> Path {
        let font = CTFontCreateWithName(name as CFString, size, nil), all = CGMutablePath()
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count), places = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: count), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: count), &places)
            for (glyph, place) in zip(glyphs, places) {
                guard let path = CTFontCreatePathForGlyph(font, glyph, nil) else { continue }
                all.addPath(path, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: place.x, ty: -place.y))
            }
        }
        // The strokes of a letter lie over each other in the font. One area has no lines within.
        let path = Path(all).normalized(eoFill: false), box = path.boundingRect
        guard fits else { return path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY + CTFontGetAscent(font))) }
        guard box.width > 0, box.height > 0 else { return Path() }
        let scale = min(rect.width / box.width, rect.height / box.height)
        return path.applying(CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: rect.midX - box.midX * scale, ty: rect.midY - box.midY * scale))
    }
}
