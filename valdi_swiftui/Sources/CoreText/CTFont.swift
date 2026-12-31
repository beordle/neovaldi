import CoreGraphics
import Foundation
import UIKit

public typealias CTFont = UIFont

public struct CTFontSymbolicTraits: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let traitItalic = Self(rawValue: 1), traitBold = Self(rawValue: 1 << 1), traitExpanded = Self(rawValue: 1 << 5), traitCondensed = Self(rawValue: 1 << 6)
    public static let traitMonoSpace = Self(rawValue: 1 << 10), traitVertical = Self(rawValue: 1 << 11), traitUIOptimized = Self(rawValue: 1 << 12)
    public static let traitColorGlyphs = Self(rawValue: 1 << 13), traitComposite = Self(rawValue: 1 << 14)
}
public enum CTFontOrientation: UInt32, Sendable { case `default` = 0, horizontal = 1, vertical = 2 }
/// What a font of the system is for.
public enum CTFontUIFontType: UInt32, Sendable {
    case none = 0xFFFF_FFFF
    case user = 0, userFixedPitch = 1, system = 2, emphasizedSystem = 3, smallSystem = 4, smallEmphasizedSystem = 5, miniSystem = 6, miniEmphasizedSystem = 7
    case views = 8, application = 9, label = 10, menuTitle = 11, menuItem = 12, menuItemMark = 13, menuItemCmdKey = 14, windowTitle = 15, pushButton = 16
    case utilityWindowTitle = 17, alertHeader = 18, systemDetail = 19, emphasizedSystemDetail = 20, toolbar = 21, smallToolbar = 22, message = 23, palette = 24
    case toolTip = 25, controlContent = 26
}

// MARK: Making one

/// The font of that name, or the best match: of the fonts that the engine has, the one with the weight that the name says, and with letters of one
/// width where the name says that.
public func CTFontCreateWithName(_ name: CFString, _ size: CGFloat, _ matrix: UnsafePointer<CGAffineTransform>?) -> CTFont {
    let points = size == 0 ? 12 : size, matrix = matrix?.pointee ?? .identity
    if let own = UIFont(name: name, size: points) { return CTFont(_size: points, weight: own._weight, kind: own._kind, matrix: matrix) }
    let words = name.lowercased().filter { $0 != " " }
    // The longer ones first: a demibold is no bold.
    let weights: [(String, UIFont.Weight)] = [
        ("ultralight", .ultraLight), ("extralight", .ultraLight), ("semilight", .light), ("semibold", .semibold), ("demibold", .semibold), ("extrabold", .heavy), ("ultrabold", .heavy),
        ("light", .light), ("thin", .thin), ("medium", .medium), ("heavy", .heavy), ("black", .black), ("bold", .bold),
    ]
    let weight = weights.first { words.contains($0.0) }?.1 ?? .regular
    let isMonospaced = ["mono", "courier", "menlo", "consolas", "monaco", "typewriter"].contains { words.contains($0) }, isItalic = ["italic", "oblique"].contains { words.contains($0) }
    return CTFont(_size: points, weight: weight, kind: isMonospaced ? .monospaced : isItalic ? .italic : .plain, matrix: matrix)
}
/// Nil for `none`, which is no use of a font.
public func CTFontCreateUIFontForLanguage(_ uiType: CTFontUIFontType, _ size: CGFloat, _ language: CFString?) -> CTFont? {
    let usual: CGFloat, weight: UIFont.Weight
    switch uiType {
    case .none: return nil
    case .emphasizedSystem, .alertHeader, .windowTitle: (usual, weight) = (13, .bold)
    case .smallEmphasizedSystem, .utilityWindowTitle: (usual, weight) = (11, .bold)
    case .miniEmphasizedSystem, .emphasizedSystemDetail: (usual, weight) = (9, .bold)
    case .smallSystem, .smallToolbar, .toolbar, .palette, .toolTip: (usual, weight) = (11, .regular)
    case .miniSystem, .systemDetail: (usual, weight) = (9, .regular)
    case .menuTitle, .menuItem, .menuItemMark, .menuItemCmdKey: (usual, weight) = (14, .regular)
    case .user, .userFixedPitch, .views, .application, .controlContent: (usual, weight) = (12, .regular)
    case .system, .label, .pushButton, .message: (usual, weight) = (13, .regular)
    }
    return CTFont(_size: size == 0 ? usual : size, weight: weight, kind: uiType == .userFixedPitch ? .monospaced : .plain, matrix: .identity)
}
/// Nil where the family has none of these traits: there is a bold one, and a slanted one that is not of code, and none that is wider or narrower.
public func CTFontCreateCopyWithSymbolicTraits(_ font: CTFont, _ size: CGFloat, _ matrix: UnsafePointer<CGAffineTransform>?, _ symTraitValue: CTFontSymbolicTraits,
                                               _ symTraitMask: CTFontSymbolicTraits) -> CTFont? {
    let traits = CTFontGetSymbolicTraits(font).subtracting(symTraitMask).union(symTraitValue.intersection(symTraitMask))
    guard traits.isSubset(of: [.traitBold, .traitItalic, .traitMonoSpace, .traitUIOptimized]), !traits.isSuperset(of: [.traitItalic, .traitMonoSpace]) else { return nil }
    let isBold = traits.contains(.traitBold), wasBold = CTFontGetSymbolicTraits(font).contains(.traitBold)
    let kind: UIFont._Kind = traits.contains(.traitMonoSpace) ? .monospaced : traits.contains(.traitItalic) ? .italic : font._kind == .monospacedDigit ? .monospacedDigit : .plain
    return CTFont(_size: size == 0 ? font.pointSize : size, weight: isBold == wasBold ? font._weight : isBold ? .bold : .regular, kind: kind, matrix: matrix?.pointee ?? font._matrix)
}
/// The font itself: the engine has no other for what this one has no glyphs for. The browser writes that, and its fonts are not told.
public func CTFontCreateForString(_ currentFont: CTFont, _ string: CFString, _ range: CFRange) -> CTFont { currentFont }

extension UIFont {
    public convenience init(_ name: CFString, size: CGFloat) {
        let font = CTFontCreateWithName(name, size, nil)
        self.init(_size: font.pointSize, weight: font._weight, kind: font._kind, matrix: font._matrix)
    }
}

// MARK: What it says of itself

public func CTFontGetSize(_ font: CTFont) -> CGFloat { font.pointSize }
public func CTFontGetMatrix(_ font: CTFont) -> CGAffineTransform { font._matrix }
public func CTFontGetSymbolicTraits(_ font: CTFont) -> CTFontSymbolicTraits {
    var traits: CTFontSymbolicTraits = font._weight._step >= UIFont.Weight.semibold._step ? .traitBold : []
    if font._kind == .italic { traits.insert(.traitItalic) }
    if font._kind == .monospaced { traits.insert(.traitMonoSpace) }
    return traits
}
public func CTFontCopyPostScriptName(_ font: CTFont) -> CFString { font.fontName }

/// From the font's file where it is there, else what the views count with.
private func length(_ font: CTFont, _ units: (FontFile) -> Int, _ other: CGFloat) -> CGFloat { font.face.map { CGFloat(Double(units($0.file)) * font.unit) } ?? other }
public func CTFontGetAscent(_ font: CTFont) -> CGFloat { length(font, { $0.ascender }, font.ascender) }
/// How far the letters reach below the baseline.
public func CTFontGetDescent(_ font: CTFont) -> CGFloat { length(font, { -$0.descender }, -font.descender) }
public func CTFontGetLeading(_ font: CTFont) -> CGFloat { length(font, { $0.lineGap }, font.leading) }
public func CTFontGetUnitsPerEm(_ font: CTFont) -> UInt32 { UInt32(font.face?.file.unitsPerEm ?? 0) }
public func CTFontGetGlyphCount(_ font: CTFont) -> CFIndex { font.face?.file.glyphCount ?? 0 }
/// Around all of its glyphs.
public func CTFontGetBoundingBox(_ font: CTFont) -> CGRect {
    guard let box = font.face?.file.box else { return .null }
    let unit = font.unit
    return CGRect(x: Double(box.left) * unit, y: Double(box.bottom) * unit, width: Double(box.right - box.left) * unit, height: Double(box.top - box.bottom) * unit).applying(font._matrix)
}
public func CTFontGetUnderlinePosition(_ font: CTFont) -> CGFloat { length(font, { $0.underlinePosition }, 0) }
public func CTFontGetUnderlineThickness(_ font: CTFont) -> CGFloat { length(font, { $0.underlineThickness }, 0) }
/// How tall an H and an x are.
public func CTFontGetCapHeight(_ font: CTFont) -> CGFloat { length(font, { file in height(file, 88) }, font.capHeight) }
public func CTFontGetXHeight(_ font: CTFont) -> CGFloat { length(font, { file in height(file, 86) }, font.xHeight) }
private func height(_ file: FontFile, _ offset: Int) -> Int { file["OS/2"].map { file.read.i16($0 + offset) } ?? 0 }

// MARK: Glyphs

/// 0 for a character that the font has no glyph for, and then false. The second half of a character that takes two has none of its own.
public func CTFontGetGlyphsForCharacters(_ font: CTFont, _ characters: UnsafePointer<UniChar>, _ glyphs: UnsafeMutablePointer<CGGlyph>, _ count: CFIndex) -> Bool {
    let file = font.face?.file
    var index = 0, hasAll = true
    while index < count {
        let first = characters[index]
        var code = UInt32(first), length = 1
        if UTF16.isLeadSurrogate(first), index + 1 < count, UTF16.isTrailSurrogate(characters[index + 1]) {
            code = 0x10000 + (UInt32(first) - 0xD800) << 10 + UInt32(characters[index + 1]) - 0xDC00
            length = 2
        }
        let glyph = Unicode.Scalar(code).flatMap { file?.glyph($0) } ?? 0
        if glyph == 0 { hasAll = false }
        glyphs[index] = CGGlyph(glyph)
        if length == 2 { glyphs[index + 1] = 0 }
        index += length
    }
    return hasAll
}
public func CTFontGetGlyphWithName(_ font: CTFont, _ glyphName: CFString) -> CGGlyph { CGGlyph(font.face?.file.glyph(named: glyphName) ?? 0) }

/// The outline of a glyph, with y going up from the baseline. Nil for one without, such as a space, and for 0: that stands for what the font cannot write,
/// and how the browser writes it nobody is told.
public func CTFontCreatePathForGlyph(_ font: CTFont, _ glyph: CGGlyph, _ matrix: UnsafePointer<CGAffineTransform>?) -> CGPath? {
    guard glyph != 0, let face = font.face else { return nil }
    let outline = face.outline(Int(glyph)), unit = CGFloat(font.unit)
    guard !outline.isEmpty else { return nil }
    let transform = CGAffineTransform(scaleX: unit, y: unit).concatenating(font._matrix).concatenating(matrix?.pointee ?? .identity)
    let path = CGMutablePath()
    path.addPath(CGPath(_elements: outline), transform: transform)
    return path.copy()
}
/// Around each of them, and around all as if they stood on one place.
@discardableResult
public func CTFontGetBoundingRectsForGlyphs(_ font: CTFont, _ orientation: CTFontOrientation, _ glyphs: UnsafePointer<CGGlyph>, _ boundingRects: UnsafeMutablePointer<CGRect>?, _ count: CFIndex) -> CGRect {
    var all = CGRect.null
    for index in 0..<count {
        let box = CTFontCreatePathForGlyph(font, glyphs[index], nil).map(tightBox) ?? .zero
        boundingRects?[index] = box
        if !box.isEmpty { all = all.union(box) }
    }
    return all
}
/// How far to go on from each of them. No font here has glyphs that stand one below the other: their lines go down as far as a line is high.
@discardableResult
public func CTFontGetAdvancesForGlyphs(_ font: CTFont, _ orientation: CTFontOrientation, _ glyphs: UnsafePointer<CGGlyph>, _ advances: UnsafeMutablePointer<CGSize>?, _ count: CFIndex) -> Double {
    guard let face = font.face else {
        for index in 0..<count { advances?[index] = .zero }
        return 0
    }
    var all = 0.0
    for index in 0..<count {
        let length = orientation == .vertical ? Double(face.file.ascender - face.file.descender) * font.unit : face.advance(Int(glyphs[index])) * font.unit
        advances?[index] = CGSize(width: orientation == .vertical ? 0 : length, height: orientation == .vertical ? -length : 0).applying(font._matrix)
        all += length
    }
    return all
}

/// Around the curves themselves, and not the points that bend them.
func tightBox(_ path: CGPath) -> CGRect {
    var box: (CGPoint, CGPoint)?, last = CGPoint.zero
    func take(_ point: CGPoint) { box = box.map { (CGPoint(x: min($0.0.x, point.x), y: min($0.0.y, point.y)), CGPoint(x: max($0.1.x, point.x), y: max($0.1.y, point.y))) } ?? (point, point) }
    for element in path._elements {
        switch element {
        case .move(let to), .line(let to): take(to); last = to
        case .quadCurve(let to, let control):
            // Where it turns back, on each axis.
            for (from, bend, end) in [(last.x, control.x, to.x), (last.y, control.y, to.y)] where from - 2 * bend + end != 0 {
                let part = (from - bend) / (from - 2 * bend + end), rest = 1 - part
                guard part > 0, part < 1 else { continue }
                take(CGPoint(x: rest * rest * last.x + 2 * rest * part * control.x + part * part * to.x, y: rest * rest * last.y + 2 * rest * part * control.y + part * part * to.y))
            }
            take(to)
            last = to
        // No font here has them.
        case .curve(let to, _, _): take(to); last = to
        case .close: break
        }
    }
    return box.map { CGRect(x: $0.0.x, y: $0.0.y, width: $0.1.x - $0.0.x, height: $0.1.y - $0.0.y) } ?? .null
}
