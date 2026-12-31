@_exported import CoreAudioTypes
@_exported import Foundation

public typealias AVAudioChannelCount = UInt32
public enum AVAudioCommonFormat: UInt, Sendable { case otherFormat = 0, pcmFormatFloat32, pcmFormatFloat64, pcmFormatInt16, pcmFormatInt32 }
public enum AVAudioQuality: Int, Sendable { case min = 0, low = 0x20, medium = 0x40, high = 0x60, max = 0x7F }

public let AVFormatIDKey = "AVFormatIDKey", AVSampleRateKey = "AVSampleRateKey", AVNumberOfChannelsKey = "AVNumberOfChannelsKey"
public let AVLinearPCMBitDepthKey = "AVLinearPCMBitDepthKey", AVLinearPCMIsBigEndianKey = "AVLinearPCMIsBigEndianKey", AVLinearPCMIsFloatKey = "AVLinearPCMIsFloatKey"
public let AVLinearPCMIsNonInterleaved = "AVLinearPCMIsNonInterleaved"
public let AVEncoderAudioQualityKey = "AVEncoderQualityKey", AVEncoderBitRateKey = "AVEncoderBitRateKey", AVEncoderBitRatePerChannelKey = "AVEncoderBitRatePerChannelKey", AVEncoderBitDepthHintKey = "AVEncoderBitDepthHintKey"

/// What the samples of a sound are like, by its settings.
open class AVAudioFormat: NSObject, @unchecked Sendable {
    public let settings: [String: Any]
    init(_ settings: [String: Any]) { self.settings = settings }
    /// Nil for settings without a format, a rate, and channels.
    public convenience init?(settings: [String: Any]) {
        let read = Settings(settings)
        guard read.format != nil, let rate = read.rate, rate > 0, let channels = read.channels, channels > 0 else { return nil }
        self.init(settings)
    }
    public convenience init?(standardFormatWithSampleRate sampleRate: Double, channels: AVAudioChannelCount) { self.init(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: channels, interleaved: false) }
    public convenience init?(commonFormat format: AVAudioCommonFormat, sampleRate: Double, channels: AVAudioChannelCount, interleaved: Bool) {
        let (bits, isFloat): (Int, Bool)
        switch format {
        case .pcmFormatFloat32: (bits, isFloat) = (32, true)
        case .pcmFormatFloat64: (bits, isFloat) = (64, true)
        case .pcmFormatInt16: (bits, isFloat) = (16, false)
        case .pcmFormatInt32: (bits, isFloat) = (32, false)
        case .otherFormat: return nil
        }
        // More than two channels are nothing without a layout that says where each is.
        guard sampleRate > 0, (1...2).contains(channels) else { return nil }
        self.init([AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: Int(channels), AVLinearPCMBitDepthKey: bits,
                   AVLinearPCMIsFloatKey: isFloat, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: !interleaved])
    }
    var read: Settings { Settings(settings) }
    open var sampleRate: Double { read.rate ?? 0 }
    open var channelCount: AVAudioChannelCount { AVAudioChannelCount(read.channels ?? 0) }
    /// For samples; what is encoded is mixed by its own rules.
    open var isInterleaved: Bool { !(settings[AVLinearPCMIsNonInterleaved] as? Bool ?? false) }
    open var commonFormat: AVAudioCommonFormat {
        guard read.format == kAudioFormatLinearPCM, !read.isBigEndian else { return .otherFormat }
        return switch (read.bits, read.isFloat) { case (32, true): .pcmFormatFloat32; case (64, true): .pcmFormatFloat64; case (16, false): .pcmFormatInt16; case (32, false): .pcmFormatInt32; default: .otherFormat }
    }
    /// The one that is easiest to calculate with.
    open var isStandard: Bool { commonFormat == .pcmFormatFloat32 && !isInterleaved }
    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AVAudioFormat else { return false }
        return read == other.read && isInterleaved == other.isInterleaved
    }
    open override var hash: Int { read.hashValue }
    open override var description: String { "\(read.channels ?? 0) ch, \(sampleRate) Hz, \(read.format.map(letters) ?? "?")" }
}

/// Settings as apps write them, with whatever kinds of numbers.
struct Settings: Hashable {
    var format: AudioFormatID?, rate: Double?, channels: Int?, bits: Int, depth: Int, isFloat, isBigEndian: Bool, bitrate: Int?
    init(_ settings: [String: Any]) {
        func number(_ key: String) -> Double? {
            switch settings[key] {
            case let value as any BinaryInteger: Double(value)
            case let value as any BinaryFloatingPoint: Double(value)
            case let value as NSNumber: value.doubleValue
            default: nil
            }
        }
        func bool(_ key: String) -> Bool { settings[key] as? Bool ?? (number(key).map { $0 != 0 } ?? false) }
        (format, rate, channels) = (number(AVFormatIDKey).map { AudioFormatID($0) }, number(AVSampleRateKey), number(AVNumberOfChannelsKey).map { Int($0) })
        (bits, isFloat, isBigEndian) = (number(AVLinearPCMBitDepthKey).map { Int($0) } ?? 16, bool(AVLinearPCMIsFloatKey), bool(AVLinearPCMIsBigEndianKey))
        depth = number(AVEncoderBitDepthHintKey).map { Int($0) } ?? 16
        bitrate = number(AVEncoderBitRateKey).map { Int($0) } ?? number(AVEncoderBitRatePerChannelKey).map { Int($0) * (channels ?? 1) }
        guard bitrate == nil, let quality = number(AVEncoderAudioQualityKey) else { return }
        // For each channel.
        bitrate = (quality < 0x20 ? 24000 : quality < 0x40 ? 32000 : quality < 0x60 ? 48000 : quality < 0x7F ? 64000 : 96000) * (channels ?? 1)
    }
}
func letters(_ id: AudioFormatID) -> String { String(String.UnicodeScalarView([24, 16, 8, 0].compactMap { Unicode.Scalar((id >> $0) & 0xFF) })) }
func number(_ letters: String) -> UInt32 { letters.unicodeScalars.reduce(0) { $0 << 8 | $1.value } }

/// Why a file is not played or written, by the numbers that Apple's audio files have for it.
func fileError(_ letters: String, _ reason: String) -> NSError { NSError(domain: NSOSStatusErrorDomain, code: Int(number(letters)), userInfo: [NSLocalizedDescriptionKey: reason]) }
