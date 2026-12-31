import CoreLocation
import SwiftUI
import UIKit

/// A map with all that lies on it: the ground, what the app has put on it, the controls, and whose map it is.
struct MapScreen: View {
    let settings: MapSettings
    let items: @MainActor () -> [MapItem]
    @State private var own = MapModel()
    @Environment(\.self) private var environment
    private var model: MapModel { settings.owner ?? own }

    var body: some View {
        let settings = said, model = model, items = items()
        let _ = model.show(items + featured(settings))
        return ZStack {
            GeometryReader { geometry in
                let _ = model.flights, insets = geometry.safeAreaInsets, isLeftToRight = environment.layoutDirection == .leftToRight
                let _ = place(geometry)
                // It goes on under the bars, and shows what it is to show between them.
                let size = CGSize(width: geometry.size.width + insets.leading + insets.trailing, height: geometry.size.height + insets.top + insets.bottom)
                let goal = model.take(settings, size: size, insets: insets, isLeftToRight: isLeftToRight)
                MapStage(progress: goal, model: model, version: model.version, selection: settings.selection?.get(), isLit: model.user.location != nil)
                    .frame(width: size.width, height: size.height)
                    .offset(x: -insets.leading, y: -insets.top)
            }
            MapOverlays().environment(\.mapModel, model)
        }
        .onAppear {
            if let id = settings.scope { environment.mapScopes[id]?.take(model) }
            environment.mapReader?.take(model)
        }
    }
    private func place(_ geometry: GeometryProxy) { model.geometry = geometry }
    /// With what the modifiers around the map say.
    private var said: MapSettings {
        var settings = settings
        (settings.style, settings.changes) = (environment.mapStyle, environment.mapListeners)
        settings.keyframes = environment.mapKeyframes
        (settings.isFeatureDisabled, settings.featureContent) = (environment.isMapFeatureDisabled, environment.mapFeatureContent)
        (settings.language, settings.isDark, settings.isStill) = (environment.locale.identifier(.bcp47), environment.colorScheme == .dark, environment.accessibilityReduceMotion)
        settings.pixels = environment.displayScale
        return settings
    }
    /// The feature of the map that is selected.
    private func featured(_ settings: MapSettings) -> [MapItem] {
        guard let feature = settings.selection?.feature() else { return [] }
        if let own = settings.featureContent?(feature), !own.isEmpty { return own.map { MapItem(id: MapIdentity(steps: ["feature"] + $0.id.steps), content: $0.content, look: selected($0.look, settings)) } }
        var look = MapLook()
        look.tint = feature.backgroundColor.map { AnyShapeStyle($0) }
        let place = MapPlace(coordinate: feature.coordinate, anchor: .bottom, isMarker: true, content: feature.image.map { AnyView($0) }, title: AnyView(Text(verbatim: feature.title ?? "")))
        return [MapItem(id: MapIdentity(steps: ["feature"]), content: .place(place), look: selected(look, settings))]
    }
    private func selected(_ look: MapLook, _ settings: MapSettings) -> MapLook {
        var look = look
        look.tag = settings.selection?.get()
        return look
    }
}

/// The map as it is seen at one moment. Everything in it is laid out by the same viewpoint in the same frame.
private struct MapStage: View, @preconcurrency Animatable {
    var progress: Double
    let model: MapModel
    /// What is on the map is made again when one of these changes, and only laid out again when the camera moves.
    let version: Int, selection: AnyHashable?, isLit: Bool
    var animatableData: Double { get { progress } set { progress = newValue } }
    @Environment(\.self) private var environment

    var body: some View {
        let _ = model.ticks, view = model.viewpoint(at: progress), settings = model.settings, modes = settings.modes
        let ground = MapGround(model: model, view: view, look: look(settings), steps: version, isDark: settings.isDark)
        ZStack(alignment: .topLeading) {
            ground
            MapDrawings(model: model, view: view)
            MapLayout(view: view, model: model) { MapMarks(model: model, version: version, selection: selection).equatable() }
        }
        .contentShape(Rectangle())
        .modifier(MapHands(model: model, modes: modes, selects: settings.selection != nil))
    }
    private func look(_ settings: MapSettings) -> [String: Any] {
        ["language": settings.language, "isDark": settings.isDark, "isMuted": settings.style.emphasis.isMuted, "hasHighBuildings": settings.style.elevation.isRealistic, "isStill": settings.isStill,
         "places": settings.style.places.described]
    }
}

/// What the user does with the map itself. What lies on it is asked first, and so is a finger that is already with something else.
private struct MapHands: ViewModifier {
    let model: MapModel, modes: MapInteractionModes, selects: Bool

    func body(content: Content) -> some View {
        content
            .gesture(SpatialTapGesture().onEnded { [weak model] in model?.select(at: $0.location) }, including: selects ? .all : .subviews)
            .gesture(claims, including: modes.isEmpty ? .subviews : .all)
            .simultaneousGesture(SpatialEventGesture().onChanged { [weak model] in model?.touched($0) }.onEnded { [weak model] in model?.touched($0) }, including: modes.isEmpty ? .subviews : .all)
            .modifier(WheelHand(model: model, isThere: modes.contains(.zoom)))
    }
    /// They only say that the fingers are the map's; where these are, it hears from each of them.
    private var claims: some Gesture {
        let drag = DragGesture(minimumDistance: modes.contains(.pan) ? 10 : 100_000).onChanged { [weak model] _ in model?.claim() }
        let pinch = MagnifyGesture().onChanged { [weak model] _ in model?.claim() }, turn = RotateGesture().onChanged { [weak model] _ in model?.claim() }
        return drag.simultaneously(with: pinch.simultaneously(with: turn))
    }
}
private struct WheelHand: ViewModifier {
    let model: MapModel, isThere: Bool
    func body(content: Content) -> some View {
        if isThere { content.onWheel { [weak model] in model?.wheel(at: $0, by: $1) } } else { content }
    }
}

/// The ground, which the page draws, as one picture.
private struct MapGround: UIViewRepresentable {
    let model: MapModel, view: Viewpoint, look: [String: Any], steps: Int, isDark: Bool

    final class Screen: UIView {
        fileprivate var model: MapModel?
        fileprivate var shown: Viewpoint?
        fileprivate var steps = -1, isDark: Bool?
        override func _draw(at time: Double) {
            guard let model, let shown, shown.size.width > 0 else { return }
            if let picture = model.page.draw(shown, pixels: model.settings.pixels) {
                layer.contentsGravity = .resize
                layer.contents = picture
            }
        }
        override func _display(at time: Double) {
            super._display(at: time)
            if !isHidden { model?.frame(at: time) }
        }
    }
    func makeUIView(context: Context) -> Screen { Screen() }
    func updateUIView(_ screen: Screen, context: Context) {
        if screen.model !== model {
            screen.model = model
            model.page.changed = { [weak screen] in screen?.setNeedsDisplay() }
        }
        screen.backgroundColor = isDark ? UIColor(red: 0.137, green: 0.149, blue: 0.169, alpha: 1) : UIColor(red: 0.961, green: 0.953, blue: 0.933, alpha: 1)
        model.page.dress(look)
        if screen.steps != steps || screen.isDark != isDark {
            (screen.steps, screen.isDark) = (steps, isDark)
            model.page.lay(GroundSteps.steps(model.items, context.environment))
            screen.setNeedsDisplay()
        }
        if screen.shown != view {
            screen.shown = view
            screen.setNeedsDisplay()
        }
    }
    static func dismantleUIView(_ screen: Screen, coordinator: ()) {
        screen.model?.page.close()
        screen.model?.user.want(false)
        screen.model = nil
    }
}

/// Lines and areas that are more than a color.
private struct MapDrawings: View {
    let model: MapModel, view: Viewpoint
    @Environment(\.self) private var environment
    var body: some View {
        ForEach(model.items.filter { if case .shape(let outline) = $0.content { GroundSteps.colors(outline, $0.look, environment) == nil } else { false } }) { item in
            if case .shape(let outline) = item.content {
                let path = path(outline), paints = GroundSteps.paints(outline, item.look)
                ZStack {
                    if let fill = paints.fill { path.fill(fill, style: FillStyle(eoFill: true)) }
                    if let stroke = paints.stroke { path.stroke(stroke.paint, style: stroke.style) }
                }
                .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
    private func path(_ outline: MapOutline) -> Path {
        Path { path in
            for points in model.projected(outline, view) {
                path.addLines(points)
                if outline.isArea { path.closeSubpath() }
            }
        }
    }
}

// MARK: What stands at a place

/// Where a view of the map belongs.
private struct MapSpot: LayoutValueKey {
    enum Part: Hashable {
        case content(MapIdentity)
        /// Below what it is the title of, which came before it.
        case title(MapIdentity)
        /// As large as so many meters are to each side.
        case around(Double)
    }
    let place: MKMapPoint, anchor: UnitPoint, part: Part
    static var defaultValue: MapSpot? { nil }
}
private struct MapLayout: Layout {
    let view: Viewpoint
    nonisolated(unsafe) weak var model: MapModel?
    nonisolated init(view: Viewpoint, model: MapModel) { (self.view, self.model) = (view, model) }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions(by: view.size) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var laid: [MapIdentity: CGRect] = [:]
        for subview in subviews {
            guard let spot = subview[MapSpot.self], var point = view.project(spot.place) else {
                subview.leaveOut()
                continue
            }
            var offered = ProposedViewSize.unspecified
            if case .around(let meters) = spot.part {
                let side = 2 * meters * view.scale * MKMapPointsPerMeterAtLatitude(spot.place.coordinate.latitude)
                offered = ProposedViewSize(width: side, height: side)
            }
            if case .title(let id) = spot.part, let content = laid[id] { point.y = content.maxY }
            let size = subview.sizeThatFits(offered)
            let frame = CGRect(x: point.x - size.width * spot.anchor.x, y: point.y - size.height * spot.anchor.y, width: size.width, height: size.height)
            if case .content(let id) = spot.part { laid[id] = frame }
            // What is a little outside may cast a shadow in here, or come in with the next frame.
            guard frame.insetBy(dx: -40, dy: -40).intersects(CGRect(origin: .zero, size: view.size)) else {
                subview.leaveOut()
                continue
            }
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: offered)
        }
        MainActor.assumeIsolated { model?.laid = laid }
    }
}

private struct MapMarks: View, @preconcurrency Equatable {
    let model: MapModel, version: Int, selection: AnyHashable?
    static func == (a: Self, b: Self) -> Bool { a.model === b.model && a.version == b.version && a.selection == b.selection }

    var body: some View {
        ForEach(model.items) { item in
            switch item.content {
            case .place(let place): mark(place, item)
            case .user(let place): MapUserMark(user: model.user, place: place, id: item.id)
            case .shape: EmptyView()
            }
        }
        if model.settings.showsUser, !model.items.contains(where: { if case .user = $0.content { true } else { false } }) {
            MapUserMark(user: model.user, place: MapUserPlace(anchor: .center, content: nil), id: MapIdentity(steps: ["user"]))
        }
    }
    @ViewBuilder private func mark(_ place: MapPlace, _ item: MapItem) -> some View {
        let tag = model.settings.selection?.tag(of: item), isSelected = tag != nil && tag == selection, point = MKMapPoint(place.coordinate), hasTitle = item.look.titles != .hidden && place.isNamed
        Group {
            if place.isMarker { MapBalloon(content: place.content, tint: item.look.tint, isSelected: isSelected, glyph: place.glyph) } else { place.content }
        }
        .tint(item.look.tint)
        .modifier(MapMarkVoice(title: place.isMarker ? place.title : nil, subtitle: place.subtitle, isSelected: isSelected, select: tag == nil ? nil : { [weak model, id = item.id] in model?.select(id) }))
        // Above the balloon, which is larger while it is selected.
        .overlay(alignment: .top) { place.callout.offset(y: -38 * (MapBalloon.grown - 1)) }
        .layoutValue(key: MapSpot.self, value: MapSpot(place: point, anchor: place.anchor, part: .content(item.id)))
        .zIndex(isSelected ? 2 : 1)
        if hasTitle {
            VStack(spacing: 0) {
                place.title
                if let subtitle = place.subtitle, !subtitle.isEmpty, item.look.subtitles != .hidden { Text(verbatim: subtitle).font(.caption2).foregroundStyle(.secondary) }
            }
            .font(.caption.weight(.semibold)).foregroundStyle(.primary).multilineTextAlignment(.center).lineLimit(2)
            .frame(maxWidth: 140).fixedSize(horizontal: true, vertical: true)
            .modifier(MapHalo())
            .allowsHitTesting(false).accessibilityHidden(place.isMarker)
            .layoutValue(key: MapSpot.self, value: MapSpot(place: point, anchor: .top, part: .title(item.id)))
            .zIndex(isSelected ? 2 : 0)
        }
    }
}
/// A title can be read on any ground.
private struct MapHalo: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let ground = scheme == .dark ? Color.black : .white
        content.shadow(color: ground, radius: 0.8).shadow(color: ground, radius: 0.8).shadow(color: ground.opacity(0.7), radius: 2)
    }
}
/// A marker is told of by its title, and what can be selected is a button.
private struct MapMarkVoice: ViewModifier {
    let title: AnyView?, subtitle: String?, isSelected: Bool, select: (() -> Void)?
    func body(content: Content) -> some View {
        if let title {
            content.accessibilityRepresentation { if let select { Button(action: select) { title }.accessibilityValue(subtitle ?? "").accessibilityAddTraits(isSelected ? .isSelected : []) } else { title.accessibilityValue(subtitle ?? "") } }
        } else if let select {
            content.accessibilityElement(children: .combine).accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton).accessibilityAction { select() }
        } else { content }
    }
}

/// The balloon of a marker. Its tip is at the place; selected, it grows out of it.
struct MapBalloon: View {
    let content: AnyView?, tint: AnyShapeStyle?, isSelected: Bool
    var glyph: AnyShapeStyle?
    static let grown: CGFloat = 1.6
    var body: some View {
        ZStack(alignment: .top) {
            Balloon().fill(tint ?? AnyShapeStyle(Color.red)).shadow(color: .black.opacity(0.3), radius: 2, y: 1)
            Group { if let content { content } else { Circle().frame(width: 10, height: 10) } }
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(glyph ?? AnyShapeStyle(.white)).lineLimit(1).minimumScaleFactor(0.5)
                .frame(width: 22, height: 22).padding(.top, 4)
        }
        .frame(width: 30, height: 38)
        .scaleEffect(isSelected ? Self.grown : 1, anchor: .bottom)
        .animation(.spring(duration: 0.35, bounce: 0.35), value: isSelected)
    }
    private struct Balloon: Shape {
        nonisolated func path(in rect: CGRect) -> Path {
            // A circle, whose lower part runs out into a tip.
            let radius = rect.width / 2, middle = CGPoint(x: rect.midX, y: rect.minY + radius)
            return Path { path in
                path.addArc(center: middle, radius: radius, startAngle: .degrees(126), endAngle: .degrees(54), clockwise: false)
                path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY), control: CGPoint(x: rect.midX + radius * 0.2, y: rect.minY + radius * 2.05))
                path.addQuadCurve(to: CGPoint(x: middle.x + radius * cos(126 * .pi / 180), y: middle.y + radius * sin(126 * .pi / 180)), control: CGPoint(x: rect.midX - radius * 0.2, y: rect.minY + radius * 2.05))
                path.closeSubpath()
            }
        }
    }
}

private struct MapUserMark: View {
    let user: MapUser, place: MapUserPlace, id: MapIdentity
    var body: some View {
        if let location = user.location {
            let point = MKMapPoint(location.coordinate), reach = max(location.horizontalAccuracy, 0)
            if let content = place.content {
                content(UserLocation(heading: user.heading, location: location)).layoutValue(key: MapSpot.self, value: MapSpot(place: point, anchor: place.anchor, part: .content(id)))
            } else {
                if reach > 10 { Circle().fill(.blue.opacity(0.15)).allowsHitTesting(false).accessibilityHidden(true).layoutValue(key: MapSpot.self, value: MapSpot(place: point, anchor: .center, part: .around(reach))) }
                UserDot(isPrecise: true).layoutValue(key: MapSpot.self, value: MapSpot(place: point, anchor: place.anchor, part: .content(id)))
            }
        }
    }
}
/// The blue dot.
struct UserDot: View {
    let isPrecise: Bool
    @Environment(\.locale) private var locale
    var body: some View {
        Circle().fill(.blue).padding(3).background(Circle().fill(.white).shadow(color: .black.opacity(0.3), radius: 3)).frame(width: 22, height: 22)
            .accessibilityElement().accessibilityLabel(locale.isChinese ? "我的位置" : "My Location")
    }
}
extension Locale { var isChinese: Bool { language.languageCode?.identifier == "zh" } }
