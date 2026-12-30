import Foundation
import HostServices
#if os(WASI)
import RunLoops
#endif

public let AVSpeechUtteranceMinimumSpeechRate: Float = 0, AVSpeechUtteranceMaximumSpeechRate: Float = 1, AVSpeechUtteranceDefaultSpeechRate: Float = 0.5
public enum AVSpeechBoundary: Int, Sendable { case immediate = 0, word }
public enum AVSpeechSynthesisVoiceQuality: Int, Sendable { case `default` = 1, enhanced, premium }

/// A voice of the browser. Some are those of a server, which is then sent the text: the browser's own settings tell which.
open class AVSpeechSynthesisVoice: NSObject, @unchecked Sendable {
    fileprivate struct Known: Decodable {
        struct Voice: Decodable, Equatable { let id, name, language: String, isLocal, isDefault: Bool }
        let language: String, voices: [Voice]
    }
    @MainActor fileprivate static var known: Known? { try? HostServices.now("speech.known")?.read() }
    private let voice: Known.Voice
    private init(_ voice: Known.Voice) { self.voice = voice }
    open class func speechVoices() -> [AVSpeechSynthesisVoice] { onMainNow { known?.voices.map { AVSpeechSynthesisVoice($0) } } ?? [] }
    public convenience init?(identifier: String) {
        guard let voice = onMainNow({ Self.known?.voices.first { $0.id == identifier } }) else { return nil }
        self.init(voice)
    }
    /// The one for a language, or that of the user; for a language without its region, one of any region.
    public convenience init?(language languageCode: String?) {
        guard let known = onMainNow({ Self.known }) else { return nil }
        let code = (languageCode ?? known.language).replacingOccurrences(of: "_", with: "-").lowercased()
        func pick(_ fits: (String) -> Bool) -> Known.Voice? {
            let all = known.voices.filter { fits($0.language.lowercased()) }
            return all.first { $0.isDefault } ?? all.first { $0.isLocal } ?? all.first
        }
        guard let voice = pick({ $0 == code }) ?? (code.contains("-") ? nil : pick { $0.split(separator: "-").first.map(String.init) == code }) else { return nil }
        self.init(voice)
    }
    open class func currentLanguageCode() -> String { onMainNow { known?.language } ?? Locale.current.identifier(.bcp47) }
    open var identifier: String { voice.id }
    open var name: String { voice.name }
    open var language: String { voice.language }
    open var quality: AVSpeechSynthesisVoiceQuality { .default }
    open override func isEqual(_ object: Any?) -> Bool { (object as? AVSpeechSynthesisVoice)?.voice == voice }
    open override var hash: Int { voice.id.hashValue }
}

/// A text to be read aloud.
open class AVSpeechUtterance: NSObject, @unchecked Sendable {
    public let speechString: String
    public init(string: String) { speechString = string }
    /// The browser has one for the language of the page if there is none here.
    open var voice: AVSpeechSynthesisVoice?
    open var rate = AVSpeechUtteranceDefaultSpeechRate
    /// From 0.5 to 2.
    open var pitchMultiplier: Float = 1
    open var volume: Float = 1
    open var preUtteranceDelay: TimeInterval = 0
    open var postUtteranceDelay: TimeInterval = 0
}

/// Reads texts aloud, one after the other.
///
/// A browser lets no page speak that the user has not touched. What is to be spoken before begins with the first touch. It speaks one text at a time: while
/// one of these speaks, or is paused, the others wait.
open class AVSpeechSynthesizer: NSObject, Sounding, @unchecked Sendable {
    private var queue: [AVSpeechUtterance] = [], call: HostCall?, waiting: Task<Void, Never>?, isBusy = false
    /// Of the one that is spoken: whether it is heard, whether its voice tells of words, whether something waits for the next, and whether it waits to go on.
    private var hasStarted = false, saysWords = false, pausesAtWord = false, stopsAtWord = false, isHeld = false
    open weak var delegate: (any AVSpeechSynthesizerDelegate)?
    public private(set) var isPaused = false
    open var isSpeaking: Bool { onMainNow { !queue.isEmpty } }
    /// The browser found other voices.
    public static let availableVoicesDidChangeNotification = NSNotification.Name("AVSpeechSynthesisAvailableVoicesDidChangeNotification")
    @MainActor private static var changes: HostCall?
    public override init() {
        super.init()
        onMain {
            guard Self.changes == nil else { return }
            Self.changes = HostServices.call("speech.changes") { if case .came = $0 { NotificationCenter.default.post(name: Self.availableVoicesDidChangeNotification, object: nil) } }
        }
    }
    deinit { waiting?.cancel() }

    /// One that waits its turn or is spoken cannot be put there again.
    open func speak(_ utterance: AVSpeechUtterance) {
        onMainNow {
            guard !queue.contains(where: { $0 === utterance }) else { return }
            queue.append(utterance)
            if queue.count == 1 { begin() }
            changed()
        }
    }
    @MainActor private func changed() { Sounds.set(self, isGoing: !queue.isEmpty && !isPaused) }
    @MainActor func silence() { cancelAll() }
    @MainActor private func begin() {
        guard let utterance = queue.first else { return }
        (isBusy, hasStarted, saysWords, pausesAtWord, stopsAtWord, isHeld) = (true, false, false, false, false, false)
        after(utterance.preUtteranceDelay) { [weak self] in self?.say(utterance) }
    }
    @MainActor private func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
        guard seconds > 0 else { return work() }
        waiting = Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { work() }
        }
    }
    @MainActor private func say(_ utterance: AVSpeechUtterance) {
        isHeld = isPaused
        guard !isHeld else { return }
        // Half is how a voice speaks by itself, a browser's 1; nought is slow, and one the fastest that can be followed.
        let rate = Double(min(1, max(0, utterance.rate)))
        var values: [String: Any] = ["text": utterance.speechString, "rate": rate <= 0.5 ? max(0.1, rate * 2) : 1 + (rate - 0.5) * 4, "pitch": Double(min(2, max(0.5, utterance.pitchMultiplier))), "volume": Double(min(1, max(0, utterance.volume)))]
        values["voice"] = utterance.voice?.identifier
        values["language"] = utterance.voice?.language
        call = HostServices.call("speech.speak", values) { [weak self] event in
            guard let self, queue.first === utterance else { return }
            switch event {
            case .came(let answer):
                struct Told: Decodable { let what: String, from, length: Int? }
                guard let told: Told = try? answer.read() else { return }
                switch told.what {
                case "started":
                    hasStarted = true
                    delegate?.speechSynthesizer(self, didStart: utterance)
                    if isPaused { tellPage("speech.pause") }
                case "word":
                    saysWords = true
                    if stopsAtWord { return cancelAll() }
                    if pausesAtWord { (pausesAtWord, _) = (false, pauseNow()) }
                    delegate?.speechSynthesizer(self, willSpeakRangeOfSpeechString: NSRange(location: told.from ?? 0, length: told.length ?? 0), utterance: utterance)
                default: break
                }
            case .ended: end { [weak self] in self.map { $0.delegate?.speechSynthesizer($0, didFinish: utterance) } }
            case .failed(let failure):
                print("AVSpeechSynthesizer: \(failure.message)")
                end { [weak self] in self.map { $0.delegate?.speechSynthesizer($0, didCancel: utterance) } }
            }
        }
    }
    @MainActor private func tellPage(_ function: String) { if let call { HostServices.tell(function, ["speech": call.number]) } }
    @MainActor private func end(_ tell: @escaping @MainActor () -> Void) {
        guard let utterance = queue.first else { return }
        call = nil
        after(utterance.postUtteranceDelay) { [weak self] in
            guard let self, queue.first === utterance else { return }
            queue.removeFirst()
            (isPaused, isBusy) = (false, false)
            changed()
            tell()
            // The delegate may have had it say more already.
            if !isBusy { begin() }
        }
    }
    @MainActor private func cancelAll() {
        let all = queue
        waiting?.cancel()
        call?.cancel()
        (queue, call, waiting, isPaused, isBusy) = ([], nil, nil, false, false)
        changed()
        for utterance in all { delegate?.speechSynthesizer(self, didCancel: utterance) }
    }
    @MainActor private func pauseNow() -> Bool {
        guard let utterance = queue.first, !isPaused else { return false }
        isPaused = true
        if hasStarted { tellPage("speech.pause") }
        changed()
        delegate?.speechSynthesizer(self, didPause: utterance)
        return true
    }

    /// Each of these tells whether there was something to be done.
    @discardableResult open func stopSpeaking(at boundary: AVSpeechBoundary) -> Bool {
        onMainNow {
            guard !queue.isEmpty else { return false }
            if boundary == .word, saysWords, !isPaused { stopsAtWord = true } else { cancelAll() }
            return true
        }
    }
    @discardableResult open func pauseSpeaking(at boundary: AVSpeechBoundary) -> Bool {
        onMainNow {
            guard !queue.isEmpty, !isPaused else { return false }
            guard boundary == .word, saysWords else { return pauseNow() }
            pausesAtWord = true
            return true
        }
    }
    @discardableResult open func continueSpeaking() -> Bool {
        onMainNow {
            guard isPaused, let utterance = queue.first else { return false }
            isPaused = false
            if isHeld { say(utterance) } else if hasStarted { tellPage("speech.resume") }
            changed()
            delegate?.speechSynthesizer(self, didContinue: utterance)
            return true
        }
    }
}

public protocol AVSpeechSynthesizerDelegate: NSObjectProtocol, Sendable {
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance)
    /// Before each word, for voices that say so.
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance)
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didPause utterance: AVSpeechUtterance)
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didContinue utterance: AVSpeechUtterance)
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance)
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance)
}
extension AVSpeechSynthesizerDelegate {
    public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {}
    public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) {}
    public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didPause utterance: AVSpeechUtterance) {}
    public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didContinue utterance: AVSpeechUtterance) {}
    public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {}
    public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {}
}
