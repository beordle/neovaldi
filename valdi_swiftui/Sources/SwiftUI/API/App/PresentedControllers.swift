import Foundation
import UIKit

/// Shows what a controller presents over the view that stands for it, and what that one presents over that.
struct PresentedControllers: ViewModifier {
    let presenter: UIViewController
    private enum Way { case sheet, cover, popover, alert, actions }
    private func way(_ controller: UIViewController) -> Way {
        if let alert = controller as? UIAlertController { return alert.preferredStyle == .alert ? .alert : .actions }
        return switch controller.modalPresentationStyle {
        case .popover: .popover
        case .fullScreen, .overFullScreen, .currentContext, .overCurrentContext, .custom: .cover
        case .pageSheet, .formSheet, .automatic, .none: .sheet
        }
    }
    func body(content: Content) -> some View {
        let presented = presenter._presented, controller = presented.controller, _ = presented.changes, way = controller.map(way), alert = controller as? UIAlertController
        func isThere(_ wanted: Way) -> Binding<Bool> { Binding { way == wanted } set: { if !$0 { presented._endedByUser() } } }
        return content
            .sheet(isPresented: isThere(.sheet)) { if let controller { PresentedController(controller: controller).modifier(SheetLook(controller: controller)) } }
            .fullScreenCover(isPresented: isThere(.cover)) { if let controller { PresentedController(controller: controller) } }
            .popover(isPresented: isThere(.popover), attachmentAnchor: anchor(controller), arrowEdge: edge(controller)) { if let controller { PresentedController(controller: controller) } }
            .alert(alert?.title ?? "", isPresented: isThere(.alert)) { if let alert { AlertParts(alert: alert) } } message: { if let message = alert?.message { Text(message) } }
            .confirmationDialog(alert?.title ?? "", isPresented: isThere(.actions), titleVisibility: alert?.title == nil ? .hidden : .visible) { if let alert { AlertParts(alert: alert) } } message: { if let message = alert?.message { Text(message) } }
            .onChange(of: controller.map(ObjectIdentifier.init)) { if alert != nil { presented._isThere() } }
    }
    /// In the window, which the presenting view fills.
    private func anchor(_ controller: UIViewController?) -> PopoverAttachmentAnchor { .rect(.rect(controller?.popoverPresentationController?._source ?? .zero)) }
    private func edge(_ controller: UIViewController?) -> Edge? {
        switch controller?.popoverPresentationController?.permittedArrowDirections {
        // An arrow that points up is at the top of the pane, which stands below.
        case .up?: .top
        case .down?: .bottom
        case .left?: .leading
        case .right?: .trailing
        default: nil
        }
    }
}
private struct PresentedController: View {
    let controller: UIViewController
    private struct Shown: UIViewControllerRepresentable {
        let controller: UIViewController
        func makeUIViewController(context: Context) -> UIViewController { controller }
        func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
    }
    var body: some View {
        Shown(controller: controller).interactiveDismissDisabled(controller.isModalInPresentation).onAppear { controller._presenter?._presented._isThere() }
            .modifier(PresentedControllers(presenter: controller))
    }
}
/// What an app said of a sheet to UIKit.
private struct SheetLook: ViewModifier {
    let controller: UIViewController
    func body(content: Content) -> some View {
        let sheet = controller.sheetPresentationController, detents = sheet?.detents ?? [.large()]
        let largest = UIScreen.main.bounds.height - UIScreen.main.safeTop
        func known(_ detent: UISheetPresentationController.Detent) -> PresentationDetent? {
            switch detent.identifier {
            case .medium where detent._height == nil: .medium
            case .large where detent._height == nil: .large
            default: detent._height.flatMap { $0(largest) }.map { .height($0) }
            }
        }
        let pairs = detents.compactMap { detent in known(detent).map { (detent.identifier, $0) } }
        let selection = Binding<PresentationDetent> {
            pairs.first { $0.0 == sheet?.selectedDetentIdentifier }?.1 ?? pairs.first?.1 ?? .large
        } set: { new in if let chosen = pairs.first(where: { $0.1 == new })?.0, sheet?.selectedDetentIdentifier != chosen { sheet?.selectedDetentIdentifier = chosen } }
        let undimmed = pairs.first { $0.0 == sheet?.largestUndimmedDetentIdentifier }?.1
        return content.presentationDetents(Set(pairs.map(\.1)), selection: selection).presentationDragIndicator(sheet?.prefersGrabberVisible == true ? .visible : .automatic)
            .presentationCornerRadius(sheet?.preferredCornerRadius).presentationBackgroundInteraction(undimmed.map { .enabled(upThrough: $0) } ?? .automatic)
    }
}
extension UIScreen { fileprivate var safeTop: CGFloat { UIApplication.shared.keyWindow?.safeAreaInsets.top ?? 0 } }

private struct AlertParts: View {
    let alert: UIAlertController
    var body: some View {
        ForEach((alert.textFields ?? []).indices, id: \.self) { AlertField(field: alert.textFields![$0]) }
        ForEach(alert.actions.indices, id: \.self) { index in
            let action = alert.actions[index]
            Button(action.title ?? "", role: action.style == .cancel ? .cancel : action.style == .destructive ? .destructive : nil) { action._handler?(action) }
                .disabled(!action.isEnabled).keyboardShortcut(alert.preferredAction === action ? .defaultAction : nil)
        }
    }
    private struct AlertField: View {
        let field: UITextField
        @State private var text = ""
        var body: some View {
            let typing = field._typing
            Group {
                if typing.kind == .secret { SecureField(typing.placeholder, text: bound) } else { TextField(typing.placeholder, text: bound) }
            }.modifier(typing.traits).onAppear { text = field.text ?? "" }
        }
        /// What the field refuses does not stay.
        private var bound: Binding<String> { Binding { text } set: { field._typed($0); text = field.text ?? "" } }
    }
}
