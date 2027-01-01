import Foundation
import UniformTypeIdentifiers

/// Gives an app what was copied, once the user presses it: the one thing that lets it read what another app copied. A browser may ask them once more, and
/// where they say no, or there is nothing of the kinds, nothing is given.
///
/// Whether there is something to paste is not known before, so it can always be pressed.
public struct PasteButton: View {
    private let types: [UTType]
    private nonisolated(unsafe) let paste: @MainActor ([NSItemProvider]) async -> Void
    @Environment(\.locale) private var locale

    nonisolated public init(supportedContentTypes: [UTType], payloadAction: @escaping ([NSItemProvider]) -> Void) {
        nonisolated(unsafe) let payloadAction = payloadAction
        (types, paste) = (supportedContentTypes, { payloadAction($0) })
    }
    nonisolated public init<T: Transferable>(payloadType: T.Type, onPaste: @escaping ([T]) -> Void) {
        nonisolated(unsafe) let onPaste = onPaste
        types = payloadType.importedContentTypes()
        paste = { providers in
            var pasted: [T] = []
            for provider in providers {
                let one: T? = await withCheckedContinuation { loaded in provider.loadTransferable(type: T.self) { loaded.resume(returning: try? $0.get()) } }
                if let one { pasted.append(one) }
            }
            if !pasted.isEmpty { onPaste(pasted) }
        }
    }
    @MainActor @preconcurrency public var body: some View {
        Button {
            Task {
                let providers = await UIPasteboard.general._paste(types)
                if !providers.isEmpty { await paste(providers) }
            }
        } label: { Label(locale.identifier.hasPrefix("zh") ? "粘贴" : "Paste", systemImage: "doc.on.clipboard") }
        .buttonStyle(.borderedProminent)
    }
}
