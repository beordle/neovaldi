import CNeoValdi
import SwiftUI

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
}

@MainActor private enum Host {
    static let backend = NeoValdiBackend()
    static var session: HostingSession?
}

// What the engine's host calls, all on the one thread that the app has.

@_expose(wasm, "swiftui_start") @_cdecl("swiftui_start")
public func swiftuiStart(_ width: Float, _ height: Float, _ dark: Int32) -> Int32 {
    MainActor.assumeIsolated {
        guard let root = AppRoot.current else { return 0 }
        let session = HostingSession(size: CGSize(width: CGFloat(width), height: CGFloat(height)), backend: Host.backend) { root.view }
        session.setColorScheme(dark != 0 ? .dark : .light)
        Host.session = session
        session.update()
        return 1
    }
}

@_expose(wasm, "swiftui_update") @_cdecl("swiftui_update")
public func swiftuiUpdate() { MainActor.assumeIsolated { Host.session?.update() } }

@_expose(wasm, "swiftui_resize") @_cdecl("swiftui_resize")
public func swiftuiResize(_ width: Float, _ height: Float, _ top: Float, _ right: Float, _ bottom: Float, _ left: Float) {
    MainActor.assumeIsolated {
        Host.backend.forgetMeasures()
        Host.session?.resize(CGSize(width: CGFloat(width), height: CGFloat(height)),
                             safeArea: EdgeInsets(top: CGFloat(top), leading: CGFloat(left), bottom: CGFloat(bottom), trailing: CGFloat(right)))
    }
}

@_expose(wasm, "swiftui_set_dark_mode") @_cdecl("swiftui_set_dark_mode")
public func swiftuiSetDarkMode(_ dark: Int32) { MainActor.assumeIsolated { Host.session?.setColorScheme(dark != 0 ? .dark : .light) } }

/// Whether the app is in front of the user.
@_expose(wasm, "swiftui_set_active") @_cdecl("swiftui_set_active")
public func swiftuiSetActive(_ active: Int32) { MainActor.assumeIsolated { Host.session?.setActive(active != 0) } }

@_expose(wasm, "swiftui_event") @_cdecl("swiftui_event")
public func swiftuiEvent(_ element: UInt32, _ name: UnsafePointer<UInt8>, _ nameSize: Int32, _ arguments: UnsafePointer<UInt8>, _ argumentsSize: Int32) {
    let name = String(decoding: UnsafeBufferPointer(start: name, count: Int(nameSize)), as: UTF8.self)
    let arguments = String(decoding: UnsafeBufferPointer(start: arguments, count: Int(argumentsSize)), as: UTF8.self)
    MainActor.assumeIsolated { Host.session?.event(element: element, name: name, arguments: arguments) }
}

/// Room for what the host hands in; it gives it back with `swiftui_free`.
@_expose(wasm, "swiftui_alloc") @_cdecl("swiftui_alloc")
public func swiftuiAlloc(_ size: Int32) -> UnsafeMutableRawPointer { .allocate(byteCount: Int(max(size, 1)), alignment: 8) }

@_expose(wasm, "swiftui_free") @_cdecl("swiftui_free")
public func swiftuiFree(_ pointer: UnsafeMutableRawPointer) { pointer.deallocate() }
