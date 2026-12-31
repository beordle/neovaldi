import Testing
@testable import SwiftUI

/// A view is on the stack once for each modifier around it, with all the views in it. On a page that stack is a few MB, and what outgrows it ends the page.
@MainActor @Suite struct ValueSizeTests {
    @Test func partsOfManyViewsAreSmall() {
        #expect(MemoryLayout<Color>.size == MemoryLayout<UnsafeRawPointer>.size)
        #expect(MemoryLayout<Text>.size <= 4 * MemoryLayout<UnsafeRawPointer>.size, "\(MemoryLayout<Text>.size)")
        #expect(MemoryLayout<Image>.size <= 20 * MemoryLayout<UnsafeRawPointer>.size, "\(MemoryLayout<Image>.size)")
        #expect(MemoryLayout<LinearGradient>.size <= 32 * MemoryLayout<UnsafeRawPointer>.size, "\(MemoryLayout<LinearGradient>.size)")
        #expect(MemoryLayout<Font>.size <= 16 * MemoryLayout<UnsafeRawPointer>.size, "\(MemoryLayout<Font>.size)")
        #expect(MemoryLayout<EnvironmentValues>.size <= 4 * MemoryLayout<UnsafeRawPointer>.size, "\(MemoryLayout<EnvironmentValues>.size)")
    }
}
