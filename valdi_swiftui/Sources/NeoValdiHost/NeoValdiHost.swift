import CNeoValdi
import HostServices
import SwiftUI
import SystemScreens

/// The engine behind the C functions.
@MainActor private final class NeoValdiBackend: ElementBackend {
    private struct Request: Hashable { let text, font: String; let width: CGFloat?; let lines: Int; let spacing: CGFloat }
    private var measured: [Request: TextMeasure] = [:]

    func submit(_ edits: [UInt8]) {
        edits.withUnsafeBufferPointer { neovaldi_app_submit($0.baseAddress, Int32($0.count)) }
    }

    func measureText(_ text: String, font: String, maxWidth: CGFloat?, maxLines: Int, letterSpacing: CGFloat) -> TextMeasure {
        let request = Request(text: text, font: font, width: maxWidth, lines: maxLines, spacing: letterSpacing)
        if let known = measured[request] { return known }
        // A layout measures the same text for many widths, and the next one the same again.
        if measured.count > 4000 { measured = [:] }
        var size: (Float, Float, Float) = (0, 0, 0)
        var text = text, font = font
        text.withUTF8 { text in font.withUTF8 { font in withUnsafeMutableBytes(of: &size) { size in
            neovaldi_app_measure_text(text.baseAddress, Int32(text.count), font.baseAddress, Int32(font.count), maxWidth.map(Float.init) ?? -1,
                                      Int32(maxLines), Float(letterSpacing), size.baseAddress!.assumingMemoryBound(to: Float.self))
        } } }
        let measure = TextMeasure(size: CGSize(width: CGFloat(size.0), height: CGFloat(size.1)), baseline: CGFloat(size.2))
        measured[request] = measure
        return measure
    }

    func forgetMeasures() { measured = [:] }
    func requestUpdate() { neovaldi_app_request_update() }
    func openURL(_ url: URL) {
        var text = url.absoluteString
        text.withUTF8 { neovaldi_app_open_url($0.baseAddress, Int32($0.count)) }
    }

    func describeField(_ purpose: String) {
        var purpose = purpose
        purpose.withUTF8 { neovaldi_app_describe_field($0.baseAddress, Int32($0.count)) }
    }

    func chooseFiles(extensions: [String], allowsMultiple: Bool, place: [String: String], completion: @escaping ([URL]) -> Void) {
        HostServices.call("files.choose", ["accept": extensions.map { "." + $0 }.joined(separator: ","), "multiple": allowsMultiple].merging(place) { $1 } as [String: Any]) { result in
            completion(((try? result.get().read([String].self)) ?? []).map { URL(fileURLWithPath: $0) })
        }
    }
    func handOver(_ file: URL, shares: Bool) { HostServices.tell("files.handOver", ["path": file.path, "shares": shares]) }
    func describe(_ element: UInt32, _ details: String?) {
        var details = details ?? ""
        details.withUTF8 { neovaldi_app_describe(element, $0.baseAddress, Int32($0.count)) }
    }
}

/// The engine's mesh renderer behind the C functions.
@MainActor private final class NeoValdiMeshRenderer: _MeshRenderer {
    func setProgram(_ id: UInt32, _ source: String) {
        var source = source
        source.withUTF8 { neovaldi_app_set_program(id, $0.baseAddress, Int32($0.count)) }
    }
    func setMesh(_ id: UInt32, corners: UnsafeRawBufferPointer, indices: UnsafeRawBufferPointer) {
        neovaldi_app_set_mesh(id, corners.baseAddress, Int32(corners.count), indices.baseAddress, Int32(indices.count))
    }
    func setPicture(_ id: UInt32, _ image: CGImage) {
        hand(image) { neovaldi_app_set_picture(id, $0, $1, $2) }
    }
    func show(_ id: UInt32, _ image: CGImage, _ fit: CGImage._Fit?) {
        hand(image) { neovaldi_app_show_picture(id, $0, $1, $2, Int32(fit?.width ?? 0), Int32(fit?.height ?? 0), fit?.smoothing.rawValue ?? 0) }
    }
    /// A picture as the C functions take it.
    private func hand(_ image: CGImage, to use: (_ kind: Int32, _ content: UnsafeRawPointer?, _ size: Int32) -> Void) {
        switch image._source {
        case .steps(var json): json.withUTF8 { use(0, $0.baseAddress, Int32($0.count)) }
        case .file(let data): data.withUnsafeBytes { use(1, $0.baseAddress, Int32($0.count)) }
        case .held(let number): use(2, nil, Int32(bitPattern: number))
        case .path(var path): path.withUTF8 { use(3, $0.baseAddress, Int32($0.count)) }
        }
    }
    func draw(_ id: UInt32, _ size: CGSize, background: SIMD4<Float>, _ draws: [_MeshDraw], uniforms: [UInt8]) {
        let numbers = draws.flatMap { [Int32(bitPattern: $0.program), Int32(bitPattern: $0.mesh), Int32(bitPattern: $0.picture), $0.firstIndex, $0.indexCount, $0.options.rawValue] }
        withUnsafeBytes(of: background) { background in uniforms.withUnsafeBytes { uniforms in
            neovaldi_app_draw_meshes(id, Float(size.width), Float(size.height), background.baseAddress!.assumingMemoryBound(to: Float.self),
                                     numbers, Int32(draws.count), uniforms.baseAddress, Int32(uniforms.count))
        } }
    }
    func drop(_ id: UInt32) { neovaldi_app_drop(id) }
}

/// The host's decoder of a video.
@MainActor private final class NeoValdiVideoDecoder: _VideoDecoder {
    private var decoding: HostCall?
    init(_ codec: String, _ description: Data, _ show: @escaping (CGImage?) -> Void) {
        decoding = HostServices.call("video.start", ["codec": codec], content: description) { event in
            if case .came(let answer) = event { show(answer.picture) } else { show(nil) }
        }
    }
    func decode(_ picture: Data, isKey: Bool) {
        if let decoding { HostServices.tell("video.decode", ["decoder": decoding.number, "isKey": isKey], content: picture) }
    }
    func stop() { decoding = nil }
}

/// The services of the page behind the C functions.
@MainActor private final class NeoValdiServices: HostServiceProvider {
    func call(_ call: Int32, _ function: String, _ values: Data, _ content: Data) {
        var function = function
        function.withUTF8 { function in values.withUnsafeBytes { values in content.withUnsafeBytes { content in
            neovaldi_app_call_service(call, function.baseAddress, Int32(function.count), values.baseAddress, Int32(values.count), content.baseAddress, Int32(content.count))
        } } }
    }
    func cancel(_ call: Int32) { neovaldi_app_cancel_service(call) }
}

/// An answer to a call: one of several 0, the last 1, or 2 why there is none (`HostFailure`). `picture` is the number of one that the host holds
/// until the app gives it back with `pictures.release`, 0 for none.
@_expose(wasm, "swiftui_service_answer") @_cdecl("swiftui_service_answer")
public func swiftuiServiceAnswer(_ call: Int32, _ kind: Int32, _ values: UnsafePointer<UInt8>, _ valuesSize: Int32, _ content: UnsafePointer<UInt8>, _ contentSize: Int32,
                                 _ picture: UInt32, _ width: Int32, _ height: Int32) {
    let values = Data(bytes: values, count: Int(valuesSize))
    let event: HostEvent
    if kind == 2 { event = .failed((try? JSONDecoder().decode(HostFailure.self, from: values)) ?? HostFailure(name: "Error", message: String(decoding: values, as: UTF8.self))) } else {
        let answer = HostAnswer(values: values, content: Data(bytes: content, count: Int(contentSize)), picture: picture == 0 ? nil : .init(_heldByHost: picture, width: Int(width), height: Int(height)))
        event = kind == 0 ? .came(answer) : .ended(answer)
    }
    MainActor.assumeIsolated { HostServices.answer(call, event) }
}

@MainActor private enum Host {
    static let services = NeoValdiServices()
    static let backend = NeoValdiBackend()
    static var session: HostingSession?
}

// What the engine's host calls, all on the one thread that the app has.

/// Before the app does anything: it may ask for the camera or the photos while it is made.
@_expose(wasm, "swiftui_prepare") @_cdecl("swiftui_prepare")
public func swiftuiPrepare() {
    MainActor.assumeIsolated {
        HostServices.provider = Host.services
        SystemScreens.install()
    }
}

/// Everything that is around the app is said here, where it may ask for it while it starts. `preferences` are those of `swiftui_set_preferences`.
@_expose(wasm, "swiftui_start") @_cdecl("swiftui_start")
public func swiftuiStart(_ width: Float, _ height: Float, _ scale: Float, _ top: Float, _ right: Float, _ bottom: Float, _ left: Float, _ coveredBottom: Float, _ dark: Int32, _ preferences: UInt32) -> Int32 {
    MainActor.assumeIsolated {
        guard let root = AppRoot.current else { return 0 }
        UIDisplay._request = { Host.backend.requestUpdate() }
        if neovaldi_app_draws_meshes() != 0 { UIDisplay._renderer = NeoValdiMeshRenderer() }
        UIDisplay._makeVideoDecoder = { NeoValdiVideoDecoder($0, $1, $2) }
        UIFeedbackGenerator._vibrate = { neovaldi_app_vibrate($0.map(Int32.init), Int32($0.count)) }
        UIWindow._endEditing = { neovaldi_app_end_editing() }
        let session = HostingSession(size: CGSize(width: CGFloat(width), height: CGFloat(height)), safeArea: insets(top, right, bottom, left), coveredBottom: CGFloat(coveredBottom), displayScale: CGFloat(scale),
                                     colorScheme: dark != 0 ? .dark : .light, preferences: wishes(preferences), backend: Host.backend) { root.view }
        Host.session = session
        session.update()
        return 1
    }
}

private func insets(_ top: Float, _ right: Float, _ bottom: Float, _ left: Float) -> EdgeInsets {
    EdgeInsets(top: CGFloat(top), leading: CGFloat(left), bottom: CGFloat(bottom), trailing: CGFloat(right))
}

@_expose(wasm, "swiftui_update") @_cdecl("swiftui_update")
public func swiftuiUpdate() {
    MainActor.assumeIsolated {
        Host.session?.update()
        UIDisplay._frame(at: ProcessInfo.processInfo.systemUptime)
    }
}

/// The mesh renderer has nothing any more of what it was given.
@_expose(wasm, "swiftui_renderer_was_reset") @_cdecl("swiftui_renderer_was_reset")
public func swiftuiRendererWasReset() { MainActor.assumeIsolated { UIDisplay._rendererWasReset() } }

/// Something that views are drawn with came after they were.
@_expose(wasm, "swiftui_redraw") @_cdecl("swiftui_redraw")
public func swiftuiRedraw() { MainActor.assumeIsolated { UIDisplay._redraw() } }

@_expose(wasm, "swiftui_resize") @_cdecl("swiftui_resize")
public func swiftuiResize(_ width: Float, _ height: Float, _ scale: Float, _ top: Float, _ right: Float, _ bottom: Float, _ left: Float, _ coveredBottom: Float) {
    MainActor.assumeIsolated {
        Host.backend.forgetMeasures()
        UIDisplay._redraw()
        Host.session?.resize(CGSize(width: CGFloat(width), height: CGFloat(height)), safeArea: insets(top, right, bottom, left), coveredBottom: CGFloat(coveredBottom), displayScale: CGFloat(scale))
    }
}

@_expose(wasm, "swiftui_set_dark_mode") @_cdecl("swiftui_set_dark_mode")
public func swiftuiSetDarkMode(_ dark: Int32) { MainActor.assumeIsolated { Host.session?.setColorScheme(dark != 0 ? .dark : .light) } }

/// What the user asked of the whole system: less motion 1, less transparency 2, more contrast 4, inverted colors 8. And what the host
/// has seen: a screen without colors of the app's 16, an app that is used by something for the user 32, a keyboard without a Command key 64.
@_expose(wasm, "swiftui_set_preferences") @_cdecl("swiftui_set_preferences")
public func swiftuiSetPreferences(_ preferences: UInt32) { MainActor.assumeIsolated { Host.session?.setPreferences(wishes(preferences)) } }
private func wishes(_ preferences: UInt32) -> HostPreferences {
    var wishes = HostPreferences()
    (wishes.reducesMotion, wishes.reducesTransparency) = (preferences & 1 != 0, preferences & 2 != 0)
    (wishes.increasesContrast, wishes.invertsColors) = (preferences & 4 != 0, preferences & 8 != 0)
    (wishes.lacksColors, wishes.isAssisted, wishes.lacksCommandKey) = (preferences & 16 != 0, preferences & 32 != 0, preferences & 64 != 0)
    return wishes
}

/// Whether the app is in front of the user.
@_expose(wasm, "swiftui_set_active") @_cdecl("swiftui_set_active")
public func swiftuiSetActive(_ active: Int32) { MainActor.assumeIsolated { Host.session?.setActive(active != 0) } }

/// Writes into their files what the app has set in its user defaults.
@_expose(wasm, "swiftui_settle") @_cdecl("swiftui_settle")
public func swiftuiSettle() { UserDefaults._writeAll() }

@_expose(wasm, "swiftui_event") @_cdecl("swiftui_event")
public func swiftuiEvent(_ element: UInt32, _ name: UnsafePointer<UInt8>, _ nameSize: Int32, _ arguments: UnsafePointer<UInt8>, _ argumentsSize: Int32) {
    let name = text(name, nameSize), arguments = text(arguments, argumentsSize)
    MainActor.assumeIsolated { Host.session?.event(element: element, name: name, arguments: arguments) }
}

/// The element that has the focus of the keys or of a screen reader now, 0 for none.
@_expose(wasm, "swiftui_focus") @_cdecl("swiftui_focus")
public func swiftuiFocus(_ element: UInt32) { MainActor.assumeIsolated { Host.session?.focus(on: element == 0 ? nil : element) } }

/// A pointer that touches nothing is at this point of the window.
@_expose(wasm, "swiftui_hover") @_cdecl("swiftui_hover")
public func swiftuiHover(_ x: Double, _ y: Double) { MainActor.assumeIsolated { Host.session?.hover(at: CGPoint(x: x, y: y)) } }

/// A wheel turned at this point of the window, by so much as it would scroll a page. 1 if that was for the app, and is to scroll nothing.
@_expose(wasm, "swiftui_wheel") @_cdecl("swiftui_wheel")
public func swiftuiWheel(_ x: Double, _ y: Double, _ across: Double, _ down: Double) -> Int32 {
    MainActor.assumeIsolated { Host.session?.wheel(at: CGPoint(x: x, y: y), by: CGSize(width: across, height: down)) == true ? 1 : 0 }
}

/// Something is done to an element by its name: pressed 0, left 1, raised 2, lowered 3, its action number `index` 4, made larger or smaller 5, scrolled
/// to an edge 6. 1 if the app has done it.
@_expose(wasm, "swiftui_perform") @_cdecl("swiftui_perform")
public func swiftuiPerform(_ element: UInt32, _ request: Int32, _ index: Int32) -> Int32 {
    guard let request = AccessibilityRequest(rawValue: request) else { return 0 }
    return MainActor.assumeIsolated { Host.session?.perform(request, on: element, index: Int(index)) == true ? 1 : 0 }
}

/// A key by its name in a browser and what it types, with the modifiers and the phase as `EventModifiers` and `KeyPress.Phases` count
/// them. 1 if that was for the app, and is to have no other effect.
@_expose(wasm, "swiftui_key") @_cdecl("swiftui_key")
public func swiftuiKey(_ name: UnsafePointer<UInt8>, _ nameSize: Int32, _ typed: UnsafePointer<UInt8>, _ typedSize: Int32, _ modifiers: Int32, _ phase: Int32) -> Int32 {
    let name = text(name, nameSize), typed = text(typed, typedSize)
    return MainActor.assumeIsolated {
        Host.session?.key(name, characters: typed, modifiers: EventModifiers(rawValue: Int(modifiers)), phase: KeyPress.Phases(rawValue: Int(phase))) == true ? 1 : 0
    }
}

private func text(_ start: UnsafePointer<UInt8>, _ size: Int32) -> String { String(decoding: UnsafeBufferPointer(start: start, count: Int(size)), as: UTF8.self) }

/// A file that the app is to open, by its `onOpenURL`.
@_expose(wasm, "swiftui_open_file") @_cdecl("swiftui_open_file")
public func swiftuiOpenFile(_ path: UnsafePointer<UInt8>, _ size: Int32) {
    let file = URL(fileURLWithPath: text(path, size))
    MainActor.assumeIsolated { Host.session?.open(file) }
}

/// Room for what the host hands in; it gives it back with `swiftui_free`.
@_expose(wasm, "swiftui_alloc") @_cdecl("swiftui_alloc")
public func swiftuiAlloc(_ size: Int32) -> UnsafeMutableRawPointer { .allocate(byteCount: Int(max(size, 1)), alignment: 8) }

@_expose(wasm, "swiftui_free") @_cdecl("swiftui_free")
public func swiftuiFree(_ pointer: UnsafeMutableRawPointer) { pointer.deallocate() }
