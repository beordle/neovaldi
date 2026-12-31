import Foundation

/// How words are to be read out; nil where what is around them decides.
struct SpeechStyle: Equatable {
    /// From -1, low, to 1, high.
    var pitch: Double?
    var spellsOut, readsPunctuation: Bool?
    func inside(_ outer: SpeechStyle) -> SpeechStyle {
        SpeechStyle(pitch: pitch ?? outer.pitch, spellsOut: spellsOut ?? outer.spellsOut, readsPunctuation: readsPunctuation ?? outer.readsPunctuation)
    }
    var isPlain: Bool { (pitch ?? 0) == 0 && spellsOut != true && readsPunctuation != true }
}
/// A part of a text that is read in a way of its own, as a browser counts characters.
struct SpeechRun: Equatable {
    var range: Range<Int>
    var style: SpeechStyle
    /// For the page.
    var parts: [String: Any] {
        var parts: [String: Any] = ["range": [range.lowerBound, range.upperBound]]
        if let pitch = style.pitch, pitch != 0 { parts["pitch"] = pitch }
        if style.spellsOut == true { parts["spellsOut"] = true }
        if style.readsPunctuation == true { parts["punctuation"] = true }
        return parts
    }
}
extension [SpeechRun] {
    /// The words that come next are to be read so.
    mutating func add(_ range: Range<Int>, _ style: SpeechStyle) {
        guard !range.isEmpty, !style.isPlain else { return }
        if let last, last.style == style, last.range.upperBound == range.lowerBound { self[count - 1].range = last.range.lowerBound..<range.upperBound } else { append(SpeechRun(range: range, style: style)) }
    }
}

/// What kind of text it is, by which a screen reader chooses how to read it.
public struct AccessibilityTextContentType: Equatable, Sendable {
    /// As the page knows it.
    let name: String
    private init(_ name: String) { self.name = name }
    public static let plain = AccessibilityTextContentType("plain"), console = AccessibilityTextContentType("console"), fileSystem = AccessibilityTextContentType("fileSystem")
    public static let messaging = AccessibilityTextContentType("messaging"), narrative = AccessibilityTextContentType("narrative"), sourceCode = AccessibilityTextContentType("sourceCode")
    public static let spreadsheet = AccessibilityTextContentType("spreadsheet"), wordProcessing = AccessibilityTextContentType("wordProcessing")
}

extension Text {
    nonisolated private func spoken(_ change: (inout TextRunStyle) -> Void) -> Text { var copy = self; change(&copy.style); return copy }
    /// Letter by letter.
    nonisolated public func speechSpellsOutCharacters(_ value: Bool = true) -> Text { spoken { $0.speech.spellsOut = value } }
    nonisolated public func speechAlwaysIncludesPunctuation(_ value: Bool = true) -> Text { spoken { $0.speech.readsPunctuation = value } }
    /// Lower down to -1, higher up to 1.
    nonisolated public func speechAdjustedPitch(_ value: Double) -> Text { spoken { $0.speech.pitch = min(max(value, -1), 1) } }
    /// What is announced of it waits for what is being read, or else interrupts it.
    nonisolated public func speechAnnouncementsQueued(_ value: Bool = true) -> Text { spoken { $0.waits = value } }
    nonisolated public func accessibilityTextContentType(_ value: AccessibilityTextContentType) -> Text { spoken { $0.contentType = value } }
    nonisolated public func accessibilityHeading(_ level: AccessibilityHeadingLevel) -> Text { spoken { $0.heading = level } }
}
extension View {
    nonisolated public func speechSpellsOutCharacters(_ value: Bool = true) -> some View { environment(\.textStyle.speech.spellsOut, value) }
    nonisolated public func speechAlwaysIncludesPunctuation(_ value: Bool = true) -> some View { environment(\.textStyle.speech.readsPunctuation, value) }
    nonisolated public func speechAdjustedPitch(_ value: Double) -> some View { environment(\.textStyle.speech.pitch, min(max(value, -1), 1)) }
    nonisolated public func speechAnnouncementsQueued(_ value: Bool = true) -> some View { environment(\.textStyle.waits, value) }
}
