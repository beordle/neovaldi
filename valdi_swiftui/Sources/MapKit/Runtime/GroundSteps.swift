import CoreLocation
import SwiftUI

/// Lines and areas of one color are drawn by the page together with the ground, under the names of streets and places where the app wants them there.
/// What has more than a color is drawn over it all.
@MainActor enum GroundSteps {
    /// What is drawn of an outline: its inside, and its edge or the line.
    static func paints(_ outline: MapOutline, _ look: MapLook) -> (fill: AnyShapeStyle?, stroke: (paint: AnyShapeStyle, style: StrokeStyle)?) {
        let tint = AnyShapeStyle(look.tint ?? AnyShapeStyle(TintShapeStyle())), hasStroke = look.strokePaint != nil || look.stroke != nil
        let stroke = (paint: look.strokePaint ?? look.foreground ?? tint, style: known(look.stroke ?? StrokeStyle(lineWidth: 1)))
        if outline.isArea { return (look.foreground ?? (hasStroke ? nil : tint), hasStroke ? stroke : nil) }
        return (nil, (stroke.paint, known(look.stroke ?? StrokeStyle(lineWidth: 3))))
    }
    /// Without what is no number, or no length.
    private static func known(_ style: StrokeStyle) -> StrokeStyle {
        let dash = style.dash.allSatisfy { $0.isFinite && $0 >= 0 } && style.dash.contains { $0 > 0 } ? style.dash : []
        return StrokeStyle(lineWidth: style.lineWidth.isFinite ? max(style.lineWidth, 0) : 0, lineCap: style.lineCap, lineJoin: style.lineJoin, miterLimit: style.miterLimit.isFinite ? style.miterLimit : 10, dash: dash, dashPhase: style.dashPhase.isFinite ? style.dashPhase : 0)
    }
    /// Nil where the page cannot draw it: then nothing of the outline is drawn by the page, so that it stays in one piece.
    static func colors(_ outline: MapOutline, _ look: MapLook, _ environment: EnvironmentValues) -> (fill: [Double]?, stroke: [Double]?)? {
        let paints = paints(outline, look)
        var (fill, stroke): ([Double]?, [Double]?) = (nil, nil)
        if let paint = paints.fill {
            guard let color = paint._resolve(in: environment).onlyColor, color.allSatisfy(\.isFinite) else { return nil }
            fill = color
        }
        if let paint = paints.stroke {
            // The page's lines begin their dashes at the start.
            guard paint.style.dashPhase == 0, let color = paint.paint._resolve(in: environment).onlyColor, color.allSatisfy(\.isFinite) else { return nil }
            stroke = color
        }
        return (fill, stroke)
    }
    static func steps(_ items: [MapItem], _ environment: EnvironmentValues) -> [[String: Any]] {
        var steps: [(key: String, step: [String: Any], shapes: [[String: Any]])] = []
        func add(_ key: String, _ step: [String: Any], _ shape: [String: Any]) {
            // One after the other they lie over each other in the order of the app; what is drawn the same way is one step.
            if steps.last?.key == key { steps[steps.count - 1].shapes.append(shape) } else { steps.append((key, step, [shape])) }
        }
        for item in items {
            guard case .shape(let outline) = item.content, let colors = colors(outline, item.look, environment) else { continue }
            let above = item.look.level == .aboveLabels ? "names" : "roads"
            func places(_ path: [MKMapPoint], closes: Bool) -> [[Double]] {
                (closes ? path + path.prefix(1) : path).map { point in
                    let world = (point.x / World.width).rounded(.down), place = MKMapPoint(x: point.x - world * World.width, y: point.y).coordinate
                    return [place.longitude + world * 360, place.latitude]
                }
            }
            if let fill = colors.fill, case .areas(let areas) = outline {
                for area in areas where area.first.map({ $0.count > 2 }) == true { add("fill \(above)", ["above": above], ["color": fill, "points": area.map { places($0, closes: true) }]) }
            }
            if let stroke = colors.stroke, let style = paints(outline, item.look).stroke?.style {
                let cap = switch style.lineCap { case .round: "round"; case .square: "square"; default: "butt" }, join = switch style.lineJoin { case .round: "round"; case .bevel: "bevel"; default: "miter" }
                // Dashes count in widths of the line.
                let dash = style.dash.map { Double($0 / max(style.lineWidth, 0.01)) }
                var layout: [String: Any] = ["cap": cap, "join": join, "miter": Double(style.miterLimit), "dash": dash.count % 2 == 0 ? dash : dash + dash]
                // The page has one width for all lines with the same dashes.
                if !dash.isEmpty { layout["width"] = Double(style.lineWidth) }
                add("\(above) \(layout.sorted { $0.key < $1.key })", ["above": above, "line": layout],
                    ["color": stroke, "width": Double(style.lineWidth), "points": outline.paths.filter { $0.count > 1 }.map { places($0, closes: outline.isArea) }])
            }
        }
        return steps.map { step in
            if var line = step.step["line"] as? [String: Any] {
                line["shapes"] = step.shapes
                return ["above": step.step["above"]!, "line": line]
            }
            return ["above": step.step["above"]!, "fill": ["shapes": step.shapes]]
        }
    }
}
