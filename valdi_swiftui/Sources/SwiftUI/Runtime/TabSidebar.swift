import Foundation

/// What a tab view knows of its sidebar, where the window is wide enough for one.
struct TabSidebarEdge {
    let isShown, isEditing: Bool
    let settings: TabSidebarSettings
    /// What the user has changed so far.
    let customization: TabViewCustomization?
    let show: (Bool) -> Void, edit: (Bool) -> Void
}

/// The tabs in the order and with those left out that the app and the user ask for.
@MainActor struct TabArrangement {
    @MainActor struct Tab: @MainActor Identifiable {
        let id: AnyHashable
        let traits: TabTraits
        var entry: _TabEntry { traits.entry }
        /// Those of the section count where the tab says nothing itself.
        var settings: TabSettings { entry.settings.over(entry.section?.settings ?? TabSettings()) }
        var name: String { entry.name ?? traits.name ?? "" }
    }
    @MainActor struct Group: @MainActor Identifiable {
        let id: AnyHashable
        let section: _TabSection?
        var tabs: [Tab]
    }
    /// Those of a section together, and those between two sections.
    private(set) var groups: [Group] = []
    let customization: TabViewCustomization

    init(_ tabs: [Tab], _ customization: TabViewCustomization?) {
        self.customization = customization ?? TabViewCustomization()
        for tab in tabs where !tab.entry.isHidden {
            let section = tab.entry.section, id = section.map { AnyHashable([AnyHashable("section"), $0.id]) } ?? AnyHashable([AnyHashable("tabs"), AnyHashable(groups.count)])
            if groups.last.map({ $0.section?.path == section?.path && ($0.section == nil) == (section == nil) }) != true { groups.append(Group(id: id, section: section, tabs: [])) }
            if tab.entry.isThere { groups[groups.count - 1].tabs.append(tab) }
        }
        groups = arranged(groups, by: self.customization.sectionOrder) { $0.section?.settings.id }
        for index in groups.indices { if let id = groups[index].section?.settings.id { groups[index].tabs = arranged(groups[index].tabs, by: self.customization.tabOrders[id] ?? []) { $0.settings.id } } }
    }
    func isInSidebar(_ tab: Tab) -> Bool { tab.settings.id.flatMap { customization.isInSidebar[$0] } ?? (tab.settings.inSidebar != .hidden) }
    /// What is hidden in the sidebar is in the bar neither.
    func isInBar(_ tab: Tab) -> Bool {
        tab.settings.placement != .sidebarOnly && isInSidebar(tab) && (tab.settings.id.flatMap { customization.isInBar[$0] } ?? (tab.settings.inBar != .hidden))
    }
    private func isPinned(_ tab: Tab) -> Bool { tab.settings.placement == .pinned || tab.settings.placement ?? .automatic == .automatic && tab.traits.isSearch }
    /// Those in the bar, the pinned ones at its end.
    var bar: [Tab] {
        let tabs = arranged(groups.flatMap(\.tabs).filter(isInBar), by: customization.barOrder) { $0.settings.id }
        return tabs.filter { !isPinned($0) } + tabs.filter(isPinned)
    }
    var canChange: Bool { groups.contains { group in group.section?.settings.behavior(inSidebar: true).canMove == true || group.tabs.contains { $0.settings.behavior(inSidebar: true).canMove || $0.settings.behavior(inSidebar: false).canMove } } }

    // MARK: What the user changes

    /// The names in the new order, of all that can have a place in one.
    func movingTabs(in group: Group, _ from: IndexSet, _ to: Int) -> TabViewCustomization {
        guard let id = group.section?.settings.id else { return customization }
        var changed = customization, names = group.tabs.map(\.settings.id)
        names.move(fromOffsets: from, toOffset: to)
        changed.tabOrders[id] = names.compactMap { $0 }
        return changed
    }
    /// A section one place up or down among those that move.
    func movingSection(_ id: String, by step: Int) -> TabViewCustomization? {
        var names = groups.compactMap(\.section).filter { $0.settings.behavior(inSidebar: true).canMove }.compactMap(\.settings.id)
        guard let index = names.firstIndex(of: id), names.indices.contains(index + step) else { return nil }
        names.swapAt(index, index + step)
        var changed = customization
        changed.sectionOrder = names
        return changed
    }
    func showing(_ tab: Tab, inSidebar: Bool? = nil, inBar: Bool? = nil) -> TabViewCustomization {
        var changed = customization
        guard let id = tab.settings.id else { return changed }
        if let inSidebar { changed.isInSidebar[id] = inSidebar }
        if let inBar { changed.isInBar[id] = inBar }
        return changed
    }
    /// Puts a tab into the bar, before another or at the end.
    func puttingIntoBar(_ id: String, before other: String?) -> TabViewCustomization {
        var changed = customization
        guard id != other, let tab = groups.lazy.flatMap(\.tabs).first(where: { $0.settings.id == id }), tab.settings.placement != .sidebarOnly, tab.settings.behavior(inSidebar: false).canMove else { return changed }
        var names = bar.compactMap(\.settings.id).filter { $0 != id }
        names.insert(id, at: other.flatMap { names.firstIndex(of: $0) } ?? names.count)
        changed.barOrder = names
        if !isInBar(tab) { changed.isInBar[id] = true }
        return changed
    }
}

/// A tab that the user carries to another place.
struct MovedTab: Codable, Transferable {
    let id: String
    static var transferRepresentation: some TransferRepresentation { CodableRepresentation(contentType: UTType(exportedAs: "org.valdi.tab")) }
}
/// What can be done with the label of a tab while the tabs are edited.
struct TabMove {
    /// None for one that stays where it is.
    let id: String?
    let put: (MovedTab) -> Void
    @MainActor func dress(_ label: AnyView) -> AnyView {
        guard let id else { return label }
        return AnyView(label.contentShape(Rectangle()).draggable(MovedTab(id: id)).dropDestination(for: MovedTab.self) { (tabs: [MovedTab], _: DropSession) in tabs.forEach(put) })
    }
}

/// The tabs one below the other, by section, with what the app puts around them.
struct TabSidebar: View {
    let arrangement: TabArrangement
    let selected: AnyHashable?
    let select: (AnyHashable) -> Void
    let edge: TabSidebarEdge
    @State private var folded: [AnyHashable: Bool] = [:]
    @Environment(\.locale) private var locale
    private var isChinese: Bool { locale.identifier.hasPrefix("zh") }
    private func change(_ customization: TabViewCustomization?) { if let customization { withAnimation(.snappy(duration: 0.3)) { edge.settings.customization?.wrappedValue = customization } } }

    var body: some View {
        NavigationStack {
            edge.settings.toolbars.reduce(AnyView(list)) { $1($0) }
                .toolbar {
                    if edge.settings.customization != nil, arrangement.canChange {
                        ToolbarItem(placement: .topBarLeading) { Button(edge.isEditing ? (isChinese ? "完成" : "Done") : (isChinese ? "编辑" : "Edit")) { edge.edit(!edge.isEditing) } }
                    }
                }
        }
    }
    @ViewBuilder private var list: some View {
        let groups = arrangement.groups
        let list = List(selection: edge.isEditing ? nil : Binding<AnyHashable?>(get: { selected }, set: { if let value = $0 { select(value) } })) {
            if let header = edge.settings.header { header.listRowBackground(Color.clear) }
            ForEach(groups) { group in
                if let section = group.section {
                    if section.header == nil { Section { rows(group) } } else if edge.isEditing { Section { rows(group) } header: { header(section) } } else {
                        Section(isExpanded: isExpanded(section)) { rows(group) } header: { header(section) }
                    }
                } else { rows(group) }
            }
            if let footer = edge.settings.footer { footer.listRowBackground(Color.clear) }
        }
        .listStyle(.sidebar).environment(\.editMode, .constant(edge.isEditing ? .active : .inactive))
        if let bottom = edge.settings.bottomBar { list.safeAreaInset(edge: .bottom) { bottom.frame(maxWidth: .infinity) } } else { list }
    }
    private func isExpanded(_ section: _TabSection) -> Binding<Bool> {
        Binding(get: { !(folded[section.id] ?? (section.expansion == .collapsed)) }, set: { folded[section.id] = !$0 })
    }
    @ViewBuilder private func header(_ section: _TabSection) -> some View {
        let title = section.dressings.reduce(section.header.map { AnyView(anyView: $0) } ?? AnyView(EmptyView())) { $1($0, true) }
        if edge.isEditing, let id = section.settings.id, section.settings.behavior(inSidebar: true).canMove {
            Named(title) { name in
                HStack(spacing: 4) {
                    title
                    Spacer(minLength: 8)
                    mover(id, -1, "chevron.up", isChinese ? "上移“\(name ?? id)”" : "Move \(name ?? id) Up")
                    mover(id, 1, "chevron.down", isChinese ? "下移“\(name ?? id)”" : "Move \(name ?? id) Down")
                }
            }
        } else { title }
    }
    private func mover(_ id: String, _ step: Int, _ symbol: String, _ name: String) -> some View {
        let moved = arrangement.movingSection(id, by: step)
        return Button { change(moved) } label: { Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).frame(width: 30, height: 30).contentShape(Rectangle()) }
            .buttonStyle(.plain).foregroundStyle(moved == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.tint)).disabled(moved == nil).accessibilityLabel(name)
    }
    @ViewBuilder private func rows(_ group: TabArrangement.Group) -> some View {
        if edge.isEditing {
            ForEach(group.tabs) { edited($0, group).moveDisabled(group.section?.settings.id == nil || !$0.settings.behavior(inSidebar: true).canMove) }
                .onMove { change(arrangement.movingTabs(in: group, $0, $1)) }
        } else {
            ForEach(group.tabs.filter(arrangement.isInSidebar)) { row($0) }
            if let actions = group.section?.actions { actions }
        }
    }
    private func label(_ tab: TabArrangement.Tab) -> some View { AnyView(anyView: tab.entry.label).labelStyle(.titleAndIcon).lineLimit(1) }
    private func row(_ tab: TabArrangement.Tab) -> some View {
        let entry = tab.entry, view = entry.dressings.reduce(AnyView(label(tab).frame(maxWidth: .infinity, alignment: .leading))) { $1($0, true) }
        return view.badge(entry.badge.map { Text(verbatim: $0) }).modifier(TabWords(entry: entry)).accessibilityAddTraits(entry.isDisabled ? .isButton : []).disabled(entry.isDisabled).selectionDisabled(entry.isDisabled)
    }
    /// With whether it is shown here, and whether it stands in the bar as well.
    private func edited(_ tab: TabArrangement.Tab, _ group: TabArrangement.Group) -> some View {
        let isShown = arrangement.isInSidebar(tab), isInBar = arrangement.isInBar(tab), side = tab.settings.behavior(inSidebar: true), bar = tab.settings.behavior(inSidebar: false)
        return HStack(spacing: 10) {
            Button { change(arrangement.showing(tab, inSidebar: !isShown)) } label: { Image(systemName: isShown ? "checkmark.circle.fill" : "circle").font(.system(size: 20)).frame(width: 28, height: 28).contentShape(Rectangle()) }
                .buttonStyle(.plain).foregroundStyle(side.canHide ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary)).disabled(!side.canHide)
                .accessibilityLabel(isChinese ? "在边栏中显示“\(tab.name)”" : "Show \(tab.name) in Sidebar").accessibilityAddTraits(isShown ? .isSelected : [])
            label(tab).frame(maxWidth: .infinity, alignment: .leading).opacity(isShown ? 1 : 0.5)
            if tab.settings.placement != .sidebarOnly {
                Button { change(isInBar ? arrangement.showing(tab, inBar: false) : tab.settings.id.map { arrangement.puttingIntoBar($0, before: nil) }) } label: {
                    Image(systemName: isInBar ? "pin.fill" : "pin").font(.system(size: 16)).frame(width: 30, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(bar.canHide && isShown ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary)).disabled(!bar.canHide || !isShown)
                .accessibilityLabel(isChinese ? "在标签栏中显示“\(tab.name)”" : "Show \(tab.name) in Tab Bar").accessibilityAddTraits(isInBar ? .isSelected : [])
            }
        }
        .modifier(MovableTab(id: bar.canMove ? tab.settings.id : nil))
    }
}
/// It can be carried into the bar.
private struct MovableTab: ViewModifier {
    let id: String?
    func body(content: Content) -> some View { if let id { content.draggable(MovedTab(id: id)) } else { content } }
}
private struct TabWords: ViewModifier {
    let entry: _TabEntry
    func body(content: Content) -> some View {
        content.accessibilityLabel(entry.name ?? "", isEnabled: entry.name != nil).accessibilityValue(entry.said ?? "", isEnabled: entry.said != nil)
            .accessibilityHint(entry.hint ?? "", isEnabled: entry.hint != nil).accessibilityIdentifier(entry.identifier ?? "", isEnabled: entry.identifier != nil)
    }
}
