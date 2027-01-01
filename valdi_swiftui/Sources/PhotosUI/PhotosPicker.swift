import SwiftUI

/// A button that lets the user pick photos and videos.
@MainActor @preconcurrency public struct PhotosPicker<Label: View>: View {
    private let picked: Picked, request: PickerRequest, label: Label
    @State private var isPresented = false
    @Environment(\.photosPickerStyle) private var style
    nonisolated private init(_ picked: Picked, _ request: PickerRequest, _ label: Label) { (self.picked, self.request, self.label) = (picked, request, label) }
    public var body: some View {
        if style == .presentation {
            let label = label
            Button { isPresented = true } label: { label }.modifier(PhotosPickerPresentation(isPresented: $isPresented, picked: picked, request: request))
        } else { InlinePicker(picked: picked, request: request) }
    }
}

/// Where the picked items go.
struct Picked: @unchecked Sendable {
    let set: @MainActor ([PhotosPickerItem]) -> Void
    init(_ selection: Binding<PhotosPickerItem?>) { set = { selection.wrappedValue = $0.first } }
    init(_ selection: Binding<[PhotosPickerItem]>) { set = { selection.wrappedValue = $0 } }
}
extension PickerRequest {
    fileprivate init(_ filter: PHPickerFilter?, _ encoding: PhotosPickerItem.EncodingDisambiguationPolicy, knowsLibrary: Bool) {
        self.init(filter: filter, isCompatible: encoding.isCompatible, knowsLibrary: knowsLibrary)
    }
    fileprivate init(_ filter: PHPickerFilter?, _ encoding: PhotosPickerItem.EncodingDisambiguationPolicy, knowsLibrary: Bool, counts: ClosedRange<Int>, _ behavior: PhotosPickerSelectionBehavior) {
        self.init(filter: filter, counts: counts, allowsMultiple: counts.upperBound > 1, behavior: behavior, isCompatible: encoding.isCompatible, knowsLibrary: knowsLibrary)
    }
}
private func counts<R: RangeExpression>(_ range: R) -> ClosedRange<Int> where R.Bound == Int {
    let range = range.relative(to: 1..<Int.max)
    return range.isEmpty ? 1...1 : range.lowerBound...(range.upperBound == .max ? .max : range.upperBound - 1)
}

/// Has the user pick once for every time that a binding becomes true.
private struct PhotosPickerPresentation: ViewModifier {
    let isPresented: Binding<Bool>, picked: Picked, request: PickerRequest
    @State private var picking = Picking()
    nonisolated init(isPresented: Binding<Bool>, picked: Picked, request: PickerRequest) { (self.isPresented, self.picked, self.request) = (isPresented, picked, request) }
    func body(content: Content) -> some View {
        @Bindable var picking = picking
        content
            .onChange(of: isPresented.wrappedValue, initial: true) { _, isAsked in
                guard isAsked else { return picking.finish(nil) }
                let give = { (photos: [GivenPhoto]) in picked.set(photos.map { PhotosPickerItem($0, knowsLibrary: request.knowsLibrary) }) }
                picking.start(request, changed: give) { photos in
                    isPresented.wrappedValue = false
                    if let photos { give(photos) }
                }
            }
            .sheet(isPresented: $picking.showsScreen, onDismiss: { picking.finish(nil) }) { PickerScreen(picking: picking) }
    }
}

// MARK: As Apple documents them

extension PhotosPicker {
    @preconcurrency nonisolated public init(selection: Binding<PhotosPickerItem?>, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, @ViewBuilder label: @Sendable () -> Label) {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: false), label())
    }
    @preconcurrency nonisolated public init(selection: Binding<PhotosPickerItem?>, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, photoLibrary: PHPhotoLibrary, @ViewBuilder label: @Sendable () -> Label) {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: true), label())
    }
    @preconcurrency nonisolated public init(selection: Binding<[PhotosPickerItem]>, maxSelectionCount: Int? = nil, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, @ViewBuilder label: @Sendable () -> Label) {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: false, counts: 1...max(maxSelectionCount ?? .max, 1), selectionBehavior), label())
    }
    @preconcurrency nonisolated public init(selection: Binding<[PhotosPickerItem]>, maxSelectionCount: Int? = nil, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, photoLibrary: PHPhotoLibrary, @ViewBuilder label: @Sendable () -> Label) {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: true, counts: 1...max(maxSelectionCount ?? .max, 1), selectionBehavior), label())
    }
    @preconcurrency nonisolated public init<R>(selection: Binding<[PhotosPickerItem]>, selectionRange: R, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, @ViewBuilder label: @Sendable () -> Label) where R: RangeExpression, R.Bound == Int {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: false, counts: counts(selectionRange), selectionBehavior), label())
    }
    @preconcurrency nonisolated public init<R>(selection: Binding<[PhotosPickerItem]>, selectionRange: R, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, photoLibrary: PHPhotoLibrary, @ViewBuilder label: @Sendable () -> Label) where R: RangeExpression, R.Bound == Int {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: true, counts: counts(selectionRange), selectionBehavior), label())
    }
}
extension PhotosPicker where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<PhotosPickerItem?>, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic) {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: false), Text(titleKey))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<PhotosPickerItem?>, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, photoLibrary: PHPhotoLibrary) {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: true), Text(titleKey))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<[PhotosPickerItem]>, maxSelectionCount: Int? = nil, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic) {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: false, counts: 1...max(maxSelectionCount ?? .max, 1), selectionBehavior), Text(titleKey))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<[PhotosPickerItem]>, maxSelectionCount: Int? = nil, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, photoLibrary: PHPhotoLibrary) {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: true, counts: 1...max(maxSelectionCount ?? .max, 1), selectionBehavior), Text(titleKey))
    }
    nonisolated public init<R>(_ titleKey: LocalizedStringKey, selection: Binding<[PhotosPickerItem]>, selectionRange: R, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic) where R: RangeExpression, R.Bound == Int {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: false, counts: counts(selectionRange), selectionBehavior), Text(titleKey))
    }
    nonisolated public init<R>(_ titleKey: LocalizedStringKey, selection: Binding<[PhotosPickerItem]>, selectionRange: R, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, photoLibrary: PHPhotoLibrary) where R: RangeExpression, R.Bound == Int {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: true, counts: counts(selectionRange), selectionBehavior), Text(titleKey))
    }
    nonisolated public init<S>(_ title: S, selection: Binding<PhotosPickerItem?>, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic) where S: StringProtocol {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: false), Text(title))
    }
    nonisolated public init<S>(_ title: S, selection: Binding<PhotosPickerItem?>, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, photoLibrary: PHPhotoLibrary) where S: StringProtocol {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: true), Text(title))
    }
    nonisolated public init<S>(_ title: S, selection: Binding<[PhotosPickerItem]>, maxSelectionCount: Int? = nil, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic) where S: StringProtocol {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: false, counts: 1...max(maxSelectionCount ?? .max, 1), selectionBehavior), Text(title))
    }
    nonisolated public init<S>(_ title: S, selection: Binding<[PhotosPickerItem]>, maxSelectionCount: Int? = nil, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, photoLibrary: PHPhotoLibrary) where S: StringProtocol {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: true, counts: 1...max(maxSelectionCount ?? .max, 1), selectionBehavior), Text(title))
    }
    nonisolated public init<S, R>(_ title: S, selection: Binding<[PhotosPickerItem]>, selectionRange: R, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic) where S: StringProtocol, R: RangeExpression, R.Bound == Int {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: false, counts: counts(selectionRange), selectionBehavior), Text(title))
    }
    nonisolated public init<S, R>(_ title: S, selection: Binding<[PhotosPickerItem]>, selectionRange: R, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, photoLibrary: PHPhotoLibrary) where S: StringProtocol, R: RangeExpression, R.Bound == Int {
        self.init(Picked(selection), PickerRequest(filter, preferredItemEncoding, knowsLibrary: true, counts: counts(selectionRange), selectionBehavior), Text(title))
    }
}

extension View {
    nonisolated public func photosPicker(isPresented: Binding<Bool>, selection: Binding<PhotosPickerItem?>, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic) -> some View {
        modifier(PhotosPickerPresentation(isPresented: isPresented, picked: Picked(selection), request: PickerRequest(filter, preferredItemEncoding, knowsLibrary: false)))
    }
    nonisolated public func photosPicker(isPresented: Binding<Bool>, selection: Binding<PhotosPickerItem?>, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, photoLibrary: PHPhotoLibrary) -> some View {
        modifier(PhotosPickerPresentation(isPresented: isPresented, picked: Picked(selection), request: PickerRequest(filter, preferredItemEncoding, knowsLibrary: true)))
    }
    nonisolated public func photosPicker(isPresented: Binding<Bool>, selection: Binding<[PhotosPickerItem]>, maxSelectionCount: Int? = nil, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic) -> some View {
        modifier(PhotosPickerPresentation(isPresented: isPresented, picked: Picked(selection), request: PickerRequest(filter, preferredItemEncoding, knowsLibrary: false, counts: 1...max(maxSelectionCount ?? .max, 1), selectionBehavior)))
    }
    nonisolated public func photosPicker(isPresented: Binding<Bool>, selection: Binding<[PhotosPickerItem]>, maxSelectionCount: Int? = nil, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, photoLibrary: PHPhotoLibrary) -> some View {
        modifier(PhotosPickerPresentation(isPresented: isPresented, picked: Picked(selection), request: PickerRequest(filter, preferredItemEncoding, knowsLibrary: true, counts: 1...max(maxSelectionCount ?? .max, 1), selectionBehavior)))
    }
    nonisolated public func photosPicker<R>(isPresented: Binding<Bool>, selection: Binding<[PhotosPickerItem]>, selectionRange: R, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic) -> some View where R: RangeExpression, R.Bound == Int {
        modifier(PhotosPickerPresentation(isPresented: isPresented, picked: Picked(selection), request: PickerRequest(filter, preferredItemEncoding, knowsLibrary: false, counts: counts(selectionRange), selectionBehavior)))
    }
    nonisolated public func photosPicker<R>(isPresented: Binding<Bool>, selection: Binding<[PhotosPickerItem]>, selectionRange: R, selectionBehavior: PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil, preferredItemEncoding: PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, photoLibrary: PHPhotoLibrary) -> some View where R: RangeExpression, R.Bound == Int {
        modifier(PhotosPickerPresentation(isPresented: isPresented, picked: Picked(selection), request: PickerRequest(filter, preferredItemEncoding, knowsLibrary: true, counts: counts(selectionRange), selectionBehavior)))
    }
}
