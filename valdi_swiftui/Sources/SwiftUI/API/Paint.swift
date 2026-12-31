import Foundation

/// What a style comes to in an environment.
enum Paint: Equatable {
    case color(Color.RGBA)
    case gradient(GradientPaint)
    case glass(GlassPaint)
    case picture(PicturePaint)

    /// One color for what can take no more.
    var color: Color.RGBA {
        switch self {
        case .color(let color): color
        case .gradient(let gradient): gradient.stops.first?.color ?? .clear
        case .glass(let glass): glass.tint
        case .picture(let picture): picture.color
        }
    }
    /// The color, or a gradient that runs as this one does as nearly as the engine can along the sides or the diagonal of an element.
    var css: String {
        guard case .gradient(let gradient) = self else { return color.css }
        return gradient.placed(in: CGSize(width: 100, height: 100), around: CGRect(x: 0, y: 0, width: 100, height: 100)).css
    }
    func opacity(_ opacity: Double) -> Paint {
        switch self {
        case .color(let color): return .color(color.opacity(opacity))
        case .gradient(var gradient):
            for index in gradient.stops.indices { gradient.stops[index].color = gradient.stops[index].color.opacity(opacity) }
            return .gradient(gradient)
        case .glass(var glass):
            glass.opacity *= opacity
            return .glass(glass)
        case .picture(var picture):
            picture.opacity *= opacity
            return .picture(picture)
        }
    }
    /// Laid out in this rectangle, wherever it is drawn.
    func within(_ bounds: CGRect) -> Paint {
        switch self {
        case .gradient(var gradient):
            gradient.bounds = gradient.bounds ?? bounds
            return .gradient(gradient)
        case .picture(var picture):
            picture.bounds = picture.bounds ?? bounds
            return .picture(picture)
        case .color, .glass: return self
        }
    }
    /// The same where it is laid out in something else, or was moved with it.
    func offset(_ offset: CGSize) -> Paint {
        switch self {
        case .gradient(var gradient):
            gradient.bounds = gradient.bounds?.offsetBy(dx: offset.width, dy: offset.height)
            return .gradient(gradient)
        case .picture(var picture):
            picture.bounds = picture.bounds?.offsetBy(dx: offset.width, dy: offset.height)
            return .picture(picture)
        case .color, .glass: return self
        }
    }
}

struct GradientPaint: Equatable {
    struct Stop: Equatable {
        var color: Color.RGBA
        var location: CGFloat
    }
    enum Kind: Equatable {
        case linear(UnitPoint, UnitPoint)
        /// Its radii in points, and as parts of the sides of what it is laid out in.
        case radial(UnitPoint, CGFloat, CGFloat), elliptical(UnitPoint, CGFloat, CGFloat)
        /// Around a point, clockwise from the right, where what it is laid out in is stretched to a square.
        case angular(UnitPoint, Angle, Angle)
    }
    /// In what numbers the engine mixes two colors. Each counts by its opacity: next to clear a color only fades.
    enum Mixing: Equatable {
        /// Those that a display is sent, those that the eye goes by, and those of light.
        case encoded, perceptual, light
        var css: String {
            switch self {
            case .encoded: ""
            case .perceptual: "in oklab"
            case .light: "in srgb-linear"
            }
        }
        /// As the engine does it, where a color is needed here.
        func mix(_ a: Color.RGBA, _ b: Color.RGBA, by part: Double) -> Color.RGBA {
            let first = a.opacity * (1 - part), second = b.opacity * part, opacity = first + second
            guard opacity > 0 else { return part < 0.5 ? a : b }
            let mixed = (values(a) * first + values(b) * second) / opacity
            switch self {
            case .encoded:
                let color = _DisplayP3.toSRGB(mixed)
                return Color.RGBA(red: color.x, green: color.y, blue: color.z, opacity: opacity)
            case .perceptual: return Oklab(values: mixed).color(opacity: opacity)
            case .light: return Color.RGBA(red: _DisplayP3.encoded(mixed.x), green: _DisplayP3.encoded(mixed.y), blue: _DisplayP3.encoded(mixed.z), opacity: opacity)
            }
        }
        private func values(_ color: Color.RGBA) -> SIMD3<Double> {
            switch self {
            case .encoded: _DisplayP3.fromSRGB(SIMD3(color.red, color.green, color.blue))
            case .perceptual: Oklab(color).values
            case .light: SIMD3(_DisplayP3.light(color.red), _DisplayP3.light(color.green), _DisplayP3.light(color.blue))
            }
        }
    }
    var stops: [Stop]
    var kind: Kind
    var mixing = Mixing.perceptual
    var bounds: CGRect?

    /// The color there.
    func color(at location: CGFloat) -> Color.RGBA {
        guard let next = stops.firstIndex(where: { $0.location > location }) else { return stops.last?.color ?? .clear }
        guard next > 0 else { return stops[0].color }
        let a = stops[next - 1], b = stops[next]
        return mixing.mix(a.color, b.color, by: Double((location - a.location) / (b.location - a.location)))
    }
    /// What lies between two of its places, from side to side.
    func part(from start: CGFloat, to end: CGFloat) -> GradientPaint {
        let length = max(end - start, 0.0001)
        return GradientPaint(stops: moved(-start / length, 1 / length), kind: .linear(.leading, .trailing), mixing: mixing)
    }

    /// The engine lays a gradient out along the sides or the diagonal of an element, or around its middle. So one that is to begin,
    /// end or turn elsewhere gets an element that lies accordingly: `path`, a part of what has `size`, is drawn in it.
    func placed(in size: CGSize, around path: CGRect) -> (frame: CGRect, css: String) {
        let box = bounds ?? CGRect(origin: .zero, size: size), whole = CGRect(origin: .zero, size: size)
        func point(_ unit: UnitPoint) -> CGPoint { CGPoint(x: box.minX + unit.x * box.width, y: box.minY + unit.y * box.height) }
        /// How far the farthest corner of the path is from a point, to each side.
        func reach(_ p: CGPoint) -> CGSize { CGSize(width: max(abs(path.minX - p.x), abs(path.maxX - p.x)), height: max(abs(path.minY - p.y), abs(path.maxY - p.y))) }
        func around(_ p: CGPoint, _ width: CGFloat, _ height: CGFloat) -> CGRect { CGRect(x: p.x - width, y: p.y - height, width: 2 * width, height: 2 * height) }

        switch kind {
        case .linear(let from, let to):
            let a = point(from), b = point(to), dx = b.x - a.x, dy = b.y - a.y, longer = max(abs(dx), abs(dy))
            guard longer > 0 else { return (whole, css("linear", "0.0deg", stops.last.map { [$0] } ?? [])) }
            // So nearly along a side that no one sees the difference.
            if min(abs(dx), abs(dy)) < longer * 0.004 {
                let isVertical = abs(dy) > abs(dx), start = isVertical ? a.y : a.x, end = isVertical ? b.y : b.x
                let low = min(start, end, isVertical ? path.minY : path.minX), high = max(start, end, isVertical ? path.maxY : path.maxX)
                let frame = isVertical ? CGRect(x: path.minX, y: low, width: path.width, height: high - low) : CGRect(x: low, y: path.minY, width: high - low, height: path.height)
                let turn = isVertical ? (end > start ? 0 : 180) : (end > start ? 270 : 90)
                return (frame, css("linear", "\(Double(turn))deg", moved((start < end ? start - low : high - start) / (high - low), abs(end - start) / (high - low))))
            }
            let middle = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), far = reach(middle)
            let scale = max(1, 2 * far.width / abs(dx), 2 * far.height / abs(dy)), turn = dx < 0 ? (dy > 0 ? 45 : 135) : (dy < 0 ? 225 : 315)
            return (around(middle, abs(dx) * scale / 2, abs(dy) * scale / 2), css("linear", "\(Double(turn))deg", moved((1 - 1 / scale) / 2, 1 / scale)))
        case .radial(let center, let start, let end):
            let middle = point(center), far = reach(middle), radius = max(hypot(far.width, far.height), start, end, 1)
            return (around(middle, radius, radius), css("radial", "", moved(start / radius, (end - start) / radius)))
        case .elliptical(let center, let start, let end):
            let middle = point(center), far = reach(middle)
            guard box.width > 0, box.height > 0 else { return (whole, css("radial", "", stops)) }
            let part = max(hypot(far.width / box.width, far.height / box.height), start, end, 0.001), width = part * box.width, height = part * box.height
            // The engine takes half of the shorter side and stretches that along x, by as much as the element is wider than it is high.
            let frame = width >= height ? around(middle, width, height) : around(middle, height, height * height / width)
            return (frame, css("radial", "", moved(start / part, (end - start) / part)))
        case .angular(let center, let start, let end):
            guard box.width > 0, box.height > 0 else { return (whole, css("conic", "", stops)) }
            let middle = point(center), far = reach(middle), sweep = (end.radians - start.radians) / (2 * .pi), part = min(abs(sweep), 1)
            var stops = stops.map { Stop(color: $0.color, location: $0.location * CGFloat(part)) }
            // What a part of a turn leaves free takes the nearer end's color.
            if part < 1, let first = stops.first, let last = stops.last {
                let free = CGFloat(part + 1) / 2
                stops += [Stop(color: last.color, location: free), Stop(color: first.color, location: free)]
            }
            if sweep < 0 { stops = stops.reversed().map { Stop(color: $0.color, location: 1 - $0.location) } }
            let turn = ((start.degrees + 90).truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
            // The engine stretches the angles with the element, which is as much wider than it is high as the box is.
            let isWhole = abs(box.minX) < 0.01 && abs(box.minY) < 0.01 && abs(box.width - size.width) < 0.01 && abs(box.height - size.height) < 0.01
            let isCentered = isWhole && abs(center.x - 0.5) < 0.0001 && abs(center.y - 0.5) < 0.0001 && whole.contains(path), half = max(far.width / box.width, far.height / box.height)
            return (isCentered ? whole : around(middle, half * box.width, half * box.height), css("conic", "ellipse from \(turn)deg", stops))
        }
    }
    /// The colors when all of it begins there and is so long, of what the engine lays out.
    private func moved(_ start: CGFloat, _ length: CGFloat) -> [Stop] {
        let all = stops.map { Stop(color: $0.color, location: start + $0.location * length) }
        return length < 0 ? all.reversed() : all
    }
    private func css(_ kind: String, _ shape: String, _ all: [Stop]) -> String {
        var laid = self, last = -CGFloat.infinity
        laid.stops = all.map { stop in
            // One that is before the one before it is where that is.
            last = max(stop.location, last)
            return Stop(color: stop.color, location: last)
        }
        var shown = laid.stops.filter { $0.location >= 0 && $0.location <= 1 }
        // What lies beside the element counts only for the color at its side.
        if let first = laid.stops.first, first.location < 0 { shown.insert(Stop(color: laid.color(at: 0), location: 0), at: 0) }
        if let end = laid.stops.last, end.location > 1 { shown.append(Stop(color: laid.color(at: 1), location: 1)) }
        if shown.isEmpty { shown = [Stop(color: .clear, location: 0)] }
        // A gradient of one color is none for the engine.
        if shown.count == 1 { shown.append(Stop(color: shown[0].color, location: 1)) }
        let way = [shape, mixing.css].filter { !$0.isEmpty }.joined(separator: " "), list = shown.map { "\($0.color.css) \(Double($0.location) * 100)%" }
        return "\(kind)-gradient(\((way.isEmpty ? list : [way] + list).joined(separator: ", ")))"
    }
}

/// Pictures side by side, or one as large as what it is laid out in.
struct PicturePaint: Equatable {
    var picture: CGImage
    /// How large one is, in points; nil for as large as what it is laid out in.
    var size: CGSize?
    var orientation = Image.Orientation.up
    /// What part of the picture is shown, of its sides as it is seen.
    var part = CGRect(x: 0, y: 0, width: 1, height: 1)
    /// For what can take no picture.
    var color: Color.RGBA
    var opacity = 1.0
    var bounds: CGRect?
    var smoothing = CGImage._Smoothing.medium
    /// What the renderer has it under, if it was given it already.
    var number: UInt32?
    static func == (a: PicturePaint, b: PicturePaint) -> Bool {
        a.picture === b.picture && a.size == b.size && a.orientation == b.orientation && a.part == b.part && a.color == b.color && a.opacity == b.opacity && a.bounds == b.bounds && a.smoothing == b.smoothing && a.number == b.number
    }
}

public struct ShadowStyle: Equatable, Sendable {
    let color: Color
    let radius, x, y: CGFloat
    let isInner: Bool
    /// Beneath what is drawn.
    public static func drop(color: Color = .init(.sRGBLinear, white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> ShadowStyle {
        ShadowStyle(color: color, radius: radius, x: x, y: y, isInner: false)
    }
    /// Onto what is drawn, from its edge, as if that were a hole.
    public static func inner(color: Color = .init(.sRGBLinear, white: 0, opacity: 0.55), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> ShadowStyle {
        ShadowStyle(color: color, radius: radius, x: x, y: y, isInner: true)
    }
}

/// A shadow of a style, as it is in an environment.
struct CastShadow: Equatable {
    let shadow: ShadowStyle
    var color: Color.RGBA
    /// What casts it, where that is not as opaque everywhere. A single color is counted in that of the shadow.
    var caster: Paint?
    init(_ shadow: ShadowStyle, _ color: Color.RGBA, of paint: Paint) {
        (self.shadow, self.color) = (shadow, color)
        guard !shadow.isInner else { return }
        switch paint {
        case .color(let cast): self.color = color.opacity(cast.opacity)
        case .gradient(let gradient): if gradient.stops.contains(where: { $0.color.opacity < 1 }) { caster = paint }
        case .picture: caster = paint
        case .glass: break
        }
    }
    /// For the engine, where it draws it by itself.
    var css: Shadow { Shadow(x: shadow.x, y: shadow.y, radius: shadow.radius, color: color.css) }
}

public struct _ResolvedStyle: Equatable, @unchecked Sendable {
    var paint: Paint
    /// The last is the nearest to what is drawn.
    var shadows: [CastShadow] = []
    var blend = BlendMode.normal

    var css: String { paint.css }
    func opacity(_ opacity: Double) -> _ResolvedStyle {
        var style = self
        style.paint = paint.opacity(opacity)
        for index in shadows.indices { style.shadows[index].color = shadows[index].color.opacity(opacity) }
        return style
    }
    /// Lays the paint out elsewhere, and what casts its shadows with it.
    mutating func lay(_ change: (Paint) -> Paint) {
        paint = change(paint)
        for index in shadows.indices { shadows[index].caster = shadows[index].caster.map(change) }
    }
}

/// The colors of a style that is not laid on by the engine, but point by point on something else: a shape in space, say.
public struct _SampledStyle {
    private let paint: Paint, size: CGSize
    /// Laid out in this size.
    public init(_ style: any ShapeStyle, in environment: EnvironmentValues, size: CGSize) { (paint, self.size) = (style._resolve(in: environment).paint, size) }
    /// Whether it is the same everywhere.
    public var isPlain: Bool { if case .gradient(let gradient) = paint { gradient.stops.count < 2 } else { true } }
    /// Red, green, blue and opacity in sRGB, as they are encoded.
    public subscript(point: CGPoint) -> SIMD4<Double> {
        let color = if case .gradient(let gradient) = paint { gradient.color(at: point, in: gradient.bounds ?? CGRect(origin: .zero, size: size)) } else { paint.color }
        return SIMD4(color.red, color.green, color.blue, color.opacity)
    }
}
extension GradientPaint {
    /// What it is at one point, laid out in this box.
    func color(at point: CGPoint, in box: CGRect) -> Color.RGBA {
        func place(_ unit: UnitPoint) -> CGPoint { CGPoint(x: box.minX + unit.x * box.width, y: box.minY + unit.y * box.height) }
        /// From one distance to another; one behind the other where they are the same.
        func part(_ at: CGFloat, _ start: CGFloat, _ end: CGFloat) -> CGFloat { start == end ? (at < start ? 0 : 1) : (at - start) / (end - start) }
        let location: CGFloat
        switch kind {
        case .linear(let from, let to):
            let a = place(from), b = place(to), way = CGPoint(x: b.x - a.x, y: b.y - a.y), long = way.x * way.x + way.y * way.y
            location = long > 0 ? ((point.x - a.x) * way.x + (point.y - a.y) * way.y) / long : 1
        case .radial(let center, let start, let end):
            let middle = place(center)
            location = part(hypot(point.x - middle.x, point.y - middle.y), start, end)
        case .elliptical(let center, let start, let end):
            let middle = place(center)
            location = part(box.width > 0 && box.height > 0 ? hypot((point.x - middle.x) / box.width, (point.y - middle.y) / box.height) : 0, start, end)
        case .angular(let center, let start, let end):
            let middle = place(center), turn = 2 * Double.pi, sweep = end.radians - start.radians
            var angle = (Double(atan2(point.y - middle.y, point.x - middle.x)) - start.radians).truncatingRemainder(dividingBy: turn)
            if sweep >= 0, angle < 0 { angle += turn } else if sweep < 0, angle > 0 { angle -= turn }
            // What a part of a turn leaves free takes the nearer end's color.
            let isFree = abs(angle) > abs(sweep)
            location = isFree ? (abs(angle) > (abs(sweep) + turn) / 2 ? 0 : 1) : sweep == 0 ? 1 : CGFloat(angle / sweep)
        }
        guard let first = stops.first, let last = stops.last else { return .clear }
        guard location >= first.location else { return first.color }
        guard let next = stops.firstIndex(where: { $0.location > location }), next > 0 else { return last.color }
        let a = stops[next - 1], b = stops[next]
        return a.color.mixed(with: b.color, by: Double((location - a.location) / (b.location - a.location)))
    }
}
