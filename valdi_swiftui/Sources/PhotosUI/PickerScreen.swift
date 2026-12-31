import SwiftUI

/// What the user gave to the page, to select from.
struct PickerScreen: View {
    let picking: Picking
    @Environment(\.locale) private var locale
    @Environment(\.photosPickerStyle) private var style
    @Environment(\.pickerBar) private var bar
    @Environment(\.disabledPickerCapabilities) private var disabled
    private var isChinese: Bool { locale.language.languageCode?.identifier == "zh" }
    private var canChoose: Bool { picking.request.admits(.image) || picking.request.admits(.video) }

    var body: some View {
        NavigationStack {
            Group {
                if picking.given.isEmpty {
                    ContentUnavailableView {
                        Label(canChoose ? (isChinese ? "从这台设备选取" : "Choose from This Device") : isChinese ? "没有照片" : "No Photos", systemImage: "photo.on.rectangle")
                    } actions: { if canChoose { Button(isChinese ? "选取…" : "Choose…") { picking.choose() }.buttonStyle(.borderedProminent) } }
                } else if style == .compact { row } else { grid }
            }
            .navigationTitle(isChinese ? "照片" : "Photos").navigationBarTitleDisplayMode(.inline)
            .toolbar(bar, for: .navigationBar)
            .toolbar {
                if !disabled.contains(.selectionActions) { ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { picking.finish(nil) } } }
                if !picking.given.isEmpty, !disabled.contains(.selectionActions) {
                    ToolbarItem(placement: .confirmationAction) { Button(isChinese ? "添加" : "Add") { picking.finish(picking.selection) }.disabled(!picking.isEnough) }
                }
            }
        }
    }

    private var grid: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text(count).font(.subheadline).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 2)], spacing: 2) {
                    photos
                }
                Button(isChinese ? "从这台设备选取更多…" : "Choose More from This Device…") { picking.choose() }
            }.padding(.vertical, 12)
        }
    }
    private var row: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 2) {
                photos.aspectRatio(1, contentMode: .fit)
                Button(isChinese ? "从这台设备选取更多…" : "Choose More from This Device…", systemImage: "plus") { picking.choose() }.labelStyle(.iconOnly).padding(.horizontal, 24)
            }
        }
    }
    private var photos: some View {
        ForEach(picking.given) { photo in
            let place = picking.selected.firstIndex(of: photo.id)
            Button { picking.touch(photo) } label: { Thumbnail(photo: photo, place: place, isOrdered: picking.request.behavior.isOrdered) }
                .buttonStyle(.plain).accessibilityLabel(photo.name).accessibilityAddTraits(place == nil ? [] : .isSelected)
        }
    }
    private var count: String {
        let counts = picking.request.counts, chosen = picking.selected.count
        let least = counts.lowerBound > 1 && chosen < counts.lowerBound
        if isChinese { return "已选 \(chosen) 项" + (least ? "，至少 \(counts.lowerBound) 项" : counts.upperBound < .max ? "，最多 \(counts.upperBound) 项" : "") }
        return "\(chosen) selected" + (least ? ", at least \(counts.lowerBound)" : counts.upperBound < .max ? ", up to \(counts.upperBound)" : "")
    }
}

private struct Thumbnail: View {
    let photo: GivenPhoto
    /// Among those that are selected.
    let place: Int?
    let isOrdered: Bool
    @State private var picture: CGImage?
    @Environment(\.displayScale) private var scale
    var body: some View {
        Color.gray.opacity(0.2).aspectRatio(1, contentMode: .fit)
            .overlay { if let picture { Image(decorative: picture, scale: 1).resizable().scaledToFill() } }
            .overlay { if place != nil { Color.white.opacity(0.3) } }
            .clipped()
            .overlay(alignment: .bottomLeading) { if photo.isVideo { Image(systemName: "video.fill").font(.caption).foregroundStyle(.white).shadow(radius: 2).padding(6) } }
            .overlay(alignment: .bottomTrailing) {
                if let place {
                    Group { if isOrdered { Text(verbatim: "\(place + 1)").font(.caption.bold()).monospacedDigit() } else { Image(systemName: "checkmark").font(.caption.bold()) } }
                        .foregroundStyle(.white).frame(width: 24, height: 24).background(.tint, in: Circle()).overlay { Circle().stroke(.white, lineWidth: 1.5) }.padding(6)
                }
            }
            .contentShape(Rectangle())
            .task(id: photo.id) { if picture == nil, let preview = await photo.preview(side: 130 * scale) { picture = preview } }
    }
}
