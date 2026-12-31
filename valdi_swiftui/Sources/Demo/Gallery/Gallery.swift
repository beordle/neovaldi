import SwiftUI

/// Pages that show what the framework has, one for each area. `--gallery <name>` opens one of them alone.
enum Gallery: String, CaseIterable {
    case compositing, layout, drawing, space, uikit, symbols, controls, containers, motion, text, assisted, places, charts, system, media, device, files, map

    static let asked: Gallery? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let at = arguments.firstIndex(of: "--gallery"), at + 1 < arguments.count else { return nil }
        return Gallery(rawValue: arguments[at + 1])
    }()

    @ViewBuilder @MainActor var page: some View {
        switch self {
        case .compositing: CompositingGallery()
        case .layout: LayoutGallery()
        case .drawing: DrawingGallery()
        case .space: SpaceGallery()
        case .uikit: UIKitGallery()
        case .symbols: SymbolsGallery()
        case .controls: ControlsGallery()
        case .containers: ContainersGallery()
        case .motion: MotionGallery()
        case .text: TextGallery()
        case .assisted: AssistedGallery()
        case .places: PlacesGallery()
        case .charts: ChartsGallery()
        case .system: SystemGallery()
        case .media: MediaGallery()
        case .device: DeviceGallery()
        case .files: FilesGallery()
        case .map: MapGallery()
        }
    }
}
