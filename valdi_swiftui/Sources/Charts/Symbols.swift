import SwiftUI

/// A shape that marks points.
public protocol ChartSymbolShape: Shape {
    /// The box in which the shape looks as large as a square with sides of 1.
    var perceptualUnitRect: CGRect { get }
}
public struct BasicChartSymbolShape: ChartSymbolShape {
    enum Figure: Hashable, Sendable { case circle, square, triangle, diamond, pentagon, plus, cross, asterisk }
    let figure: Figure
    public var perceptualUnitRect: CGRect {
        let side: CGFloat = switch figure {
        case .circle: 1.128
        case .square: 1
        case .triangle: 1.4
        case .diamond: 1.35
        case .pentagon: 1.25
        case .plus, .cross: 1.3
        case .asterisk: 1.35
        }
        return CGRect(x: -side / 2, y: -side / 2, width: side, height: side)
    }
    public func path(in rect: CGRect) -> Path {
        func corners(_ count: Int, turn: CGFloat = 0) -> [CGPoint] {
            (0..<count).map { index in
                let angle = (CGFloat(index) / CGFloat(count) + turn) * 2 * .pi
                return CGPoint(x: rect.midX + rect.width / 2 * sin(angle), y: rect.midY - rect.height / 2 * cos(angle))
            }
        }
        /// Beams from the middle, as thick as a part of the box.
        func beams(_ count: Int, turn: CGFloat, _ thickness: CGFloat) -> Path {
            Path { path in
                for beam in 0..<count {
                    let angle = (CGFloat(beam) / CGFloat(count) / 2 + turn) * 2 * .pi, half = thickness / 2
                    let along = CGPoint(x: sin(angle), y: -cos(angle)), aside = CGPoint(x: cos(angle) * half, y: sin(angle) * half)
                    path.addLines([(1.0, 1.0), (1, -1), (-1, -1), (-1, 1)].map { (end: CGFloat, side: CGFloat) in
                        CGPoint(x: rect.midX + rect.width * (along.x * end / 2 + aside.x * side), y: rect.midY + rect.height * (along.y * end / 2 + aside.y * side))
                    })
                    path.closeSubpath()
                }
            }
        }
        func polygon(_ points: [CGPoint]) -> Path { Path { $0.addLines(points); $0.closeSubpath() } }
        switch figure {
        case .circle: return Path(ellipseIn: rect)
        case .square: return Path(rect)
        case .triangle: return polygon([CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.07), CGPoint(x: rect.maxX, y: rect.maxY - rect.height * 0.07), CGPoint(x: rect.minX, y: rect.maxY - rect.height * 0.07)])
        case .diamond: return polygon(corners(4))
        case .pentagon: return polygon(corners(5))
        case .plus: return beams(2, turn: 0, 0.3)
        case .cross: return beams(2, turn: 0.125, 0.3)
        case .asterisk: return beams(3, turn: 0, 0.24)
        }
    }
    /// Only its outline, within it.
    public func strokeBorder(lineWidth: CGFloat = 1) -> some ChartSymbolShape { OutlinedSymbol(symbol: self, style: StrokeStyle(lineWidth: lineWidth)) }
}
/// The same as `.circle`, as a shape that views have too.
extension Circle: ChartSymbolShape { public var perceptualUnitRect: CGRect { BasicChartSymbolShape.circle.perceptualUnitRect } }
/// A symbol of which not all is filled: a line does not go on within it.
protocol HollowSymbol: ChartSymbolShape { var whole: any ChartSymbolShape { get } }
struct OutlinedSymbol<Symbol: ChartSymbolShape>: HollowSymbol {
    let symbol: Symbol
    let style: StrokeStyle
    var whole: any ChartSymbolShape { symbol }
    var perceptualUnitRect: CGRect { symbol.perceptualUnitRect }
    func path(in rect: CGRect) -> Path { symbol.path(in: rect.insetBy(dx: min(style.lineWidth, rect.width) / 2, dy: min(style.lineWidth, rect.height) / 2)).strokedPath(style) }
}
extension ChartSymbolShape {
    /// The symbol itself, where an app has wrapped it up.
    var bare: any ChartSymbolShape { (self as? AnyChartSymbolShape)?.symbol ?? self }
    public func strokeBorder(style: StrokeStyle) -> some ChartSymbolShape { OutlinedSymbol(symbol: self, style: style) }
    @_disfavoredOverload public func strokeBorder(lineWidth: CGFloat = 1) -> some ChartSymbolShape { strokeBorder(style: StrokeStyle(lineWidth: lineWidth)) }
    /// The box around a point in which it looks as large as an area.
    func box(_ area: CGFloat, around point: CGPoint) -> CGRect {
        let unit = perceptualUnitRect, side = max(area, 0).squareRoot()
        return CGRect(x: point.x + unit.minX * side, y: point.y + unit.minY * side, width: unit.width * side, height: unit.height * side)
    }
}
extension ChartSymbolShape where Self == BasicChartSymbolShape {
    public static var circle: BasicChartSymbolShape { Self(figure: .circle) }
    public static var square: BasicChartSymbolShape { Self(figure: .square) }
    public static var triangle: BasicChartSymbolShape { Self(figure: .triangle) }
    public static var diamond: BasicChartSymbolShape { Self(figure: .diamond) }
    public static var pentagon: BasicChartSymbolShape { Self(figure: .pentagon) }
    public static var plus: BasicChartSymbolShape { Self(figure: .plus) }
    public static var cross: BasicChartSymbolShape { Self(figure: .cross) }
    public static var asterisk: BasicChartSymbolShape { Self(figure: .asterisk) }
}
public struct AnyChartSymbolShape: ChartSymbolShape {
    let symbol: any ChartSymbolShape
    public init(_ content: any ChartSymbolShape) { symbol = (content as? AnyChartSymbolShape)?.symbol ?? content }
    public var perceptualUnitRect: CGRect { symbol.perceptualUnitRect }
    public func path(in rect: CGRect) -> Path { symbol.path(in: rect) }
}
