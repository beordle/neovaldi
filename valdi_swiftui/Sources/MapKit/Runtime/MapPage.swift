import Foundation
import HostServices
import SwiftUI
import UIKit

/// The ground of a map, as the page draws it (`page_map.mjs`). It is asked for nothing before the map is on the screen.
@MainActor @Observable final class MapPage {
    enum State: Equatable {
        /// `slow`: nothing has come for a while, or not all of it.
        case waiting, slow, shown
        /// Something is missing, or all of it, and why.
        case partial(Reason), failed(Reason)
    }
    /// `address`: the page names a source that is none.
    enum Reason: String, Decodable { case offline, refused, address, unable }
    struct Credit: Decodable, Equatable { let text: String, url: URL? }
    private(set) var state = State.waiting
    /// Whose data it is.
    private(set) var credits: [Credit] = []
    /// Whether there is a picture of it. As long as there is none, there is only what the app has laid on it.
    private(set) var isDrawn = false
    @ObservationIgnored private var call: HostCall?
    @ObservationIgnored private var look: [String: Any] = [:]
    @ObservationIgnored private var steps: [[String: Any]] = []
    @ObservationIgnored private var isReady = false
    /// Called when there is more to draw than was drawn last.
    @ObservationIgnored var changed: () -> Void = {}
    /// Hears each state that the page tells of, by its name.
    @ObservationIgnored var heard: (String) -> Void = { _ in }

    private struct Told: Decodable { let state: String, reason: Reason?, message: String?, attribution: [Credit]? }

    private func open() {
        guard call == nil else { return }
        call = HostServices.call("map.open", look) { [weak self] event in
            switch event {
            case .came(let answer): if let told = try? answer.read(Told.self) { self?.take(told) }
            case .failed(let failure):
                print("MapKit: \(failure)")
                self?.state = .failed(.unable)
            case .ended: break
            }
        }
        if !steps.isEmpty { lay() }
    }
    func close() { (call, isReady, isDrawn, state) = (nil, false, false, .waiting) }
    private func take(_ told: Told) {
        switch told.state {
        case "ready":
            (credits, state, isReady) = (told.attribution ?? [], .shown, true)
            changed()
        case "credits": credits = told.attribution ?? []
        case "slow": state = .slow
        case "failed":
            print("MapKit: the map did not load. \(told.message ?? "")")
            (state, isReady, isDrawn) = (.failed(told.reason ?? .refused), false, false)
            // What it showed before does not go along with the camera any more.
            changed()
        case "partial": state = .partial(told.reason ?? .refused)
        case "whole": state = .shown
        case "changed": changed()
        default: break
        }
        heard(told.state)
    }

    /// The picture of the ground from there; nil for as long as there is none.
    func draw(_ view: Viewpoint, pixels: CGFloat) -> CGImage? {
        open()
        let center = view.center.coordinate
        // What cannot be said to the page is not asked for.
        guard let call, isReady, center.isFinite, view.size.width.isFinite, view.size.height.isFinite, view.zoom.isFinite, view.heading.isFinite, view.pitch.isFinite, pixels.isFinite else { return nil }
        let picture = HostServices.now("map.draw", ["map": Int(call.number), "width": Double(view.size.width), "height": Double(view.size.height), "scale": Double(pixels), "longitude": remainder360(center.longitude), "latitude": center.latitude,
                                             "zoom": view.zoom, "heading": view.heading, "pitch": view.pitch])?.picture
        if picture != nil, !isDrawn { Task { [weak self] in if self?.isReady == true { self?.isDrawn = true } } }
        return picture
    }
    func dress(_ look: [String: Any]) {
        guard !NSDictionary(dictionary: look).isEqual(to: self.look) else { return }
        self.look = look
        guard let call else { return }
        HostServices.tell("map.dress", look.merging(["map": Int(call.number)]) { $1 })
    }
    func lay(_ steps: [[String: Any]]) {
        guard !(steps.isEmpty && self.steps.isEmpty) else { return }
        self.steps = steps
        if call != nil { lay() }
    }
    private func lay() { if let call { HostServices.tell("map.shapes", ["map": Int(call.number), "steps": steps]) } }
    func feature(at point: CGPoint) -> MapFeature? {
        guard let call, isReady else { return nil }
        return (try? HostServices.now("map.feature", ["map": Int(call.number), "x": Double(point.x), "y": Double(point.y)])?.read(MapFeature.Told?.self))?.map(MapFeature.init)
    }
}

/// What the controls of a map say of it, as it was drawn last.
@MainActor @Observable final class MapState {
    private(set) var heading = 0.0
    private(set) var pitch = 0.0
    private(set) var metersPerPoint = 0.0
    /// It is being made larger or smaller, or was a moment ago.
    private(set) var isScaling = false
    @ObservationIgnored private var quiet: Task<Void, Never>?

    func take(_ model: MapModel, isMoving: Bool) {
        let view = model.view, camera = view.camera(at: model.middle), meters = MKMetersPerMapPointAtLatitude(camera.centerCoordinate.latitude) / view.scale
        if view.heading != heading { heading = view.heading }
        if view.pitch != pitch { pitch = view.pitch }
        guard abs(meters - metersPerPoint) > metersPerPoint * 1e-6 else { return }
        let isFirst = metersPerPoint == 0
        metersPerPoint = meters
        guard isMoving, !isFirst else { return }
        if !isScaling { withAnimation(.easeOut(duration: 0.15)) { isScaling = true } }
        quiet?.cancel()
        quiet = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.4)) { self?.isScaling = false } }
        }
    }
}
