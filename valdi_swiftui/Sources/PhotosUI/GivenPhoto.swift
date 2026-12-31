import HostServices
import SwiftUI

/// A photo or a video that the user gave to the page. Its content is with the page until it is loaded.
struct GivenPhoto: Identifiable, Sendable {
    private struct Description: Decodable {
        let number: UInt32, name, type: String, size, modified: Double, converts: Bool
    }
    private let held: HostThing
    private let original: UTType
    let name: String
    /// The same for the same file each time that it is given.
    let identifier: String
    let supportedContentTypes: [UTType]
    var id: UInt32 { held.number }
    var isVideo: Bool { original.conforms(to: .movie) }

    static func all(in answer: HostAnswer) throws -> [GivenPhoto] { try answer.read([Description].self).map(GivenPhoto.init) }
    private init(_ description: Description) {
        held = HostThing(description.number, release: "photos.release")
        name = description.name
        identifier = "\(Int64(description.modified))-\(Int64(description.size))-\(description.name)"
        let kind: UTType = description.type.hasPrefix("video/") ? .movie : .image
        let ofType = UTType(mimeType: description.type, conformingTo: kind), ofName = UTType(filenameExtension: description.name.split(separator: ".").last.map(String.init) ?? "", conformingTo: kind)
        original = [ofType, ofName].compactMap { $0 }.first { !$0.isDynamic } ?? ofName ?? ofType ?? kind
        supportedContentTypes = (description.converts ? [.jpeg] : []) + [original]
    }

    /// Writes it into a folder of its own, which the caller takes away.
    func load(_ type: UTType, progress: (@MainActor @Sendable (Double) -> Void)? = nil) async throws -> URL {
        struct Part: Decodable { let done: Double }
        struct Whole: Decodable { let path: String }
        var values: [String: Any] = ["number": held.number]
        if type != original { values["type"] = type.preferredMIMEType }
        let answer = try await HostServices.ask("photos.load", values) { if let part = try? $0.read(Part.self) { progress?(part.done) } }
        return URL(fileURLWithPath: try answer.read(Whole.self).path)
    }
    /// How it looks.
    func preview(side: CGFloat) async -> CGImage? { try? await HostServices.ask("photos.preview", ["number": held.number, "side": Double(side)]).picture }
}

/// What a picker is asked for.
struct PickerRequest: Equatable {
    var filter: PHPickerFilter?
    /// How many: at least and at most.
    var counts = 1...1
    var allowsMultiple = false
    var behavior = PhotosPickerSelectionBehavior.default
    /// Whether all apps have to be able to read what comes.
    var isCompatible = false
    var knowsLibrary = false

    var admitsPictures: Bool { filter?.admitsPictures ?? true }
    var admitsVideos: Bool { filter?.admitsVideos ?? true }
}

/// The user's way through a picker. The browser has a chooser, which knows neither how many there may be nor in what order they were touched; where that
/// matters, and where the browser wants to be touched once more, `PickerScreen` is shown for the rest.
@MainActor @Observable final class Picking {
    @ObservationIgnored var request = PickerRequest()
    @ObservationIgnored private var end: ([GivenPhoto]?) -> Void = { _ in }
    @ObservationIgnored private var changed: ([GivenPhoto]) -> Void = { _ in }
    private var isAsking = false
    /// Whether it stays where it is: then nothing ends it.
    @ObservationIgnored private var stands = false
    /// What the app has, to go back to.
    @ObservationIgnored private var told: [UInt32] = []
    /// Whether the screen is needed.
    var showsScreen = false
    private(set) var given: [GivenPhoto] = []
    /// In the order in which they were touched.
    private(set) var selected: [UInt32] = []

    /// `end` is called once: with nil if the user changed their mind. `changed` is called for each touch, if the request wants that.
    func start(_ request: PickerRequest, changed: @escaping ([GivenPhoto]) -> Void = { _ in }, end: @escaping ([GivenPhoto]?) -> Void) {
        (self.request, self.changed, self.end) = (request, changed, end)
        (given, selected) = ([], [])
        if request.admitsPictures || request.admitsVideos { choose() } else { showsScreen = true }
    }
    /// It is there without being asked for, and waits to be touched. What was selected stays so, as far as it is still allowed.
    func stand(_ request: PickerRequest, changed: @escaping ([GivenPhoto]) -> Void) {
        (self.request, self.changed, stands) = (request, changed, true)
        given.removeAll { !($0.isVideo ? request.admitsVideos : request.admitsPictures) }
        selected = Array(selected.filter { id in given.contains { $0.id == id } }.prefix(request.counts.upperBound))
    }
    func choose() {
        guard !isAsking else { return }
        isAsking = true
        HostServices.call("photos.choose", ["images": request.admitsPictures, "videos": request.admitsVideos, "multiple": request.allowsMultiple, "isCompatible": request.isCompatible]) { [weak self] result in
            // Read also if nobody wants them any more: the page keeps each until its photo here is gone.
            let given = result.flatMap { answer in Result { try GivenPhoto.all(in: answer) }.mapError { HostFailure(name: "DataError", message: "\($0)") } }
            guard let self else { return }
            isAsking = false
            switch given {
            case .success(let new): take(new)
            case .failure(let failure):
                // It is asked again from a button.
                if failure.name != "NotAllowedError" { print("The photos cannot be chosen: \(failure)") }
                showsScreen = true
            }
        }
    }
    private func take(_ new: [GivenPhoto]) {
        guard !new.isEmpty else {
            if !stands, !showsScreen || given.isEmpty { finish(nil) }
            return
        }
        // The same one is there once.
        let first = given.isEmpty, fresh = new.filter { new in !given.contains { $0.identifier == new.identifier } }
        given += fresh
        if stands { return fresh.prefix(request.counts.upperBound).forEach(touch) }
        let isSettled = first && request.counts.contains(new.count) && !(request.behavior.isOrdered && new.count > 1)
        if isSettled { finish(new) } else { showsScreen = true }
    }

    var selection: [GivenPhoto] {
        let all = selected.compactMap { id in given.first { $0.id == id } }
        return request.behavior.isOrdered ? all : given.filter { selected.contains($0.id) }
    }
    var isEnough: Bool { request.counts.contains(selected.count) }
    func touch(_ photo: GivenPhoto) {
        if let at = selected.firstIndex(of: photo.id) { selected.remove(at: at) } else {
            // One takes the place of the other where there can only be one.
            if request.counts.upperBound == 1 { selected = [] }
            guard selected.count < request.counts.upperBound else { return }
            selected.append(photo.id)
        }
        if request.behavior.isContinuous { changed(selection) }
    }
    func finish(_ photos: [GivenPhoto]?) {
        if stands {
            if photos == nil { selected = told } else { told = selected }
            return changed(selection)
        }
        let end = end
        (self.end, showsScreen) = ({ _ in }, false)
        end(photos)
    }
}
