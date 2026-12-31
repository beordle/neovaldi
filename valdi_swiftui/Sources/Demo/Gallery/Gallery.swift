import SwiftUI

/// Pages that show what the framework has, one for each area. `--gallery <name>` opens one of them alone.
enum Gallery: String, CaseIterable {
    case compositing, layout, drawing, controls, containers, motion, text, assisted, charts, system, media, device, files, map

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
        case .controls: ControlsGallery()
        case .containers: ContainersGallery()
        case .motion: MotionGallery()
        case .text: TextGallery()
        case .assisted: AssistedGallery()
        case .charts: ChartsGallery()
        case .system: SystemGallery()
        case .media: MediaGallery()
        case .device: DeviceGallery()
        case .files: FilesGallery()
        case .map: MapGallery()
        }
    }
}
