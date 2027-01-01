/// What is heard, or hears, for as long as the app has its sound: `AVAudioSession` stops it when the app gives that up.
protocol Sounding: AnyObject {
    @MainActor func silence()
}
@MainActor enum Sounds {
    private struct Weak { weak var thing: (any Sounding)? }
    private static var going: [ObjectIdentifier: Weak] = [:]
    /// Each tells it of itself, whenever it begins or stands still.
    static func set(_ thing: any Sounding, isGoing: Bool) {
        // A place may be that of one that is gone.
        going = going.filter { $1.thing != nil }
        going[ObjectIdentifier(thing)] = isGoing ? Weak(thing: thing) : nil
    }
    /// Whether there was anything.
    static func silenceAll() -> Bool {
        let all = going.values.compactMap(\.thing)
        all.forEach { $0.silence() }
        return !all.isEmpty
    }
}
