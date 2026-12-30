import SwiftUI

/// Where the values of a chart lie, for what is drawn beside it, and which value lies where.
public struct ChartProxy {
    struct Contents {
        let geometry: PlotGeometry
        /// Where the scales begin in the plot.
        let origin: CGPoint
        let size: CGSize
        let frame: Anchor<CGRect>
    }
    nonisolated(unsafe) let contents: Contents?
    var container: Anchor<CGRect>?
    init(_ contents: Contents?, container: Anchor<CGRect>? = nil) { (self.contents, self.container) = (contents, container) }

    private var model: ChartModel? { contents?.geometry.model }
    public var plotSize: CGSize { contents?.size ?? .zero }
    public var plotAreaSize: CGSize { plotSize }
    public var plotFrame: Anchor<CGRect>? { contents?.frame }
    /// What is seen of the plot, where it scrolls.
    public var plotContainerFrame: Anchor<CGRect>? { container ?? contents?.frame }
    /// Only of a chart that has a plot; `plotFrame` tells whether it does.
    public var plotAreaFrame: Anchor<CGRect> { contents!.frame }

    // MARK: Places

    public func position<P: Plottable>(forX value: P) -> CGFloat? { contents.flatMap { it in it.geometry.x?.center(value.datum).map { $0 + it.origin.x } } }
    public func position<P: Plottable>(forY value: P) -> CGFloat? { contents.flatMap { it in it.geometry.y?.center(value.datum).map { $0 + it.origin.y } } }
    public func position<X: Plottable, Y: Plottable>(for point: (x: X, y: Y)) -> CGPoint? {
        guard let x = position(forX: point.x), let y = position(forY: point.y) else { return nil }
        return CGPoint(x: x, y: y)
    }
    private func range(_ scale: PositionScale?, _ datum: _Datum, _ origin: CGFloat) -> ClosedRange<CGFloat>? {
        guard let scale else { return nil }
        if case .category(let name) = datum { return scale.band(name).map { min($0.0, $0.1) + origin...max($0.0, $0.1) + origin } }
        return scale.center(datum).map { $0 + origin...$0 + origin }
    }
    public func positionRange<P: Plottable>(forX value: P) -> ClosedRange<CGFloat>? { contents.flatMap { range($0.geometry.x, value.datum, $0.origin.x) } }
    public func positionRange<P: Plottable>(forY value: P) -> ClosedRange<CGFloat>? { contents.flatMap { range($0.geometry.y, value.datum, $0.origin.y) } }
    public func positionRange<X: Plottable, Y: Plottable>(for point: (x: X, y: Y)) -> CGRect? {
        guard let x = positionRange(forX: point.x), let y = positionRange(forY: point.y) else { return nil }
        return CGRect(x: x.lowerBound, y: y.lowerBound, width: x.upperBound - x.lowerBound, height: y.upperBound - y.lowerBound)
    }

    // MARK: Values

    func datum(atX position: CGFloat) -> _Datum? { contents.flatMap { $0.geometry.x?.datum(at: position - $0.origin.x) } }
    func datum(atY position: CGFloat) -> _Datum? { contents.flatMap { $0.geometry.y?.datum(at: position - $0.origin.y) } }
    public func value<P: Plottable>(atX position: CGFloat, as: P.Type = P.self) -> P? { datum(atX: position).flatMap { P($0, nearest: true) } }
    public func value<P: Plottable>(atY position: CGFloat, as: P.Type = P.self) -> P? { datum(atY: position).flatMap { P($0, nearest: true) } }
    public func value<X: Plottable, Y: Plottable>(at position: CGPoint, as: (X, Y).Type = (X, Y).self) -> (X, Y)? {
        guard let x = value(atX: position.x, as: X.self), let y = value(atY: position.y, as: Y.self) else { return nil }
        return (x, y)
    }
    /// From the top, clockwise.
    public func angle(at position: CGPoint) -> Angle {
        let turn = atan2(position.x - plotSize.width / 2, plotSize.height / 2 - position.y)
        return .radians(turn < 0 ? turn + 2 * .pi : turn)
    }
    func datum(atAngle angle: Angle) -> _Datum? {
        guard let model, model.angleTotal > 0 else { return nil }
        let turn = angle.radians / (2 * .pi)
        return .number((turn - turn.rounded(.down)) * model.angleTotal)
    }
    public func value<P: Plottable>(atAngle angle: Angle, as: P.Type = P.self) -> P? { datum(atAngle: angle).flatMap { P($0, nearest: true) } }

    // MARK: Domains and looks

    private func domain<P: Plottable>(_ data: [_Datum]?) -> [P] { data?.compactMap { P($0, nearest: true) } ?? [] }
    private func domain<P: Plottable, Look>(of looks: LookScale<Look>?) -> [P] {
        guard let looks else { return [] }
        // Numbers and dates have only a first and a last one.
        return domain(looks.isContinuous ? [looks.lower, looks.upper].map { P.self is Date.Type ? .date($0) : .number($0) } : looks.categories)
    }
    public func xDomain<P: Plottable>(dataType: P.Type) -> [P] { domain(contents?.geometry.x?.domain) }
    public func yDomain<P: Plottable>(dataType: P.Type) -> [P] { domain(contents?.geometry.y?.domain) }
    public func foregroundStyleDomain<P: Plottable>(dataType: P.Type) -> [P] { domain(of: model?.colors) }
    public func symbolDomain<P: Plottable>(dataType: P.Type) -> [P] { domain(of: model?.symbols) }
    public func symbolSizeDomain<P: Plottable>(dataType: P.Type) -> [P] { domain(of: model?.sizes) }
    public func lineStyleDomain<P: Plottable>(dataType: P.Type) -> [P] { domain(of: model?.lines) }
    public func foregroundStyle<P: Plottable>(for value: P) -> AnyShapeStyle? {
        guard let colors = model?.colors else { return nil }
        let look = colors.isContinuous ? colors.part(value.datum).map { part in PlotGeometry.between(colors.looks, part) } : colors.look(value.datum)
        return look.map { $0.shown }
    }
    public func symbol<P: Plottable>(for value: P) -> AnyChartSymbolShape? { model?.symbols?.look(value.datum).map { AnyChartSymbolShape($0) } }
    public func symbolSize<P: Plottable>(for value: P) -> CGFloat? { model?.sizes?.number(value.datum) }
    public func lineStyle<P: Plottable>(for value: P) -> StrokeStyle? { model?.lines?.look(value.datum) }

    // MARK: Selection

    private var settings: ChartSettings? { model?.settings }
    /// A place beyond the plot is the nearest in it.
    private func inPlot(_ place: CGFloat, _ length: CGFloat) -> CGFloat { min(max(place, 0), max(length - 0.01, 0)) }
    public func selectXValue(at xPosition: CGFloat) { settings?.xAxis.select?.value?(datum(atX: inPlot(xPosition, plotSize.width))) }
    public func selectYValue(at yPosition: CGFloat) { settings?.yAxis.select?.value?(datum(atY: inPlot(yPosition, plotSize.height))) }
    public func selectXRange(from: CGFloat, to: CGFloat) {
        guard let a = datum(atX: inPlot(from, plotSize.width)), let b = datum(atX: inPlot(to, plotSize.width)) else { return }
        settings?.xAxis.select?.range?((a, b))
    }
    public func selectYRange(from: CGFloat, to: CGFloat) {
        guard let a = datum(atY: inPlot(from, plotSize.height)), let b = datum(atY: inPlot(to, plotSize.height)) else { return }
        settings?.yAxis.select?.range?((a, b))
    }
    public func selectAngleValue(at angle: Angle) { settings?.selectAngle?(datum(atAngle: angle)) }
}
