import SwiftUI

@main
struct StyleLabApp: App {
    @State private var isDark = false

    var body: some Scene {
        WindowGroup {
            GeometryReader { proxy in
                StyleLabContainerView(
                    safeAreaTop: proxy.safeAreaInsets.top,
                    safeAreaBottom: proxy.safeAreaInsets.bottom,
                    onThemeChange: { dark in
                        isDark = dark
                    }
                )
            }
            .ignoresSafeArea()
            .preferredColorScheme(isDark ? .dark : .light)
        }
    }
}

struct StyleLabContainerView: UIViewRepresentable {
    let safeAreaTop: CGFloat
    let safeAreaBottom: CGFloat
    let onThemeChange: (Bool) -> Void

    func makeUIView(context: Context) -> StyleLabSurfaceView {
        let view = StyleLabSurfaceView()
        view.onThemeChange = onThemeChange
        view.updateSafeAreaTop(safeAreaTop, bottom: safeAreaBottom)
        return view
    }

    func updateUIView(_ uiView: StyleLabSurfaceView, context: Context) {
        uiView.onThemeChange = onThemeChange
        uiView.updateSafeAreaTop(safeAreaTop, bottom: safeAreaBottom)
    }
}
