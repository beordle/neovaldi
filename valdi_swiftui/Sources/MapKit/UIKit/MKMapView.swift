import CoreLocation
import SwiftUI
@_exported import UIKit

/// What a map view tells of itself, and asks. Each has an answer of its own for a delegate that has none.
@preconcurrency @MainActor public protocol MKMapViewDelegate: NSObjectProtocol {
    func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool)
    func mapViewDidChangeVisibleRegion(_ mapView: MKMapView)
    func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool)
    func mapViewWillStartLoadingMap(_ mapView: MKMapView)
    func mapViewDidFinishLoadingMap(_ mapView: MKMapView)
    func mapViewDidFailLoadingMap(_ mapView: MKMapView, withError error: any Error)
    func mapViewDidFinishRenderingMap(_ mapView: MKMapView, fullyRendered: Bool)
    func mapViewWillStartLocatingUser(_ mapView: MKMapView)
    func mapViewDidStopLocatingUser(_ mapView: MKMapView)
    func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation)
    func mapView(_ mapView: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool)
    func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView?
    func mapView(_ mapView: MKMapView, didAdd views: [MKAnnotationView])
    func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView)
    func mapView(_ mapView: MKMapView, didDeselect view: MKAnnotationView)
    func mapView(_ mapView: MKMapView, didSelect annotation: any MKAnnotation)
    func mapView(_ mapView: MKMapView, didDeselect annotation: any MKAnnotation)
    func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer
    func mapView(_ mapView: MKMapView, didAdd renderers: [MKOverlayRenderer])
}
extension MKMapViewDelegate {
    public func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {}
    public func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {}
    public func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {}
    public func mapViewWillStartLoadingMap(_ mapView: MKMapView) {}
    public func mapViewDidFinishLoadingMap(_ mapView: MKMapView) {}
    public func mapViewDidFailLoadingMap(_ mapView: MKMapView, withError error: any Error) {}
    public func mapViewDidFinishRenderingMap(_ mapView: MKMapView, fullyRendered: Bool) {}
    public func mapViewWillStartLocatingUser(_ mapView: MKMapView) {}
    public func mapViewDidStopLocatingUser(_ mapView: MKMapView) {}
    public func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation) {}
    public func mapView(_ mapView: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool) {}
    public func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? { nil }
    public func mapView(_ mapView: MKMapView, didAdd views: [MKAnnotationView]) {}
    public func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {}
    public func mapView(_ mapView: MKMapView, didDeselect view: MKAnnotationView) {}
    public func mapView(_ mapView: MKMapView, didSelect annotation: any MKAnnotation) {}
    public func mapView(_ mapView: MKMapView, didDeselect annotation: any MKAnnotation) {}
    public func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer { MKOverlayRenderer(overlay: overlay) }
    public func mapView(_ mapView: MKMapView, didAdd renderers: [MKOverlayRenderer]) {}
}
/// The map did not come.
public struct MKError: Error, Equatable, Sendable {
    public enum Code: UInt, Sendable { case unknown = 1, serverFailure, loadingThrottled, placemarkNotFound, directionsNotFound, decodingFailure }
    public let code: Code
    public init(_ code: Code) { self.code = code }
}

/// A map as a view of UIKit's. What it shows is the same as a `Map` does, drawn by the same model.
@preconcurrency @MainActor open class MKMapView: UIView {
    let model = MapModel()
    private let state = MapViewState()
    private let host = UIHostingController(rootView: AnyView(EmptyView()))
    open weak var delegate: (any MKMapViewDelegate)? {
        didSet {
            isUserAsked = false
            makeViews()
        }
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        host.rootView = AnyView(MapViewScreen(state: state, model: model))
        host.view.frame = bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(host.view)
        state.select = { [weak self] in self?.choose($0 as! ObjectIdentifier?, isByUser: true) }
        state.changes = [CameraListener(frequency: .continuous) { [weak self] _ in self?.cameraMoved() }, CameraListener(frequency: .onEnd) { [weak self] _ in self?.cameraRests() }]
        state.moved = { [weak self] in
            self?.willChange(false)
            self?.tellMode(false)
        }
        dress()
        model.settled = { [weak self] in self?.settled($0) }
        model.page.heard = { [weak self] in self?.heard($0) }
        model.user.moved = { [weak self] in self?.userMoved() }
    }
    open override func layoutSubviews() {
        super.layoutSubviews()
        host.view.frame = bounds
    }

    // MARK: What it shows

    /// Set, but not yet on the screen.
    private var isPending = true, isAnimated = false, isChanging = false
    private func go(_ position: MapCameraPosition, _ animated: Bool) {
        let there = trial(position)
        // Numbers that are none lead nowhere.
        guard there.target(of: position) != nil else { return }
        // To where it is already there is no way: nothing changes, and nobody is told that something does.
        if isPending || isChanging || model.view.size == .zero || there.view != model.view {
            willChange(animated)
            isPending = true
        }
        if animated, model.view.size != .zero { withAnimation(.smooth(duration: 0.5)) { state.position = position } } else { state.position = position }
        tellMode(animated)
    }
    private func tellMode(_ animated: Bool) {
        let mode = userTrackingMode
        if mode != toldMode {
            toldMode = mode
            delegate?.mapView(self, didChange: mode, animated: animated)
        }
    }
    private func willChange(_ animated: Bool) {
        guard !isChanging else { return }
        (isChanging, isAnimated) = (true, animated)
        delegate?.mapView(self, regionWillChangeAnimated: animated)
    }
    private var toldMode = MKUserTrackingMode.none
    private func cameraMoved() {
        isPending = false
        willChange(isAnimated)
        delegate?.mapViewDidChangeVisibleRegion(self)
    }
    /// The camera is where the app has sent it, though that may have been where it was.
    private func settled(_ position: MapCameraPosition) {
        guard isPending, position == state.position else { return }
        isPending = false
        cameraRests()
    }
    private func cameraRests() {
        guard isChanging else { return }
        isChanging = false
        delegate?.mapView(self, regionDidChangeAnimated: isAnimated)
        isAnimated = false
    }
    /// How it is seen now, or will be with the next frame.
    private var shown: MapModel { isPending || model.view.size == .zero ? trial(state.position) : model }
    private func trial(_ position: MapCameraPosition) -> MapModel {
        let other = MapModel()
        var settings = state.settings
        settings.holder = .own(position.positionedByUser ? .camera(model.view.camera(at: model.middle)) : position)
        _ = other.take(settings, size: bounds.width > 0 && bounds.height > 0 ? bounds.size : CGSize(width: 390, height: 844), insets: model.insets)
        return other
    }

    open var region: MKCoordinateRegion { get { MKCoordinateRegion(shown.shownRect) } set { setRegion(newValue, animated: false) } }
    open func setRegion(_ region: MKCoordinateRegion, animated: Bool) { go(.region(region), animated) }
    open var centerCoordinate: CLLocationCoordinate2D { get { camera.centerCoordinate } set { setCenter(newValue, animated: false) } }
    open func setCenter(_ coordinate: CLLocationCoordinate2D, animated: Bool) {
        // As large as it was: the distance changes with the latitude.
        let there = shown.moved(to: coordinate)
        go(.camera(there), animated)
    }
    open var visibleMapRect: MKMapRect { get { shown.shownRect } set { setVisibleMapRect(newValue, animated: false) } }
    open func setVisibleMapRect(_ mapRect: MKMapRect, animated animate: Bool) { go(.rect(mapRect), animate) }
    open func setVisibleMapRect(_ mapRect: MKMapRect, edgePadding insets: UIEdgeInsets, animated animate: Bool) { go(.rect(padded(mapRect, insets)), animate) }
    private func padded(_ rect: MKMapRect, _ insets: UIEdgeInsets) -> MKMapRect {
        let width = bounds.width - insets.left - insets.right, height = bounds.height - insets.top - insets.bottom
        guard width > 0, height > 0 else { return rect }
        let share = max(rect.width / Double(width), rect.height / Double(height)), across = share * Double(width), down = share * Double(height)
        let (x, y) = (rect.midX - across / 2 - share * Double(insets.left), rect.midY - down / 2 - share * Double(insets.top))
        return MKMapRect(x: x, y: y, width: share * Double(bounds.width), height: share * Double(bounds.height))
    }
    open func regionThatFits(_ region: MKCoordinateRegion) -> MKCoordinateRegion { MKCoordinateRegion(trial(.region(region)).shownRect) }
    open func mapRectThatFits(_ mapRect: MKMapRect) -> MKMapRect { trial(.rect(mapRect)).shownRect }
    open func mapRectThatFits(_ mapRect: MKMapRect, edgePadding insets: UIEdgeInsets) -> MKMapRect { mapRectThatFits(padded(mapRect, insets)) }
    open var camera: MKMapCamera { get { MKMapCamera(shown.view.camera(at: shown.middle)) } set { setCamera(newValue, animated: false) } }
    open func setCamera(_ camera: MKMapCamera, animated: Bool) { go(.camera(MapCamera(camera)), animated) }

    /// Within which the middle of the map stays.
    open class CameraBoundary: NSObject, @unchecked Sendable {
        public let mapRect: MKMapRect
        public init?(mapRect: MKMapRect) {
            guard !mapRect.isNull, !mapRect.isEmpty else { return nil }
            self.mapRect = mapRect
        }
        public convenience init?(coordinateRegion region: MKCoordinateRegion) { self.init(mapRect: region.rect) }
        open var region: MKCoordinateRegion { MKCoordinateRegion(mapRect) }
    }
    /// How close to its middle the map can be seen, and from how far.
    open class CameraZoomRange: NSObject, @unchecked Sendable {
        public let minCenterCoordinateDistance, maxCenterCoordinateDistance: CLLocationDistance
        public init?(minCenterCoordinateDistance minDistance: CLLocationDistance, maxCenterCoordinateDistance maxDistance: CLLocationDistance) {
            guard minDistance == MKMapCameraZoomDefault || maxDistance == MKMapCameraZoomDefault || minDistance <= maxDistance else { return nil }
            (minCenterCoordinateDistance, maxCenterCoordinateDistance) = (minDistance, maxDistance)
        }
        public convenience init?(minCenterCoordinateDistance minDistance: CLLocationDistance) { self.init(minCenterCoordinateDistance: minDistance, maxCenterCoordinateDistance: MKMapCameraZoomDefault) }
        public convenience init?(maxCenterCoordinateDistance maxDistance: CLLocationDistance) { self.init(minCenterCoordinateDistance: MKMapCameraZoomDefault, maxCenterCoordinateDistance: maxDistance) }
    }
    open var cameraBoundary: CameraBoundary? { didSet { limit() } }
    open func setCameraBoundary(_ cameraBoundary: CameraBoundary?, animated: Bool) { self.cameraBoundary = cameraBoundary }
    open var cameraZoomRange: CameraZoomRange! = CameraZoomRange(minCenterCoordinateDistance: MKMapCameraZoomDefault) { didSet { limit() } }
    open func setCameraZoomRange(_ cameraZoomRange: CameraZoomRange?, animated: Bool) { self.cameraZoomRange = cameraZoomRange }
    private func limit() {
        func distance(_ distance: Double?) -> Double? { distance == MKMapCameraZoomDefault ? nil : distance }
        let least = distance(cameraZoomRange?.minCenterCoordinateDistance), most = distance(cameraZoomRange?.maxCenterCoordinateDistance)
        state.settings.bounds = cameraBoundary.map { MapCameraBounds(centerCoordinateBounds: $0.mapRect, minimumDistance: least, maximumDistance: most) } ?? MapCameraBounds(minimumDistance: least, maximumDistance: most)
        // What is out of bounds comes back into them.
        go(.camera(shown.view.camera(at: shown.middle)), false)
    }

    // MARK: How it looks, and what the user can do

    open var preferredConfiguration: MKMapConfiguration = MKStandardMapConfiguration() { didSet { dress() } }
    private func dress() { state.style = standard.style(hasHighBuildings: showsBuildings) }
    private var standard: MKStandardMapConfiguration { preferredConfiguration as? MKStandardMapConfiguration ?? MKStandardMapConfiguration() }
    private func configure(_ change: (MKStandardMapConfiguration) -> Void) {
        let next = MKStandardMapConfiguration(elevationStyle: standard.elevationStyle, emphasisStyle: standard.emphasisStyle)
        next.pointOfInterestFilter = standard.pointOfInterestFilter
        change(next)
        preferredConfiguration = next
    }
    open var mapType: MKMapType { get { standard.emphasisStyle == .muted ? .mutedStandard : .standard } set { configure { $0.emphasisStyle = newValue == .mutedStandard ? .muted : .default } } }
    open var pointOfInterestFilter: MKPointOfInterestFilter? { get { standard.pointOfInterestFilter } set { configure { $0.pointOfInterestFilter = newValue } } }
    @available(*, deprecated, message: "Use pointOfInterestFilter") open var showsPointsOfInterest: Bool {
        get { pointOfInterestFilter != .excludingAll }
        set { pointOfInterestFilter = newValue ? nil : .excludingAll }
    }
    /// Buildings stand up once the camera leans.
    open var showsBuildings = true { didSet { dress() } }
    private func allow(_ mode: MapInteractionModes, _ isAllowed: Bool) { if isAllowed { state.settings.modes.insert(mode) } else { state.settings.modes.remove(mode) } }
    open var isZoomEnabled: Bool { get { state.settings.modes.contains(.zoom) } set { allow(.zoom, newValue) } }
    open var isScrollEnabled: Bool { get { state.settings.modes.contains(.pan) } set { allow(.pan, newValue) } }
    open var isPitchEnabled: Bool { get { state.settings.modes.contains(.pitch) } set { allow(.pitch, newValue) } }
    open var isRotateEnabled: Bool { get { state.settings.modes.contains(.rotate) } set { allow(.rotate, newValue) } }
    open var showsCompass: Bool { get { state.hasCompass } set { state.hasCompass = newValue } }
    open var showsScale: Bool { get { state.hasScale } set { state.hasScale = newValue } }
    open var showsUserTrackingButton: Bool { get { state.hasTracking } set { state.hasTracking = newValue } }
    open var pitchButtonVisibility: MKFeatureVisibility { get { state.pitchButton } set { state.pitchButton = newValue } }

    // MARK: The user

    public let userLocation = MKUserLocation()
    open var showsUserLocation: Bool {
        get { state.settings.showsUser }
        set {
            guard newValue != showsUserLocation else { return }
            state.settings.showsUser = newValue
            userLocation.isUpdating = newValue
            isUserAsked = false
            makeViews()
            if newValue { delegate?.mapViewWillStartLocatingUser(self) } else { delegate?.mapViewDidStopLocatingUser(self) }
        }
    }
    /// Whether the user may be somewhere in the picture, as far as the place is known.
    open var isUserLocationVisible: Bool {
        guard let location = userLocation.location, location.coordinate.isFinite else { return false }
        let seen = visibleMapRect, reach = max(location.horizontalAccuracy, 0) * MKMapPointsPerMeterAtLatitude(location.coordinate.latitude), near = seen.insetBy(dx: -reach, dy: -reach)
        var place = MKMapPoint(location.coordinate)
        place.x = near.midX + remainder(place.x - near.midX, World.width)
        return near.contains(place)
    }
    open var userTrackingMode: MKUserTrackingMode {
        get { state.position.followsUserLocation ? (state.position.followsUserHeading ? .followWithHeading : .follow) : .none }
        set { setUserTrackingMode(newValue, animated: false) }
    }
    open func setUserTrackingMode(_ mode: MKUserTrackingMode, animated: Bool) {
        let camera = MapCameraPosition.camera(shown.view.camera(at: shown.middle))
        if mode != .none { showsUserLocation = true }
        go(mode == .none ? camera : .userLocation(followsHeading: mode == .followWithHeading, fallback: camera), animated)
    }
    private func userMoved() {
        (userLocation.location, userLocation.heading) = (model.user.location, model.user.heading)
        makeViews()
        delegate?.mapView(self, didUpdate: userLocation)
    }
    private func heard(_ told: String) {
        switch told {
        case "ready": delegate?.mapViewDidFinishLoadingMap(self)
        case "failed": delegate?.mapViewDidFailLoadingMap(self, withError: MKError(.serverFailure))
        case "idle": delegate?.mapViewDidFinishRenderingMap(self, fullyRendered: true)
        default: break
        }
    }
    open override func _draw(at time: Double) {
        if !isLoading { delegate?.mapViewWillStartLoadingMap(self) }
        isLoading = true
    }
    private var isLoading = false

    // MARK: Annotations

    public private(set) var annotations: [any MKAnnotation] = []
    private var views: [ObjectIdentifier: MKAnnotationView] = [:], unused: [String: [MKAnnotationView]] = [:]
    open func addAnnotation(_ annotation: any MKAnnotation) { addAnnotations([annotation]) }
    open func addAnnotations(_ annotations: [any MKAnnotation]) {
        self.annotations += annotations.filter { one in !self.annotations.contains { $0 === one } }
        makeViews()
    }
    open func removeAnnotation(_ annotation: any MKAnnotation) { removeAnnotations([annotation]) }
    open func removeAnnotations(_ annotations: [any MKAnnotation]) {
        for one in annotations {
            if state.selected == ObjectIdentifier(one) { choose(nil, isByUser: false) }
            self.annotations.removeAll { $0 === one }
            (one as? MKShape)?.shown[ObjectIdentifier(self)] = nil
            if let view = views.removeValue(forKey: ObjectIdentifier(one)), let kind = view.reuseIdentifier { unused[kind, default: []].append(view) }
        }
        show()
    }
    open func annotations(in mapRect: MKMapRect) -> Set<AnyHashable> { Set(annotations.filter { mapRect.contains(MKMapPoint($0.coordinate)) }.compactMap { ($0 as? NSObject).map { AnyHashable($0) } }) }
    open func view(for annotation: any MKAnnotation) -> MKAnnotationView? { views[ObjectIdentifier(annotation)] }
    /// One that is on the map no more.
    open func dequeueReusableAnnotationView(withIdentifier identifier: String) -> MKAnnotationView? {
        let view = unused[identifier]?.popLast()
        view?.prepareForReuse()
        return view
    }
    open func showAnnotations(_ annotations: [any MKAnnotation], animated: Bool) {
        addAnnotations(annotations)
        let rect = annotations.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: MKMapPoint($1.coordinate), size: MKMapSize())) }
        guard !rect.isNull else { return }
        let least = 1000 * MKMapPointsPerMeterAtLatitude(MKMapPoint(x: rect.midX, y: rect.midY).coordinate.latitude), more = rect.width < least && rect.height < least ? rect.insetBy(dx: (rect.width - least) / 2, dy: (rect.height - least) / 2) : rect
        setVisibleMapRect(more, edgePadding: UIEdgeInsets(top: min(72, bounds.height / 5), left: min(48, bounds.width / 6), bottom: min(48, bounds.height / 6), right: min(48, bounds.width / 6)), animated: animated)
    }
    /// The delegate has said whether it has a view of its own for the user. Without one there is the blue dot, which is no view.
    private var isUserAsked = false
    private var userView: MKAnnotationView? { views[ObjectIdentifier(userLocation)] }
    private func makeViews() {
        var added: [MKAnnotationView] = []
        if !showsUserLocation { views[ObjectIdentifier(userLocation)] = nil } else if !isUserAsked, let delegate, userLocation.location != nil {
            isUserAsked = true
            let view = delegate.mapView(self, viewFor: userLocation)
            views[ObjectIdentifier(userLocation)] = view
            if let view {
                view.annotation = userLocation
                view.redraw = { [weak self] in self?.show() }
                view.prepareForDisplay()
                added.append(view)
            }
        }
        for annotation in annotations where views[ObjectIdentifier(annotation)] == nil {
            let view = delegate?.mapView(self, viewFor: annotation) ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: nil)
            view.annotation = annotation
            view.redraw = { [weak self] in self?.show() }
            view.prepareForDisplay()
            (annotation as? MKShape)?.shown[ObjectIdentifier(self)] = { [weak self] in self?.show() }
            views[ObjectIdentifier(annotation)] = view
            added.append(view)
        }
        show()
        if !added.isEmpty { delegate?.mapView(self, didAdd: added) }
    }

    open var selectedAnnotations: [any MKAnnotation] {
        get { (annotations + [userLocation]).filter { ObjectIdentifier($0) == state.selected } }
        set { choose(newValue.first.map { ObjectIdentifier($0) }, isByUser: false) }
    }
    open func selectAnnotation(_ annotation: any MKAnnotation, animated: Bool) { choose(ObjectIdentifier(annotation), isByUser: false) }
    open func deselectAnnotation(_ annotation: (any MKAnnotation)?, animated: Bool) { if let annotation, state.selected == ObjectIdentifier(annotation) { choose(nil, isByUser: false) } }
    private func choose(_ id: ObjectIdentifier?, isByUser: Bool) {
        guard id != state.selected else { return }
        if let id, isByUser, views[id]?.isEnabled == false { return }
        func tell(_ id: ObjectIdentifier?, _ isSelected: Bool) {
            guard let id, let annotation = (annotations + [userLocation]).first(where: { ObjectIdentifier($0) == id }), let view = views[id] else { return }
            view.setSelected(isSelected, animated: isByUser)
            if isSelected {
                delegate?.mapView(self, didSelect: view)
                delegate?.mapView(self, didSelect: annotation)
            } else {
                delegate?.mapView(self, didDeselect: view)
                delegate?.mapView(self, didDeselect: annotation)
            }
        }
        let old = state.selected
        state.selected = id
        tell(old, false)
        tell(id, true)
        show()
    }

    // MARK: Overlays

    private var laid: [(overlay: any MKOverlay, level: MKOverlayLevel, renderer: MKOverlayRenderer?)] = []
    open var overlays: [any MKOverlay] { laid.map(\.overlay) }
    open func overlays(in level: MKOverlayLevel) -> [any MKOverlay] { laid.filter { $0.level == level }.map(\.overlay) }
    open func renderer(for overlay: any MKOverlay) -> MKOverlayRenderer? { laid.first { $0.overlay === overlay }?.renderer }
    open func addOverlay(_ overlay: any MKOverlay) { addOverlay(overlay, level: .aboveLabels) }
    open func addOverlays(_ overlays: [any MKOverlay]) { overlays.forEach { addOverlay($0) } }
    open func addOverlay(_ overlay: any MKOverlay, level: MKOverlayLevel) { insert(overlay, laid.count, level) }
    open func addOverlays(_ overlays: [any MKOverlay], level: MKOverlayLevel) { overlays.forEach { addOverlay($0, level: level) } }
    open func insertOverlay(_ overlay: any MKOverlay, at index: Int, level: MKOverlayLevel) {
        // It counts among those of its level.
        let there = laid.indices.filter { laid[$0].level == level }
        insert(overlay, index < there.count ? there[max(index, 0)] : laid.count, level)
    }
    open func insertOverlay(_ overlay: any MKOverlay, at index: Int) { insertOverlay(overlay, at: index, level: .aboveLabels) }
    open func insertOverlay(_ overlay: any MKOverlay, above sibling: any MKOverlay) { if let index = index(of: sibling) { insert(overlay, index + 1, laid[index].level) } }
    open func insertOverlay(_ overlay: any MKOverlay, below sibling: any MKOverlay) { if let index = index(of: sibling) { insert(overlay, index, laid[index].level) } }
    open func exchangeOverlay(_ overlay1: any MKOverlay, with overlay2: any MKOverlay) {
        guard let a = index(of: overlay1), let b = index(of: overlay2) else { return }
        exchangeOverlay(at: a, withOverlayAt: b)
    }
    open func exchangeOverlay(at index1: Int, withOverlayAt index2: Int) {
        laid.swapAt(index1, index2)
        show()
    }
    open func removeOverlay(_ overlay: any MKOverlay) { removeOverlays([overlay]) }
    open func removeOverlays(_ overlays: [any MKOverlay]) {
        laid.removeAll { one in overlays.contains { $0 === one.overlay } }
        show()
    }
    private func index(of overlay: any MKOverlay) -> Int? { laid.firstIndex { $0.overlay === overlay } }
    private func insert(_ overlay: any MKOverlay, _ index: Int, _ level: MKOverlayLevel) {
        guard self.index(of: overlay) == nil else { return }
        let renderer = delegate?.mapView(self, rendererFor: overlay)
        renderer?.redraw = { [weak self] in self?.show() }
        laid.insert((overlay, level, renderer), at: min(index, laid.count))
        show()
        if let renderer { delegate?.mapView(self, didAdd: [renderer]) }
    }

    private func show() {
        var items: [MapItem] = laid.compactMap { one in
            // Without a color there is nothing to see of it.
            guard let outline = MapOutline(one.overlay), var look = one.renderer?.look else { return nil }
            look.level = one.level
            return MapItem(id: MapIdentity(steps: [AnyHashable(ObjectIdentifier(one.overlay))]), content: .shape(outline), look: look)
        }
        for annotation in annotations {
            let id = ObjectIdentifier(annotation)
            guard let view = views[id], !view.isHidden else { continue }
            items.append(MapItem(id: MapIdentity(steps: [AnyHashable(id)]), content: .place(view.place(at: annotation.coordinate)), look: look(view, id)))
        }
        if let view = userView {
            let id = ObjectIdentifier(userLocation), mark = view.isHidden ? nil : view.place(at: userLocation.coordinate)
            items.append(MapItem(id: MapIdentity(steps: [AnyHashable(id)]), content: .user(MapUserPlace(anchor: .center, content: { _ in AnyView(EmptyView()) }, mark: mark)), look: look(view, id)))
        }
        state.items = items
    }

    private func look(_ view: MKAnnotationView, _ id: ObjectIdentifier) -> MapLook {
        var look = (view as? MKMarkerAnnotationView)?.look ?? MapLook()
        look.tag = AnyHashable(id)
        return look
    }

    // MARK: Points

    /// From another view to this one; from the window, without one.
    private func away(_ view: UIView?) -> CGPoint {
        convert(bounds.origin, to: view)
    }
    open func convert(_ coordinate: CLLocationCoordinate2D, toPointTo view: UIView?) -> CGPoint {
        let point = shown.view.project(MKMapPoint(coordinate)) ?? CGPoint(x: -1e6, y: -1e6), away = away(view)
        return CGPoint(x: point.x + away.x, y: point.y + away.y)
    }
    open func convert(_ point: CGPoint, toCoordinateFrom view: UIView?) -> CLLocationCoordinate2D {
        let away = away(view)
        guard let place = shown.view.unproject(CGPoint(x: point.x - away.x, y: point.y - away.y)) else { return kCLLocationCoordinate2DInvalid }
        return MKMapPoint(x: World.wrapped(place.x), y: place.y).coordinate
    }
    open func convert(_ region: MKCoordinateRegion, toRectTo view: UIView?) -> CGRect {
        let rect = region.rect, away = away(view), seen = shown.view, middle = MKMapPoint(x: rect.midX, y: rect.midY)
        let start = seen.project(middle) ?? .zero
        let corners = [(rect.minX, rect.minY), (rect.maxX, rect.minY), (rect.minX, rect.maxY), (rect.maxX, rect.maxY)].compactMap { corner -> CGPoint? in
            // From the middle on, so that a region is not torn at the 180th meridian.
            seen.project(way: remainder(middle.x - seen.center.x, World.width) + corner.0 - middle.x, corner.1 - seen.center.y)
        }
        let (left, right) = (corners.map(\.x).min() ?? start.x, corners.map(\.x).max() ?? start.x), (top, bottom) = (corners.map(\.y).min() ?? start.y, corners.map(\.y).max() ?? start.y)
        return CGRect(x: left + away.x, y: top + away.y, width: right - left, height: bottom - top)
    }
    open func convert(_ rect: CGRect, toRegionFrom view: UIView?) -> MKCoordinateRegion {
        let away = away(view), rect = rect.offsetBy(dx: -away.x, dy: -away.y)
        let corners = [(rect.minX, rect.minY), (rect.maxX, rect.minY), (rect.minX, rect.maxY), (rect.maxX, rect.maxY)].compactMap { shown.view.unproject(CGPoint(x: $0.0, y: $0.1)) }
        return MKCoordinateRegion(MapOutline.bounds(corners))
    }
}
/// The distance that a `CameraZoomRange` has where the app gives none.
public let MKMapCameraZoomDefault: CLLocationDistance = -1

/// What a map view has its `Map` show.
@MainActor @Observable private final class MapViewState {
    var position = MapCameraPosition.rect(.world) { didSet { if position.positionedByUser, !oldValue.positionedByUser { moved() } } }
    var settings = MapSettings()
    var style = MapStyle.standard
    var items: [MapItem] = []
    var selected: ObjectIdentifier?
    var hasCompass = true
    var hasScale = false
    var hasTracking = false
    var pitchButton = MKFeatureVisibility.hidden
    @ObservationIgnored var changes: [CameraListener] = []
    @ObservationIgnored var select: (AnyHashable?) -> Void = { _ in }
    @ObservationIgnored var moved: () -> Void = {}
}
private struct MapViewScreen: View {
    let state: MapViewState, model: MapModel
    var body: some View {
        var settings = state.settings
        settings.owner = model
        settings.holder = .position(Binding(get: { [state] in state.position }, set: { [state] in state.position = $0 }))
        settings.selection = SelectionAccess(get: { [state] in state.selected.map { AnyHashable($0) } }, set: { [state] in state.select($0) }, accepts: { $0.base is ObjectIdentifier }, value: nil, feature: { nil })
        let items = state.items
        return MapScreen(settings: settings) { items }
            .mapStyle(state.style)
            .environment(\.mapListeners, state.changes)
            .mapControls {
                if state.hasTracking { MapUserLocationButton() }
                if state.hasCompass { MapCompass() }
                if state.pitchButton != .hidden { MapPitchToggle().mapControlVisibility(state.pitchButton == .visible ? .visible : .automatic) }
                if state.hasScale { MapScaleView() }
            }
    }
}

/// One of a map's controls as a view, for a map view that an app has.
@preconcurrency @MainActor open class _MapControlView: UIView {
    private let host = UIHostingController(rootView: AnyView(EmptyView()))
    open weak var mapView: MKMapView? { didSet { show() } }
    var size: CGSize { CGSize(width: 44, height: 44) }
    open override var intrinsicContentSize: CGSize { size }
    public override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(host.view)
        self.frame.size = size
    }
    open override func layoutSubviews() {
        super.layoutSubviews()
        host.view.frame = bounds
    }
    func show() { host.rootView = AnyView(control.environment(\.mapModel, mapView?.model)) }
    var control: AnyView { AnyView(EmptyView()) }
    fileprivate func seen(_ visibility: MKFeatureVisibility) -> Visibility { switch visibility { case .adaptive: .automatic; case .hidden: .hidden; case .visible: .visible } }
}
@preconcurrency @MainActor open class MKUserTrackingButton: _MapControlView {
    public convenience init(mapView: MKMapView?) {
        self.init(frame: .zero)
        self.mapView = mapView
        show()
    }
    override var control: AnyView { AnyView(MapUserLocationButton()) }
}
@preconcurrency @MainActor open class MKCompassButton: _MapControlView {
    public convenience init(mapView: MKMapView?) {
        self.init(frame: .zero)
        self.mapView = mapView
        show()
    }
    open var compassVisibility = MKFeatureVisibility.adaptive { didSet { show() } }
    override var control: AnyView { AnyView(MapCompass().mapControlVisibility(seen(compassVisibility))) }
}
@preconcurrency @MainActor open class MKScaleView: _MapControlView {
    public enum Alignment: Int, Sendable { case leading = 0, trailing, center }
    public convenience init(mapView: MKMapView?) {
        self.init(frame: .zero)
        self.mapView = mapView
        show()
    }
    override var size: CGSize { CGSize(width: 140, height: 36) }
    open var scaleVisibility = MKFeatureVisibility.adaptive { didSet { show() } }
    open var legendAlignment = Alignment.leading { didSet { show() } }
    override var control: AnyView { AnyView(MapScaleView(alignment: legendAlignment == .leading ? .leading : legendAlignment == .trailing ? .trailing : .center).mapControlVisibility(seen(scaleVisibility))) }
}
