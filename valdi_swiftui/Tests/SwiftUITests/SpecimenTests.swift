import Specimens
import Testing
@testable import SwiftUI

/// The pages that are compared with Apple's.
@MainActor struct SpecimenTests {
    /// None of them brings the app down: upright, in the dark, and in a window that lies on its side.
    @Test func eachIsDrawn() {
        for specimen in Specimen.all {
            let screen = draw(specimen) { _ in }
            #expect(!screen.texts.isEmpty, "\(specimen.id)")
            screen.session.setColorScheme(.dark)
            screen.session.resize(CGSize(width: 852, height: 393), safeArea: EdgeInsets(top: 0, leading: 59, bottom: 21, trailing: 59))
            screen.settle()
            #expect(!screen.texts.isEmpty, "\(specimen.id)")
        }
    }
    @Test func itsMarksHavePlaces() async throws {
        var told: String?
        let screen = draw(Specimen.all[0]) { told = $0 }
        for _ in 0..<1000 where told == nil {
            screen.session.update()
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        #expect(told?.contains(":[") == true)
    }
    private func draw(_ specimen: Specimen, tell: @escaping @MainActor (String) -> Void) -> Screen {
        let screen = Screen(CGSize(width: 393, height: 852)) { SpecimenView(specimen, tell: tell) }
        screen.session.resize(CGSize(width: 393, height: 852), safeArea: EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0))
        screen.settle()
        return screen
    }
}
