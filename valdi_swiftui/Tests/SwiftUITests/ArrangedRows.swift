import SwiftUI

private struct Places: PreferenceKey {
    static let defaultValue: [Int: Anchor<CGRect>] = [:]
    static func reduce(value: inout [Int: Anchor<CGRect>], nextValue: () -> [Int: Anchor<CGRect>]) { value.merge(nextValue()) { $1 } }
}
private struct IsMarked: ContainerValueKey { static let defaultValue = false }
extension ContainerValues { fileprivate var isMarked: Bool { get { self[IsMarked.self] } set { self[IsMarked.self] = newValue } } }

/// The rows of the model in every container that has a say in how, for `RebuildTests`.
struct ArrangedRows: View {
    let model: RebuildTests.Model
    @State private var width: CGFloat = 0
    @ScaledMetric private var side = 10.0

    var body: some View {
        let layout = model.isWide ? AnyLayout(HStackLayout(spacing: model.spacing)) : AnyLayout(VStackLayout(alignment: .trailing, spacing: 0))
        layout { ForEach(model.rows) { row in Text(verbatim: row.name).lineLimit(1).anchorPreference(key: Places.self, value: .bounds) { [row.id: $0] } } }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .overlayPreferenceValue(Places.self) { places in
                GeometryReader { proxy in
                    if let first = model.rows.first, let place = places[first.id] {
                        Color.green.opacity(0.3).frame(width: proxy[place].width, height: 2).offset(x: proxy[place].minX, y: proxy[place].maxY)
                    }
                }
            }
        Text(verbatim: "\(Int(width)) wide")
        Grid(alignment: model.isWide ? .topLeading : .center, horizontalSpacing: model.spacing, verticalSpacing: 1) {
            ForEach(model.rows) { row in
                GridRow { Text(verbatim: row.name).lineLimit(1).gridColumnAlignment(.trailing); Color.red.frame(width: side, height: side).gridCellColumns(row.isOn ? 2 : 1) }
                if row.level > 0.5 { Divider().gridCellUnsizedAxes(.horizontal) }
            }
        }
        ViewThatFits(in: .horizontal) { Text(verbatim: model.title + model.title).lineLimit(1); Text(verbatim: "short") }
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0, pinnedViews: model.isOpen ? .sectionHeaders : []) {
                Section { ForEach(model.rows) { row in Color.blue.frame(width: 30, height: row.isOn ? 8 : 4) } } header: { Color.orange.frame(width: 5, height: 8) }
            }
        }.frame(height: 10).safeAreaInset(edge: .leading, spacing: 0) { Color.purple.frame(width: 6) }.contentMargins(.leading, model.spacing)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 60))], spacing: 2) { ForEach(model.rows) { Text(verbatim: $0.name).lineLimit(1).id($0.id) } }
        Group(subviews: ForEach(model.rows) { row in Text(verbatim: row.name).lineLimit(1).containerValue(\.isMarked, row.isOn) }) { views in
            ForEach(views) { $0.background($0.containerValues.isMarked ? Color.red : .blue) }
            if let first = views.first, model.isOpen { first }
        }
    }
}
