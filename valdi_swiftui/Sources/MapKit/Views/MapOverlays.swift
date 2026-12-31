import CoreLocation
import SwiftUI

/// What lies over a map, between the bars: its controls, whose data it is, and what is wrong with it.
struct MapOverlays: View {
    @Environment(\.mapModel) private var model
    @Environment(\.mapControls) private var controls
    var body: some View {
        ZStack {
            MapNotice()
            ControlLayout { if let controls { controls } else { MapCompass(); MapScaleView() } }.padding(10)
            MapCredits().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(4)
        }
    }
}

/// Whose data the map is made of. Those who give them away ask for no more than that this is seen, so nothing hides it.
private struct MapCredits: View {
    @Environment(\.mapModel) private var model
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        if let credits = model?.page.credits, !credits.isEmpty {
            CreditLayout {
                ForEach(Array(credits.enumerated()), id: \.offset) { _, credit in
                    if let url = credit.url { Link(destination: url) { Text(verbatim: credit.text) } } else { Text(verbatim: credit.text) }
                }
            }
            .font(.system(size: 10)).foregroundStyle(scheme == .dark ? Color(white: 0.85) : Color(white: 0.25)).tint(scheme == .dark ? Color(white: 0.85) : Color(white: 0.25))
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(scheme == .dark ? Color.black.opacity(0.55) : .white.opacity(0.75), in: RoundedRectangle(cornerRadius: 5))
        }
    }
}
/// In lines, as words are.
private struct CreditLayout: Layout {
    private func lay(_ width: CGFloat, _ subviews: Subviews) -> (places: [CGPoint], size: CGSize) {
        var places: [CGPoint] = [], at = CGPoint.zero, size = CGSize.zero, line: CGFloat = 0
        for subview in subviews {
            let part = subview.sizeThatFits(.unspecified)
            if at.x > 0, at.x + part.width > width { (at, line) = (CGPoint(x: 0, y: at.y + line), 0) }
            places.append(at)
            line = max(line, part.height)
            size = CGSize(width: max(size.width, at.x + part.width), height: at.y + line)
            at.x += part.width + 4
        }
        return (places, size)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { lay(proposal.width ?? .infinity, subviews).size }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, place) in zip(subviews, lay(bounds.width + 0.5, subviews).places) { subview.place(at: CGPoint(x: bounds.minX + place.x, y: bounds.minY + place.y), proposal: .unspecified) }
    }
}

/// Says so when the map did not come, or not all of it: an empty ground looks like a place where there is nothing.
private struct MapNotice: View {
    @Environment(\.mapModel) private var model
    @Environment(\.locale) private var locale
    var body: some View {
        switch model?.page.state {
        case .failed(let reason):
            VStack(spacing: 4) {
                Label(locale.isChinese ? "地图未能载入" : "The Map Did Not Load", systemImage: "map").font(.headline)
                Text(said(reason)).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(14).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14)).padding(20)
            .allowsHitTesting(false).accessibilityElement(children: .combine)
        case .partial(let reason):
            Text(locale.isChinese ? "部分地图未能载入：\(said(reason))" : "Part of the map did not load: \(said(reason))").font(.caption2)
                .padding(.horizontal, 10).padding(.vertical, 5).background(.regularMaterial, in: Capsule())
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, 10).padding(.horizontal, 60)
                .allowsHitTesting(false)
        case .slow:
            Text(locale.isChinese ? "正在载入地图…" : "Loading the map…").font(.caption2)
                .padding(.horizontal, 10).padding(.vertical, 5).background(.regularMaterial, in: Capsule())
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, 10).padding(.horizontal, 60)
                .allowsHitTesting(false)
        default: EmptyView()
        }
    }
    private func said(_ reason: MapPage.Reason) -> String {
        switch reason {
        case .offline: locale.isChinese ? "没有网络连接，或者连不上地图的服务器。" : "There is no connection, or the map’s server cannot be reached."
        case .refused: locale.isChinese ? "地图的服务器没有给出地图。" : "The map’s server gave no map."
        case .address: locale.isChinese ? "地图来源的网址不对。" : "The address of the map’s source is wrong."
        case .unable: locale.isChinese ? "这个浏览器不能显示地图。" : "This browser cannot show maps."
        }
    }
}

// MARK: Controls

/// Which control it is, for the layout of those on a map.
private struct ControlKind: LayoutValueKey {
    enum Kind { case none, stacked, scale(HorizontalAlignment) }
    static var defaultValue: Kind { .none }
}
/// The scale at the top, and the others below each other in the top corner after it. Views that are no controls of a map are not shown.
private struct ControlLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            switch subview[ControlKind.self] {
            case .none: subview.leaveOut()
            case .stacked:
                guard size.width > 0, size.height > 0 else { subview.leaveOut(); continue }
                subview.place(at: CGPoint(x: bounds.maxX - size.width, y: y), proposal: .unspecified)
                y += size.height + 8
            case .scale(let alignment):
                let x = alignment == .trailing ? bounds.maxX - size.width : alignment == .center ? bounds.midX - size.width / 2 : bounds.minX
                subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: .unspecified)
            }
        }
    }
}
/// Finds the map that a control belongs to: the one that it lies on, or the one of its scope.
private struct ControlOf<Content: View>: View {
    let scope: Namespace.ID?
    @ViewBuilder let content: (MapModel) -> Content
    @Environment(\.mapModel) private var model
    @Environment(\.mapScopes) private var scopes
    var body: some View { if let model = scope.flatMap({ scopes[$0]?.model }) ?? model { content(model) } }
}
/// Those that are there only when they are of use come and go gently.
private struct SeenIf: ViewModifier {
    let isUseful: Bool
    @Environment(\.mapControlVisibility) private var visibility
    func body(content: Content) -> some View {
        let isSeen = visibility == .visible || visibility == .automatic && isUseful
        content.opacity(isSeen ? 1 : 0).allowsHitTesting(isSeen).accessibilityHidden(!isSeen).animation(.easeOut(duration: 0.25), value: isSeen)
    }
}
private struct RoundControl: ButtonStyle {
    @Environment(\.controlSize) private var size
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        let side: CGFloat = switch size { case .mini: 28; case .small: 34; case .large: 52; case .extraLarge: 60; default: 44 }
        configuration.label.font(.system(size: side * 0.4, weight: .medium)).foregroundStyle(isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)).frame(width: side, height: side)
            .background(.regularMaterial, in: Circle()).contentShape(Circle()).opacity(configuration.isPressed ? 0.6 : 1).shadow(color: .black.opacity(0.12), radius: 3, y: 1)
    }
}

/// Points north, once the map has been turned. Pressed, it turns the map back.
@MainActor @preconcurrency public struct MapCompass: View {
    private let scope: Namespace.ID?
    public init(scope: Namespace.ID? = nil) { self.scope = scope }
    @Environment(\.locale) private var locale
    public var body: some View {
        ControlOf(scope: scope) { model in
            let state = model.controls
            Button { model.turn(heading: 0, pitch: 0) } label: { CompassFace(heading: state.heading, north: locale.isChinese ? "北" : "N") }
                .buttonStyle(RoundControl())
                .accessibilityLabel(locale.isChinese ? "指南针" : "Compass").accessibilityValue(value(state.heading)).accessibilityHint(locale.isChinese ? "让北在上" : "Turns north to the top")
                .modifier(SeenIf(isUseful: abs(remainder(state.heading, 360)) > 0.5 || state.pitch > 0.5))
        }
        .layoutValue(key: ControlKind.self, value: .stacked)
    }
    private func value(_ heading: Double) -> String {
        let index = Int((heading / 45).rounded()) % 8
        return locale.isChinese ? "朝\(["北", "东北", "东", "东南", "南", "西南", "西", "西北"][index])" : ["North", "Northeast", "East", "Southeast", "South", "Southwest", "West", "Northwest"][index]
    }
}
private struct CompassFace: View {
    let heading: Double, north: String
    var body: some View {
        ZStack {
            ForEach(0..<12) { index in
                Capsule().fill(index == 0 ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary)).frame(width: 1.5, height: index % 3 == 0 ? 5 : 3).offset(y: -17).rotationEffect(.degrees(Double(index) * 30 - heading))
            }
            Text(verbatim: north).font(.system(size: 13, weight: .bold)).foregroundStyle(Color.primary)
        }
        .frame(width: 40, height: 40)
    }
}

/// How far it is on the ground, while the map is made larger or smaller. In meters or in feet and miles, as the user's region has it.
@MainActor @preconcurrency public struct MapScaleView: View {
    private let scope: Namespace.ID?, alignment: HorizontalAlignment
    @_disfavoredOverload public init(anchorEdge: HorizontalEdge = .leading, scope: Namespace.ID? = nil) { (self.scope, alignment) = (scope, anchorEdge == .leading ? .leading : .trailing) }
    public init(alignment: HorizontalAlignment = .leading, scope: Namespace.ID? = nil) { (self.scope, self.alignment) = (scope, alignment) }
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var scheme
    public var body: some View {
        ControlOf(scope: scope) { model in
            let state = model.controls, rule = ScaleRule(metersPerPoint: state.metersPerPoint, locale: locale)
            VStack(alignment: alignment == .trailing ? .trailing : alignment == .center ? .center : .leading, spacing: 2) {
                HStack(spacing: 0) { ForEach(0..<4) { index in Rectangle().fill(index % 2 == 0 ? Color.primary : scheme == .dark ? .black : .white) } }
                    .frame(width: rule.width, height: 4).border(Color.primary, width: 0.5)
                Text(verbatim: rule.text).font(.caption2.weight(.medium)).monospacedDigit()
            }
            .padding(6).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            .accessibilityElement(children: .ignore).accessibilityLabel(locale.isChinese ? "比例尺" : "Scale").accessibilityValue(rule.text)
            .modifier(SeenIf(isUseful: state.isScaling)).allowsHitTesting(false)
        }
        .layoutValue(key: ControlKind.self, value: .scale(alignment))
    }
}
/// The longest round length that is no wider than a hundred points.
struct ScaleRule: Equatable {
    let width: CGFloat, text: String
    init(metersPerPoint: Double, locale: Locale) {
        guard metersPerPoint > 0, metersPerPoint.isFinite else {
            (width, text) = (100, "–")
            return
        }
        let most = metersPerPoint * 100
        func round(_ length: Double) -> Double {
            let power = pow(10, log10(length).rounded(.down))
            return [5.0, 2, 1].map { $0 * power }.first { $0 <= length * 1.000001 } ?? power
        }
        let isMetric = locale.measurementSystem == .metric, isShort = isMetric ? most < 1000 : most < 1609.344
        let unit = isMetric ? (isShort ? 1.0 : 1000) : isShort ? (locale.measurementSystem == .uk ? 0.9144 : 0.3048) : 1609.344, length = round(most / unit)
        let names = locale.isChinese ? (isMetric ? ("米", "公里") : (locale.measurementSystem == .uk ? "码" : "英尺", "英里")) : (isMetric ? ("m", "km") : (locale.measurementSystem == .uk ? "yd" : "ft", "mi"))
        width = CGFloat(length * unit / metersPerPoint)
        text = length.formatted(.number.precision(.fractionLength(length < 1 ? 1...3 : 0...0)).locale(locale)) + " " + (isShort ? names.0 : names.1)
    }
}

/// Leans the map back, so that it is seen from the side, or looks straight down again.
@MainActor @preconcurrency public struct MapPitchToggle: View {
    private let scope: Namespace.ID?
    public init(scope: Namespace.ID? = nil) { self.scope = scope }
    @Environment(\.locale) private var locale
    public var body: some View {
        ControlOf(scope: scope) { model in
            let state = model.controls, isLeaning = state.pitch > 0.5
            Button { model.turn(pitch: isLeaning ? 0 : 45) } label: { Text(verbatim: isLeaning ? "2D" : "3D").fontWeight(.semibold) }
                .buttonStyle(RoundControl())
                .accessibilityLabel(locale.isChinese ? "3D 地图" : "3D Map").accessibilityAddTraits(isLeaning ? [.isToggle, .isSelected] : .isToggle)
                // From far away leaning shows nothing more.
                .modifier(SeenIf(isUseful: isLeaning || state.metersPerPoint > 0 && state.metersPerPoint < 40))
        }
        .layoutValue(key: ControlKind.self, value: .stacked)
    }
}

/// Goes to where the user is and stays with them. Pressed the first time, it asks whether the app may know it.
@MainActor @preconcurrency public struct MapUserLocationButton: View {
    private let scope: Namespace.ID?
    public init(scope: Namespace.ID? = nil) { self.scope = scope }
    @Environment(\.locale) private var locale
    public var body: some View {
        ControlOf(scope: scope) { model in
            let follows = model.position.followsUserLocation, turns = model.position.followsUserHeading
            Button { model.follow() } label: { Image(systemName: turns ? "location.north.line.fill" : follows ? "location.fill" : "location") }
                .buttonStyle(RoundControl())
                .disabled(model.user.status == .denied || model.user.status == .restricted)
                .accessibilityLabel(locale.isChinese ? "我的位置" : "My Location")
                .accessibilityValue(turns ? (locale.isChinese ? "跟随朝向" : "Following With Heading") : follows ? (locale.isChinese ? "跟随" : "Following") : "")
                .modifier(SeenIf(isUseful: true))
        }
        .layoutValue(key: ControlKind.self, value: .stacked)
    }
}
