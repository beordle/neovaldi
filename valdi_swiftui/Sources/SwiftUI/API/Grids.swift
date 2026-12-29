import Foundation

public struct GridItem: Sendable {
    public enum Size: Sendable { case fixed(CGFloat), flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity), adaptive(minimum: CGFloat, maximum: CGFloat = .infinity) }
    public var size: Size
    public var spacing: CGFloat?
    public var alignment: Alignment?
    public init(_ size: Size = .flexible(), spacing: CGFloat? = nil, alignment: Alignment? = nil) {
        self.size = size
        self.spacing = spacing
        self.alignment = alignment
    }

    /// The columns in a width: each gets an equal share of what is left, within what it can take.
    static func columns(_ items: [GridItem], in width: CGFloat) -> [(x: CGFloat, width: CGFloat, alignment: Alignment)] {
        func gap(_ item: GridItem) -> CGFloat { item.spacing ?? 8 }
        var left = width - items.dropLast().reduce(0) { $0 + gap($1) }, waiting = items.count
        var columns: [(x: CGFloat, width: CGFloat, alignment: Alignment)] = [], x: CGFloat = 0
        for case .fixed(let fixed) in items.map(\.size) {
            left -= fixed
            waiting -= 1
        }
        for item in items {
            let alignment = item.alignment ?? .center
            let share = max(left / CGFloat(max(waiting, 1)), 0)
            switch item.size {
            case .fixed(let fixed):
                columns.append((x, fixed, alignment))
                x += fixed + gap(item)
                continue
            case .flexible(let least, let most):
                let width = min(max(share, least), most)
                columns.append((x, width, alignment))
                left -= width
                x += width + gap(item)
            case .adaptive(let least, let most):
                // As many of the least width as fit, made as wide as there is room.
                let step = least + gap(item), fitting = step > 0 ? (share + gap(item)) / step : 1
                // None is narrower than a point: a least width of 0 would have room for any number.
                let count = max(Int(min(fitting, share)), 1)
                let width = min(max((share - CGFloat(count - 1) * gap(item)) / CGFloat(count), least), most)
                for _ in 0..<count {
                    columns.append((x, width, alignment))
                    x += width + gap(item)
                }
                left -= share
            }
            waiting -= 1
        }
        return columns
    }
}
