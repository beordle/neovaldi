import CoreGraphics
import Foundation
import UIKit

public struct CTRunStatus: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let rightToLeft = Self(rawValue: 1), nonMonotonic = Self(rawValue: 1 << 1), hasNonIdentityMatrix = Self(rawValue: 1 << 2)
}

/// Glyphs beside each other with the same attributes and one direction, from left to right.
public final class CTRun: @unchecked Sendable {
    /// Numbers that whoever asks for them may keep a pointer to, for as long as the run is there.
    final class Row<Element> {
        let all: UnsafeMutableBufferPointer<Element>
        init(_ elements: [Element]) {
            all = .allocate(capacity: elements.count)
            _ = all.initialize(from: elements)
        }
        deinit { all.deinitialize(); all.deallocate() }
        var pointer: UnsafePointer<Element>? { all.isEmpty ? nil : UnsafePointer(all.baseAddress!) }
        func copy(_ range: CFRange, _ buffer: UnsafeMutablePointer<Element>) { for (index, element) in all[CTRun.part(range, all.count)].enumerated() { buffer[index] = element } }
    }
    let glyphs: Row<CGGlyph>, positions: Row<CGPoint>, advances: Row<CGSize>, indices: Row<CFIndex>
    let attributes: [NSAttributedString.Key: Any], font: CTFont, range: CFRange, status: CTRunStatus
    /// How far it is raised as a whole.
    let shift: CGFloat
    let pieces: [Piece]

    /// A glyph before it has its place in the line.
    struct Piece {
        var glyph: Int, cluster: Int, advance: Double, x = 0.0, y = 0.0
        /// Whether the line may end after it, and grow and shrink there; whether it is a space, and whether it is a mark that
        /// may hang over the end of the line.
        var isSpace = false, hangs = false
    }
    init(_ pieces: [Piece], _ attributes: [NSAttributedString.Key: Any], _ font: CTFont, _ range: CFRange, isRightToLeft: Bool, shift: CGFloat, from start: Double) {
        (self.pieces, self.attributes, self.font, self.range, self.shift) = (pieces, attributes, font, range, shift)
        self.start = start
        var at = start
        var places: [CGPoint] = []
        for piece in pieces {
            places.append(CGPoint(x: at + piece.x, y: piece.y + Double(shift)))
            at += piece.advance
        }
        glyphs = Row(pieces.map { CGGlyph($0.glyph) })
        positions = Row(places)
        advances = Row(pieces.map { CGSize(width: $0.advance, height: 0) })
        indices = Row(pieces.map(\.cluster))
        var status: CTRunStatus = isRightToLeft ? .rightToLeft : []
        let steps = zip(pieces, pieces.dropFirst())
        if !steps.allSatisfy({ isRightToLeft ? $0.cluster >= $1.cluster : $0.cluster <= $1.cluster }) { status.insert(.nonMonotonic) }
        if !font._matrix.isIdentity { status.insert(.hasNonIdentityMatrix) }
        self.status = status
    }
    /// No length means all from there on.
    static func part(_ range: CFRange, _ count: Int) -> Range<Int> {
        let start = min(max(range.location, 0), count)
        return start..<(range.length == 0 ? count : min(max(start + range.length, start), count))
    }
    func moved(by length: Double) -> CTRun { CTRun(pieces, attributes, font, range, isRightToLeft: status.contains(.rightToLeft), shift: shift, from: start + length) }
    /// Where its first glyph would be if the font moved it nowhere.
    let start: Double
    var width: Double { pieces.reduce(0) { $0 + $1.advance } }
}

public func CTRunGetGlyphCount(_ run: CTRun) -> CFIndex { run.glyphs.all.count }
public func CTRunGetAttributes(_ run: CTRun) -> CFDictionary { run.attributes }
public func CTRunGetStatus(_ run: CTRun) -> CTRunStatus { run.status }
public func CTRunGetStringRange(_ run: CTRun) -> CFRange { run.range }

public func CTRunGetGlyphsPtr(_ run: CTRun) -> UnsafePointer<CGGlyph>? { run.glyphs.pointer }
/// 0 for a character that no font here has a glyph for: the browser writes it.
public func CTRunGetGlyphs(_ run: CTRun, _ range: CFRange, _ buffer: UnsafeMutablePointer<CGGlyph>) { run.glyphs.copy(range, buffer) }
/// From where the line begins, on its baseline; y goes up.
public func CTRunGetPositionsPtr(_ run: CTRun) -> UnsafePointer<CGPoint>? { run.positions.pointer }
public func CTRunGetPositions(_ run: CTRun, _ range: CFRange, _ buffer: UnsafeMutablePointer<CGPoint>) { run.positions.copy(range, buffer) }
public func CTRunGetAdvancesPtr(_ run: CTRun) -> UnsafePointer<CGSize>? { run.advances.pointer }
public func CTRunGetAdvances(_ run: CTRun, _ range: CFRange, _ buffer: UnsafeMutablePointer<CGSize>) { run.advances.copy(range, buffer) }
/// The character of the line's text that each glyph came of.
public func CTRunGetStringIndicesPtr(_ run: CTRun) -> UnsafePointer<CFIndex>? { run.indices.pointer }
public func CTRunGetStringIndices(_ run: CTRun, _ range: CFRange, _ buffer: UnsafeMutablePointer<CFIndex>) { run.indices.copy(range, buffer) }

/// Apart from what the font's own rules move, such as an accent on its letter: that is in the origins.
public func CTRunGetBaseAdvancesAndOrigins(_ runRef: CTRun, _ range: CFRange, _ advancesBuffer: UnsafeMutablePointer<CGSize>?, _ originsBuffer: UnsafeMutablePointer<CGPoint>?) {
    for (index, piece) in runRef.pieces[CTRun.part(range, runRef.pieces.count)].enumerated() {
        advancesBuffer?[index] = CGSize(width: piece.advance, height: 0)
        originsBuffer?[index] = CGPoint(x: piece.x, y: piece.y)
    }
}
@discardableResult
public func CTRunGetTypographicBounds(_ run: CTRun, _ range: CFRange, _ ascent: UnsafeMutablePointer<CGFloat>?, _ descent: UnsafeMutablePointer<CGFloat>?, _ leading: UnsafeMutablePointer<CGFloat>?) -> Double {
    ascent?.pointee = CTFontGetAscent(run.font)
    descent?.pointee = CTFontGetDescent(run.font)
    leading?.pointee = CTFontGetLeading(run.font)
    return run.pieces[CTRun.part(range, run.pieces.count)].reduce(0) { $0 + $1.advance }
}
/// What is to be done to each glyph before it is drawn: what the font was asked to be changed by.
public func CTRunGetTextMatrix(_ run: CTRun) -> CGAffineTransform { run.font._matrix }
