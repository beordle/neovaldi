import Foundation

public struct Divider: View {
    nonisolated public init() {}
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { LeafNode(view, context) { DividerItem($0) } }
}
/// A thin line across the stack it is in: upright between things side by side. Level anywhere else.
@MainActor final class DividerItem: LayoutItem {
    private var isUpright = false
    private unowned let node: LeafNode<Divider>
    init(_ node: LeafNode<Divider>) {
        self.node = node
        super.init(node.graph)
    }
    override func join(stackAlong axis: Axis?) { isUpright = axis == .horizontal }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        let line = node.environment.pixelLength
        return isUpright ? CGSize(width: line, height: proposal.height ?? 10) : CGSize(width: proposal.width ?? 10, height: line)
    }
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        pass.add(elementID("line"), "view", frame, ["background": .string(Color.separator.resolved(in: node.environment).css)])
    }
}
