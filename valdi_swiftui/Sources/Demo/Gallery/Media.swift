import AVKit
import PhotosUI
import QuickLook
import SwiftUI

/// Films, sounds, recordings, texts read aloud and files to look at. `tools/media_check.mjs` uses it.
struct MediaGallery: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                FilmSection()
                SoundSection()
                RecorderSection()
                SpeechSection()
                LookSection()
            }.padding().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
private struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(verbatim: text).font(.footnote.monospacedDigit()).foregroundStyle(.secondary) }
}

private struct FilmSection: View {
    @State private var player = AVQueuePlayer()
    @State private var looper: AVPlayerLooper?
    @State private var chosen: PhotosPickerItem?
    @State private var film: URL?
    @State private var size = CGSize.zero
    @State private var status = AVPlayerItem.Status.unknown
    @State private var control = AVPlayer.TimeControlStatus.paused
    @State private var ends = 0
    @State private var still: CGImage?
    private var word: String { switch status { case .unknown: "unknown"; case .readyToPlay: "ready"; case .failed: "failed" } }
    private var state: String { switch control { case .paused: "paused"; case .waitingToPlayAtSpecifiedRate: "waiting"; case .playing: "playing" } }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Film").font(.title2.bold())
            Note("film \(word) \(Int(size.width))x\(Int(size.height)) \(state) ends \(ends)\(looper == nil ? "" : " loops")")
            VideoPlayer(player: player) { VStack { Text(verbatim: "Over the film").font(.caption2).foregroundStyle(.white).padding(4); Spacer() } }
                .frame(height: 210).clipShape(RoundedRectangle(cornerRadius: 16))
            HStack {
                PhotosPicker("Choose film", selection: $chosen, matching: .videos)
                Button("Loop") { loop() }.disabled(film == nil)
                if let still { Image(decorative: still, scale: 1).resizable().scaledToFit().frame(height: 36).accessibilityElement().accessibilityLabel("Still \(still.width)x\(still.height)") }
            }.buttonStyle(.bordered)
        }
        .onChange(of: chosen) { Task { if let url = try? await chosen?.loadTransferable(type: Film.self)?.url { await show(url) } } }
        .onReceive(player.publisher(for: \.currentItem?.status)) { status = $0 ?? .unknown }
        .onReceive(player.publisher(for: \.currentItem?.presentationSize)) { size = $0 ?? .zero }
        .onReceive(player.publisher(for: \.timeControlStatus)) { control = $0 }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { _ in ends += 1 }
    }
    private func show(_ url: URL) async {
        film = url
        looper = nil
        player.actionAtItemEnd = .pause
        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.maximumSize = CGSize(width: 96, height: 96)
        still = try? await generator.image(at: CMTime(value: 7, timescale: 1)).image
    }
    private func loop() {
        guard let film else { return }
        player.removeAllItems()
        player.actionAtItemEnd = .advance
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: film), timeRange: CMTimeRange(start: CMTime(value: 4, timescale: 1), duration: CMTime(value: 1, timescale: 2)))
        player.isMuted = true
        player.play()
    }
}
private struct Film: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { file in
            let kept = URL.temporaryDirectory.appending(path: "film-\(UUID().uuidString).\(file.file.pathExtension)")
            try FileManager.default.copyItem(at: file.file, to: kept)
            return Film(url: kept)
        }
    }
}

/// A tone that goes from one side to the other, as a file of samples.
private func tone() -> Data {
    let rate = 22050, count = rate * 2
    func bytes<T: FixedWidthInteger>(_ value: T) -> [UInt8] { withUnsafeBytes(of: value.littleEndian, Array.init) }
    var file = Array("RIFF".utf8) + bytes(UInt32(36 + count * 4)) + Array("WAVEfmt ".utf8) + bytes(UInt32(16)) + bytes(UInt16(1)) + bytes(UInt16(2)) + bytes(UInt32(rate))
    file += bytes(UInt32(rate * 4)) + bytes(UInt16(4)) + bytes(UInt16(16)) + Array("data".utf8) + bytes(UInt32(count * 4))
    for i in 0..<count {
        let place = Double(i) / Double(count), level = sin(Double(i) * 440 * 2 * .pi / Double(rate)) * 12000
        file += bytes(Int16(level * (1 - place))) + bytes(Int16(level * place))
    }
    return Data(file)
}

@MainActor @Observable private final class Listening: NSObject, AVAudioPlayerDelegate {
    private(set) var player: AVAudioPlayer?
    private(set) var note = "nothing"
    private(set) var level: Float = -160
    private(set) var finishes = 0
    func open(_ make: () throws -> AVAudioPlayer) {
        do {
            let player = try make()
            player.isMeteringEnabled = true
            player.delegate = self
            player.prepareToPlay()
            self.player = player
            note = String(format: "%.1f s, %d channels", player.duration, player.numberOfChannels)
        } catch { note = "error \((error as NSError).code)" }
    }
    func toggle() { if player?.isPlaying == true { player?.pause() } else { player?.play() } }
    func read() {
        player?.updateMeters()
        level = max(player?.averagePower(forChannel: 0) ?? -160, player?.averagePower(forChannel: 1) ?? -160)
    }
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { finishes += 1 }
}
private struct Meter: View {
    let level: Float
    var body: some View { ProgressView(value: Double(max(0, level + 60)), total: 60).accessibilityLabel("Level") }
}
private struct SoundSection: View {
    @State private var listening = Listening()
    @State private var loudest: Float = -160
    private let clock = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sound").font(.title2.bold())
            Note("sound \(listening.note) finished \(listening.finishes) loudest \(Int(loudest))")
            Meter(level: listening.level)
            Button("Play tone") { listening.toggle() }.buttonStyle(.bordered)
        }
        .onAppear { if listening.player == nil { listening.open { try AVAudioPlayer(data: tone()) } } }
        .onReceive(clock) { _ in
            guard listening.player?.isPlaying == true else { return }
            listening.read()
            loudest = max(loudest, listening.level)
        }
    }
}

@MainActor @Observable private final class Recording: NSObject, @preconcurrency AVAudioRecorderDelegate {
    private(set) var recorder: AVAudioRecorder?
    private(set) var note = "nothing"
    let url = URL.temporaryDirectory.appending(path: "note.m4a")
    private(set) var isRecording = false
    func start(_ settings: [String: Any], _ name: String) async {
        guard await AVAudioApplication.requestRecordPermission() else { return note = "refused" }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            let recorder = try AVAudioRecorder(url: url.deletingPathExtension().appendingPathExtension(name), settings: settings)
            recorder.delegate = self
            recorder.isMeteringEnabled = true
            isRecording = recorder.record()
            self.recorder = recorder
        } catch { note = "error \((error as NSError).code)" }
    }
    func stop() {
        recorder?.stop()
        isRecording = false
    }
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        let player = try? AVAudioPlayer(contentsOf: recorder.url)
        note = "\(flag ? "wrote" : "failed") \(recorder.url.pathExtension) \(player.map { String(format: "%.1f s", $0.duration) } ?? "that cannot be read")"
    }
}
private struct RecorderSection: View {
    @State private var recording = Recording()
    @State private var level: Float = -160
    @State private var loudest: Float = -160
    @State private var time = 0.0
    private let clock = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()
    private var permission: String { switch AVAudioApplication.shared.recordPermission { case .undetermined: "undetermined"; case .denied: "denied"; case .granted: "granted" } }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Recorder").font(.title2.bold())
            Note("microphone \(permission) \(recording.isRecording ? String(format: "%.1f s", time) : "still") \(recording.note)\(loudest > -100 ? " heard" : "")")
            Meter(level: level)
            HStack {
                Button(recording.isRecording ? "Stop recording" : "Record") {
                    if recording.isRecording { recording.stop() } else { Task { await recording.start([AVFormatIDKey: Int(kAudioFormatMPEG4AAC), AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1], "m4a") } }
                }
                Button("Record samples") { Task { await recording.start([AVFormatIDKey: Int(kAudioFormatLinearPCM), AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1], "wav") } }.disabled(recording.isRecording)
                Button("Record lossless") { Task { await recording.start([AVFormatIDKey: Int(kAudioFormatAppleLossless), AVSampleRateKey: 44100, AVNumberOfChannelsKey: 2], "caf") } }.disabled(recording.isRecording)
            }.buttonStyle(.bordered)
        }
        .onReceive(clock) { _ in
            guard recording.isRecording, let recorder = recording.recorder else { return }
            recorder.updateMeters()
            (level, time) = (recorder.averagePower(forChannel: 0), recorder.currentTime)
            loudest = max(loudest, level)
        }
    }
}

@MainActor @Observable private final class Reading: NSObject, @preconcurrency AVSpeechSynthesizerDelegate {
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    let text = "Every layer of this model is printed once."
    private(set) var word: NSRange?
    private(set) var note = "silent"
    func toggle() {
        synthesizer.delegate = self
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) } else {
            synthesizer.speak(AVSpeechUtterance(string: text))
            note = "asked"
        }
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) { note = "speaking" }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) { word = characterRange }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { (note, word) = ("finished", nil) }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { (note, word) = ("cancelled", nil) }
}
private struct SpeechSection: View {
    @State private var reading = Reading()
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Speech").font(.title2.bold())
            Note("speech \(reading.note), \(AVSpeechSynthesisVoice.speechVoices().count) voices")
            Text(marked)
            Button("Speak") { reading.toggle() }.buttonStyle(.bordered)
        }
    }
    private var marked: AttributedString {
        var text = AttributedString(reading.text)
        if let word = reading.word, let range = Range(word, in: reading.text), let part = Range(range, in: text) { text[part].backgroundColor = .yellow }
        return text
    }
}

private struct LookSection: View {
    @State private var chosen: URL?
    @State private var files: [URL] = []
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Quick Look").font(.title2.bold())
            Note("looks at \(chosen?.lastPathComponent ?? "nothing")")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110))], alignment: .leading) { ForEach(files, id: \.self) { file in Button(file.lastPathComponent) { chosen = file } } }.buttonStyle(.bordered)
        }
        .quickLookPreview($chosen, in: files)
        .onAppear { if files.isEmpty { files = write() } }
    }
    private func write() -> [URL] {
        let folder = URL.temporaryDirectory.appending(path: "look"), pixels = UIGraphicsImageRenderer(size: CGSize(width: 160, height: 100))
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let picture = pixels.image { context in
            context.cgContext.setFillColor(UIColor.systemTeal.cgColor)
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 160, height: 100))
            context.cgContext.setFillColor(UIColor.white.cgColor)
            context.cgContext.fill(CGRect(x: 50, y: 20, width: 60, height: 60))
        }
        let all: [(String, Data?)] = [
            ("notes.txt", Data("One line\nand another, 第三行".utf8)), ("page.html", Data("<!DOCTYPE html><title>Page</title><body style='background:gold;font:40px sans-serif'><h1>A page</h1>".utf8)),
            ("tone.wav", tone()), ("picture.png", picture.pngData()), ("model.gcode", Data("G28".utf8)),
        ]
        return all.compactMap { name, data in
            let url = folder.appending(path: name)
            return data.flatMap { try? $0.write(to: url) }.map { url }
        }
    }
}
