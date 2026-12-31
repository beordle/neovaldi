import CoreGraphics
#if !os(WASI)
import Dispatch
#endif
import Foundation
import HostServices
import UIKit

/// The fonts that the page has files of: the one that English is written in, and the one of code. Chinese, and all else that these have no glyphs for, is
/// written by the browser, which tells nobody what its glyphs look like.
enum HeldFonts {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var files: [String: FontFile] = [:]
    nonisolated(unsafe) private static var faces: [Place: FontFace] = [:]
    private struct Place: Hashable { let name: String, weight: Int, size: Double }

    /// Nil where the page does not have it, or nobody can ask it now.
    private static func file(_ name: String) -> FontFile? {
        if let known = files[name] { return known }
        guard let data = onMain({ HostServices.now("fonts.file", ["name": name])?.content }) ?? nil, let file = FontFile(data) else { return nil }
        files[name] = file
        return file
    }
    /// The outlines of a font, as the engine draws it at that size: the strokes of small letters are heavier, and stand farther apart.
    static func face(_ font: CTFont) -> FontFace? {
        lock.lock()
        defer { lock.unlock() }
        let name = font._kind == .monospaced ? "RobotoMono" : "Inter", weight = (font._weight._step + 1) * 100
        guard let file = file(name) else { return nil }
        let place = Place(name: name, weight: weight, size: file.axes.first { $0.name == "opsz" }.map { min(max((Double(font.pointSize) * 2).rounded() / 2, $0.least), $0.most) } ?? 0)
        if let known = faces[place] { return known }
        // Text that grows little by little would leave one behind for every half point.
        if faces.count >= 32 { faces = [:] }
        let face = FontFace(file, ["wght": Double(weight), "opsz": place.size])
        faces[place] = face
        return face
    }
    /// How wide the browser writes what these fonts have no glyphs for.
    static func width(_ text: String, _ font: CTFont) -> Double? {
        onMain { UIDisplay._width(text, font).map { Double($0) } } ?? nil
    }
    /// The page is asked from where the views are; a page has no other threads. Elsewhere the answer is nil.
    private static func onMain<Answer: Sendable>(_ ask: @MainActor () -> Answer) -> Answer? {
        #if !os(WASI)
        // The main actor of Linux moves to another thread once the first one waits.
        guard Thread.isMainThread || DispatchQueue.getSpecific(key: mainQueue) != nil else { return nil }
        #endif
        return MainActor.assumeIsolated(ask)
    }
    #if !os(WASI)
    private static let mainQueue = {
        let key = DispatchSpecificKey<Bool>()
        DispatchQueue.main.setSpecific(key: key, value: true)
        return key
    }()
    #endif
}
extension CTFont {
    var face: FontFace? { HeldFonts.face(self) }
    /// From the font's units to points.
    var unit: Double { face.map { Double(pointSize) / Double($0.file.unitsPerEm) } ?? 0 }
}
