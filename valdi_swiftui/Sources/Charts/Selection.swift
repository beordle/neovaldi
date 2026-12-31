import SwiftUI

/// Finds the value under a finger on the plot. A place or a range is let go with the finger, a part of a circle stays.
struct Selecting: ViewModifier {
    let settings: ChartSettings
    /// Where the plot scrolls, a finger that is held selects and one that moves scrolls.
    let scrolls: Bool
    private var isSelecting: Bool { settings.xAxis.select != nil || settings.yAxis.select != nil || settings.selectAngle != nil }
    func body(content: Content) -> some View {
        if settings.gesture != nil || isSelecting {
            // Lies above the marks, as large as the plot.
            content.overlayPreferenceValue(ProxyKey.self) { proxy in surface(proxy ?? ChartProxy(nil)) }
        } else { content }
    }
    @ViewBuilder private func surface(_ proxy: ChartProxy) -> some View {
        let clear = Color.clear.contentShape(Rectangle()).accessibilityHidden(true)
        if let gesture = settings.gesture { gesture(AnyView(clear), proxy) } else if scrolls {
            clear.gesture(LongPressGesture(minimumDuration: 0.25).sequenced(before: DragGesture(minimumDistance: 0)).onChanged {
                if case .second(_, let drag?) = $0 { select(from: drag.startLocation, to: drag.location, proxy) }
            }.onEnded { _ in letGo() })
        } else {
            clear.gesture(DragGesture(minimumDistance: 0).onChanged { select(from: $0.startLocation, to: $0.location, proxy) }.onEnded { _ in letGo() })
        }
    }
    private func select(from start: CGPoint, to end: CGPoint, _ proxy: ChartProxy) {
        proxy.selectXValue(at: end.x)
        proxy.selectYValue(at: end.y)
        if settings.xAxis.select?.range != nil { proxy.selectXRange(from: start.x, to: end.x) }
        if settings.yAxis.select?.range != nil { proxy.selectYRange(from: start.y, to: end.y) }
        if settings.selectAngle != nil { proxy.selectAngleValue(at: proxy.angle(at: end)) }
    }
    private func letGo() {
        for select in [settings.xAxis.select, settings.yAxis.select] {
            select?.value?(nil)
            select?.range?(nil)
        }
    }
}
