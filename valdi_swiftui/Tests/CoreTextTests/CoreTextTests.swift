@testable import CoreText
import CoreGraphics
import Foundation
import HostServices
import Testing
import UIKit

/// The page with its fonts, which it gives as they lie in the repository.
@MainActor private final class FontPage: HostServiceProvider {
    static let fonts = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../valdi_glass/web/fonts").standardized
    func call(_ call: Int32, _ function: String, _ values: Data, _ content: Data) {
        guard function == "fonts.file", let name = (try? JSONSerialization.jsonObject(with: values) as? [String: Any])?["name"] as? String,
              let file = try? Data(contentsOf: Self.fonts.appendingPathComponent("\(name).ttf")) else { return HostServices.answer(call, .failed(HostFailure(name: "NotFoundError", message: function))) }
        HostServices.answer(call, .ended(HostAnswer(content: file)))
    }
    func cancel(_ call: Int32) {}
    static func open() { HostServices.provider = page }
    private static let page = FontPage()
}

@MainActor @Suite struct CoreTextTests {
    init() {
        FontPage.open()
        // As the browser would write what the fonts have no glyphs for.
        UIDisplay._width = { text, font in CGFloat(text.unicodeScalars.count) * font.pointSize }
    }
    private func font(_ size: CGFloat = 20, _ name: String = "Regular") -> CTFont { CTFontCreateWithName(name, size, nil) }
    private func line(_ text: String, _ says: [CFString: Any] = [:], size: CGFloat = 20) -> CTLine {
        var attributes: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): font(size)]
        for (name, value) in says { attributes[NSAttributedString.Key(name)] = value }
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    }
    private func glyphs(_ run: CTRun) -> [CGGlyph] {
        var glyphs = [CGGlyph](repeating: 0, count: CTRunGetGlyphCount(run))
        CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
        return glyphs
    }

    // MARK: Against the shaper that the engine writes with

    @Test func glyphsAndOutlinesAreThoseOfTheEngine() throws {
        let other = ProcessInfo.processInfo.environment["FONT_REFERENCE"].map { URL(fileURLWithPath: $0) }
        let data = try Data(contentsOf: other ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("reference.json"))
        let reference = try #require(try JSONSerialization.jsonObject(with: data) as? [String: [[Any]]])
        var files: [String: FontFile] = [:], faces: [String: FontFace] = [:]
        func face(_ row: [Any]) throws -> FontFace {
            let name = row[0] as! String, weight = (row[1] as! NSNumber).doubleValue, size = (row[2] as! NSNumber).doubleValue, key = "\(name) \(weight) \(size)"
            if files[name] == nil { files[name] = FontFile(try Data(contentsOf: FontPage.fonts.appendingPathComponent("\(name).ttf"))) }
            if faces[key] == nil { faces[key] = FontFace(files[name]!, ["wght": weight, "opsz": (size * 2).rounded() / 2]) }
            return faces[key]!
        }
        func numbers(_ value: Any) -> [Double] { (value as! [Any]).map { ($0 as! NSNumber).doubleValue } }
        var wrong = 0
        for row in reference["lines"]! {
            let text = row[3] as! String
            var letters: [(scalar: Unicode.Scalar, cluster: Int)] = [], at = 0
            // What is not to be seen a line leaves out before the font is asked.
            if text.contains(where: { FontFile.seen($0).count < $0.unicodeScalars.count }) { continue }
            for letter in text {
                for scalar in try #require(try face(row).file.written(letter)) { letters.append((scalar, at)) }
                at += letter.utf16.count
            }
            let shaped = try face(row).shape(letters, size: (row[2] as! NSNumber).doubleValue)
            let isSame = shaped.map { Double($0.glyph) } == numbers(row[4]) && zip(shaped.map(\.advance), numbers(row[6])).allSatisfy { abs($0 - $1) <= 1 }
                && zip(shaped.map(\.x), numbers(row[7])).allSatisfy { abs($0 - $1) <= 1 } && zip(shaped.map(\.y), numbers(row[8])).allSatisfy { abs($0 - $1) <= 1 }
            if !isSame {
                wrong += 1
                if wrong < 12 { Issue.record("\(row[0]) \(row[1]) \(row[2]) \"\(text)\": \(shaped.map { ($0.glyph, $0.advance, $0.x, $0.y) }) is not \(row[4]) \(row[6]) \(row[7]) \(row[8])") }
            }
        }
        #expect(wrong == 0)
        wrong = 0
        for row in reference["outlines"]! {
            let glyph = (row[3] as! NSNumber).intValue, own = try face(row).outline(glyph)
            /// Without lines that end where they begin: whether a contour is closed by one is a matter of writing it down.
            func points(_ all: [[Double]]) -> [[Double]] {
                var last = [Double.nan, 0], found: [[Double]] = []
                for one in all where one.count > 0 {
                    if one.count == 2, abs(one[0] - last[0]) < 0.6, abs(one[1] - last[1]) < 0.6 { continue }
                    found.append(one)
                    last = Array(one.suffix(2))
                }
                return found
            }
            let there = points((row[4] as! [Any]).map(numbers).flatMap { curve in curve.count <= 2 ? [curve] : stride(from: 0, to: curve.count, by: 4).map { Array(curve[$0..<($0 + 4)]) } })
            let here = points(own.compactMap { element in
                switch element {
                case .move(let to), .line(let to): [Double(to.x), Double(to.y)]
                case .quadCurve(let to, let control): [Double(control.x), Double(control.y), Double(to.x), Double(to.y)]
                default: nil
                }
            })
            // The reference rounds nothing; a contour may begin at another of its points, and close with a line of its own.
            let box = (flat: { (all: [[Double]], axis: Int) in all.flatMap { one in stride(from: axis, to: one.count, by: 2).map { one[$0] } } }, 0)
            let isSame = abs(there.count - here.count) <= 2 * max(1, own.filter { $0 == .close }.count)
                && [0, 1].allSatisfy { axis in abs((box.flat(there, axis).min() ?? 0) - (box.flat(here, axis).min() ?? 0)) < 1 && abs((box.flat(there, axis).max() ?? 0) - (box.flat(here, axis).max() ?? 0)) < 1 }
                && there.allSatisfy { one in here.contains { other in one.suffix(2).elementsEqual(other.suffix(2)) { abs($0 - $1) < 1 } } }
            if !isSame { wrong += 1; if wrong < 6 { Issue.record("glyph \(glyph) of \(row[0]) \(row[1]) \(row[2]): \(here) is not \(there)") } }
        }
        #expect(wrong == 0)
    }

    // MARK: Lines

    @Test func aLineIsAsWideAsItsGlyphsGo() {
        let line = line("GLASS"), run = (CTLineGetGlyphRuns(line) as! [CTRun])[0]
        var positions = [CGPoint](repeating: .zero, count: 5), advances = [CGSize](repeating: .zero, count: 5), ascent: CGFloat = 0, descent: CGFloat = 0
        CTRunGetPositions(run, CFRange(location: 0, length: 5), &positions)
        CTRunGetAdvances(run, CFRange(location: 0, length: 5), &advances)
        let width = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
        #expect(CTLineGetGlyphRuns(line).count == 1 && CTLineGetGlyphCount(line) == 5 && positions[0] == .zero)
        for index in 1..<5 { #expect(abs(positions[index].x - positions[index - 1].x - advances[index - 1].width) < 1e-6) }
        #expect(abs(width - Double(positions[4].x + advances[4].width)) < 1e-6 && ascent == 19.375 && abs(descent - 4.824) < 0.001)
        #expect(CTRunGetGlyphsPtr(run)![1] == glyphs(run)[1] && glyphs(run)[3] == glyphs(run)[4])
        // The outline is as tall as a capital, and stands on the baseline.
        let path = CTFontCreatePathForGlyph(font(), glyphs(run)[1], nil)!
        #expect(abs(path.boundingBox.minY) < 0.01 && abs(path.boundingBox.maxY - CTFontGetCapHeight(font())) < 0.05)
        var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 5, ty: 0)
        #expect(CTFontCreatePathForGlyph(font(), glyphs(run)[1], &flip)!.boundingBox.maxY < 0.01)
    }
    @Test func theStrokesOfALetterAreOneArea() {
        // An A has its outside and the hole in it, though its font lays a bar over two legs; an S keeps its curves.
        func contours(_ letter: String) -> [CGPath._Element] {
            CTFontCreatePathForGlyph(font(92, "AvenirNext-DemiBold"), CTFontGetGlyphWithName(font(92, "AvenirNext-DemiBold"), letter as CFString), nil)!._elements
        }
        for (letter, count) in [("A", 2), ("L", 1), ("O", 2), ("S", 1), ("B", 3), ("K", 1), ("t", 1), ("f", 1)] {
            let path = CGPath(_elements: contours(letter)), lines = path.lines()
            #expect(lines.count == count, "\(letter)")
            // Whatever is in, is in once, and all outsides go around the same way.
            #expect(lines.map(\.area).filter { $0 < 0 }.count == 1, "\(letter)")
            #expect(path.normalized() == path)
        }
        #expect(contours("S").contains { if case .quadCurve = $0 { true } else { false } })
    }
    @Test func oneAreaCoversWhatTheStrokesDo() {
        // Letters whose strokes meet in many ways, at the weights and sizes that place their points anew each time.
        let letters = "AKRXfktwĄĘĮŲąęįųÇŞŢçşţĐØŁđøłŦŧĦħÆŒæœ&@$%#"
        for size in [12.0, 16, 27] {
            for name in ["Regular", "AvenirNext-DemiBold", "Heavy"] {
                let face = CTFontCreateWithName(name, size, nil).face!
                for letter in letters.unicodeScalars {
                    var glyph: [CGGlyph] = [0]
                    guard CTFontGetGlyphsForCharacters(CTFontCreateWithName(name, size, nil), Array(String(letter).utf16), &glyph, 1) else { continue }
                    let strokes = CGPath(_elements: face.outline(Int(glyph[0]))), area = face.area(Int(glyph[0])), box = strokes.boundingBox
                    let (a, b) = (strokes.lines(), area.lines())
                    var wrong = 0
                    for x in 0..<13 {
                        for y in 0..<13 {
                            let p = CGPoint(x: box.minX + box.width * (CGFloat(x) + 0.37) / 13, y: box.minY + box.height * (CGFloat(y) + 0.41) / 13)
                            if CGPath.contains(a, p, eoFill: false) != CGPath.contains(b, p, eoFill: false) { wrong += 1 }
                        }
                    }
                    #expect(wrong == 0, "\(letter) \(name) \(size)")
                }
            }
        }
    }
    @Test func aPathOfItsOwnStaysAsItWas() {
        let path = CGMutablePath()
        path.addRect(CGRect(x: 0, y: 0, width: 10, height: 10))
        let made = [path.normalized(), path.union(CGMutablePath())]
        path.addRect(CGRect(x: 50, y: 50, width: 10, height: 10))
        #expect(made.allSatisfy { $0.boundingBox == CGRect(x: 0, y: 0, width: 10, height: 10) })
        // The transform is that of the point.
        let box = CGPath(rect: CGRect(x: 0, y: 0, width: 10, height: 10), transform: nil), way = CGAffineTransform(translationX: -100, y: 0)
        #expect(box.contains(CGPoint(x: 105, y: 5), transform: way) && !box.contains(CGPoint(x: 5, y: 5), transform: way))
    }
    @Test func whatNoFontHereWritesHasNoShape() {
        let runs = CTLineGetGlyphRuns(line("ab中文c")) as! [CTRun]
        #expect(runs.count == 3 && glyphs(runs[1]) == [0, 0] && CTFontCreatePathForGlyph(font(), 0, nil) == nil)
        // It has its room in the line, as wide as the browser writes it.
        #expect(CTRunGetTypographicBounds(runs[1], CFRange(), nil, nil, nil) == 40 && CTRunGetStringRange(runs[1]) == CFRange(location: 2, length: 2))
        var found = [CGGlyph](repeating: 9, count: 4)
        #expect(!CTFontGetGlyphsForCharacters(font(), Array("a中\u{1F600}".utf16), &found, 4) && found[0] != 0 && found[1...] == [0, 0, 0])
        #expect(CTFontGetGlyphsForCharacters(font(), Array("ab".utf16), &found, 2))
        #expect(CTFontGetGlyphWithName(font(), "A") == glyphs((CTLineGetGlyphRuns(line("A")) as! [CTRun])[0])[0] && CTFontGetGlyphWithName(font(), "no such") == 0)
        // A space has a glyph and no outline.
        #expect(CTFontCreatePathForGlyph(font(), CTFontGetGlyphWithName(font(), "space"), nil) == nil)
    }
    @Test func runsAreAsLongAsTheirAttributes() {
        let text = NSMutableAttributedString(string: "thin BOLD", attributes: [.font: font(20, "Thin")])
        text.addAttribute(.font, value: font(20, "AvenirNext-DemiBold"), range: NSRange(location: 5, length: 4))
        let runs = CTLineGetGlyphRuns(CTLineCreateWithAttributedString(text)) as! [CTRun]
        #expect(runs.map { CTRunGetStringRange($0).length } == [5, 4])
        #expect((CTRunGetAttributes(runs[1])[.font] as? CTFont)?._weight == .semibold)
        // Heavier strokes are wider.
        let bar = CGGlyph(CTFontGetGlyphWithName(font(), "l"))
        func stroke(_ name: String) -> CGFloat { CTFontCreatePathForGlyph(font(20, name), bar, nil)!.boundingBox.width }
        #expect(stroke("Thin") < stroke("Regular") && stroke("Regular") < stroke("Bold") && stroke("Bold") < stroke("Black"))
    }
    @Test func roomBetweenLetters() {
        let plain = CTLineGetTypographicBounds(line("AVAV"), nil, nil, nil)
        #expect(abs(CTLineGetTypographicBounds(line("AVAV", [kCTTrackingAttributeName: 2]), nil, nil, nil) - plain - 8) < 1e-6)
        #expect(CTLineGetTypographicBounds(line("AVAV", [kCTKernAttributeName: 0]), nil, nil, nil) > plain)
        let raised = CTLineGetGlyphRuns(line("a", [kCTBaselineOffsetAttributeName: 3])) as! [CTRun]
        #expect(CTRunGetPositionsPtr(raised[0])![0].y == 3)
        #expect(CTLineGetTypographicBounds(line("a\n"), nil, nil, nil) == CTLineGetTypographicBounds(line("a"), nil, nil, nil))
        #expect(CTLineGetTypographicBounds(line("\ta"), nil, nil, nil) == 28 + CTLineGetTypographicBounds(line("a"), nil, nil, nil))
    }
    @Test func placesInTheText() {
        let line = line("one two  ")
        var other: CGFloat = 0
        for index in 0...9 {
            let x = CTLineGetOffsetForStringIndex(line, index, &other)
            #expect(CTLineGetStringIndexForPosition(line, CGPoint(x: x + 0.01, y: 0)) == index && other == x)
        }
        let space = Double(CTLineGetOffsetForStringIndex(line, 9, nil) - CTLineGetOffsetForStringIndex(line, 7, nil))
        #expect(abs(CTLineGetTrailingWhitespaceWidth(line) - space) < 1e-6)
        let width = CTLineGetTypographicBounds(line, nil, nil, nil) - space
        #expect(abs(CTLineGetPenOffsetForFlush(line, 1, 200) - (200 - width)) < 1e-6 && abs(CTLineGetPenOffsetForFlush(line, 0.5, 200) - (200 - width) / 2) < 1e-6)
        var edges: [Int] = []
        CTLineEnumerateCaretOffsets(line) { _, index, _, isEnough in edges.append(index); isEnough.pointee = index == 2 }
        #expect(edges == [0, 0, 1, 1, 2])
    }
    @Test func linesAreCutAndStretched() {
        let long = line("a line that is cut"), mark = line("\u{2026}"), whole = CTLineGetTypographicBounds(long, nil, nil, nil)
        for kind in [CTLineTruncationType.start, .middle, .end] {
            let cut = CTLineCreateTruncatedLine(long, 80, kind, mark)!, runs = CTLineGetGlyphRuns(cut) as! [CTRun], all = runs.flatMap(glyphs), width = CTLineGetTypographicBounds(cut, nil, nil, nil)
            let place = all.firstIndex(of: glyphs((CTLineGetGlyphRuns(mark) as! [CTRun])[0])[0])!
            #expect(width <= 80 && width > 60 && (kind == .start ? place == 0 : kind == .end ? place == all.count - 1 : place > 0 && place < all.count - 1))
            #expect(CTRunGetPositionsPtr(runs[0])![0].x == 0)
        }
        #expect(CTLineCreateTruncatedLine(long, 1, .end, mark) == nil && CTLineCreateTruncatedLine(long, whole + 1, .end, mark) === long)
        #expect(abs(CTLineGetTypographicBounds(CTLineCreateJustifiedLine(long, 1, whole + 40)!, nil, nil, nil) - whole - 40) < 1e-6)
        #expect(abs(CTLineGetTypographicBounds(CTLineCreateJustifiedLine(long, 0.5, whole + 40)!, nil, nil, nil) - whole - 20) < 1e-6)
    }
    @Test func whatGoesFromTheRightTurnsAround() {
        // Two words that go from the right in a line that goes from the left, with a number in the second.
        let runs = CTLineGetGlyphRuns(line("ab \u{5D0}\u{5D1} \u{5D2}12")) as! [CTRun]
        let starts = runs.flatMap { run in (0..<CTRunGetGlyphCount(run)).map { CTRunGetStringIndicesPtr(run)![$0] } }
        #expect(starts == [0, 1, 2, 7, 8, 6, 5, 4, 3])
        #expect(runs.contains { CTRunGetStatus($0).contains(.rightToLeft) && glyphs($0) == [0, 0] })
    }
    @Test func aFontIsTheBestMatchOfItsName() {
        #expect(CTFontGetSize(CTFontCreateWithName("Helvetica-Bold", 0, nil)) == 12 && CTFontGetSymbolicTraits(font(10, "Helvetica-Bold")) == .traitBold)
        #expect(CTFontGetSymbolicTraits(font(10, "Menlo-Regular")) == .traitMonoSpace)
        #expect(CTFontCreateCopyWithSymbolicTraits(font(), 0, nil, .traitBold, .traitBold)?._weight == .bold && CTFontCreateCopyWithSymbolicTraits(font(), 0, nil, .traitExpanded, .traitExpanded) == nil)
        #expect(CTFontCreateUIFontForLanguage(.none, 0, nil) == nil && CTFontGetUnitsPerEm(font()) == 2048 && CTFontGetGlyphCount(font()) == 2933)
        // Letters of code have one width.
        var glyphs = [CTFontGetGlyphWithName(font(10, "Menlo"), "i"), CTFontGetGlyphWithName(font(10, "Menlo"), "W")], widths = [CGSize.zero, .zero]
        CTFontGetAdvancesForGlyphs(font(10, "Menlo"), .horizontal, &glyphs, &widths, 2)
        #expect(widths[0].width > 0 && widths[0] == widths[1])
    }
    /// All that a font says of itself, of its glyphs and of a line goes by its matrix alike.
    @Test(arguments: ["Regular", "Menlo"], [(2.0, 2.0), (1, 3), (0.5, 1)]) func aMatrixIsForAllThatAFontSays(name: String, by: (across: Double, down: Double)) {
        var matrix = CGAffineTransform(a: by.across, b: 0, c: 0.2, d: by.down, tx: 0, ty: 0)
        let plain = font(20, name), other = CTFontCreateWithName(name, 20, &matrix), (across, down) = (CGFloat(by.across), CGFloat(by.down))
        func isNear(_ one: CGFloat, _ two: CGFloat) -> Bool { abs(one - two) < 1e-4 }
        for (index, tell) in [CTFontGetAscent, CTFontGetDescent, CTFontGetLeading, CTFontGetCapHeight, CTFontGetXHeight, CTFontGetUnderlinePosition, CTFontGetUnderlineThickness].enumerated() {
            #expect(isNear(tell(other), tell(plain) * down) && (tell(plain) != 0 || index == 2), "\(index)")
        }
        #expect(isNear(CTFontGetBoundingBox(other).height, CTFontGetBoundingBox(plain).height * down))
        var glyphs = ["A", "B", "i"].map { CTFontGetGlyphWithName(plain, $0) }, advances = [CGSize](repeating: .zero, count: 3)
        for (orientation, times) in [(CTFontOrientation.horizontal, across), (.vertical, down)] {
            let sum = CTFontGetAdvancesForGlyphs(other, orientation, &glyphs, &advances, 3)
            #expect(isNear(CGFloat(sum), orientation == .horizontal ? advances.reduce(0) { $0 + $1.width } : advances.reduce(0) { $0 - $1.height }))
            #expect(isNear(CGFloat(sum), CGFloat(CTFontGetAdvancesForGlyphs(plain, orientation, &glyphs, nil, 3)) * times))
        }
        // An accent goes with its letter, and what the browser writes is as much larger.
        for text in ["AB i", "x\u{328}\u{301}", "a中"] {
            func made(_ font: CTFont) -> CTLine { CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName): font])) }
            func places(_ line: CTLine) -> [CGPoint] { (CTLineGetGlyphRuns(line) as! [CTRun]).flatMap { Array($0.positions.all) } }
            var (up, plainUp): (CGFloat, CGFloat) = (0, 0)
            #expect(isNear(CGFloat(CTLineGetTypographicBounds(made(other), &up, nil, nil)), CGFloat(CTLineGetTypographicBounds(made(plain), &plainUp, nil, nil)) * across) && isNear(up, plainUp * down))
            for (one, two) in zip(places(made(other)), places(made(plain))) { #expect(isNear(one.x, two.x * across + two.y * 0.2) && isNear(one.y, two.y * down)) }
        }
    }
    @Test func howTheBoundsOfALineAreTaken() {
        let quoted = line("\u{201C}Oh, no.\u{201D}  "), inside = CTLineGetBoundsWithOptions(quoted, [])
        func width(_ text: String) -> CGFloat { CGFloat(CTLineGetTypographicBounds(line(text), nil, nil, nil)) }
        let hanging = CTLineGetBoundsWithOptions(quoted, .useHangingPunctuation)
        // The mark at either end is in the margin, and that within the line is not.
        #expect(abs(hanging.minX - CTLineGetOffsetForStringIndex(quoted, 1, nil)) < 1e-6 && abs(hanging.maxX - CTLineGetOffsetForStringIndex(quoted, 8, nil)) < 1e-6 && hanging.height == inside.height)
        #expect(CTLineGetBoundsWithOptions(quoted, [.useHangingPunctuation, .useGlyphPathBounds]).minX > hanging.minX)
        #expect(CTLineGetBoundsWithOptions(line("Oh"), .useHangingPunctuation) == CTLineGetBoundsWithOptions(line("Oh"), []) && CTLineGetBoundsWithOptions(line("..."), .useHangingPunctuation).width == width("..."))
        // Without edges that the font says for the eye they are those of its height and of the glyphs' ways, whatever is said of outlines.
        #expect(CTLineGetBoundsWithOptions(quoted, [.useOpticalBounds, .useGlyphPathBounds]) == CTLineGetBoundsWithOptions(quoted, .excludeTypographicLeading))
    }
}
