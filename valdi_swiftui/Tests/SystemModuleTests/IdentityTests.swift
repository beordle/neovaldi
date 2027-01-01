import Foundation
import HostServices
import LocalAuthentication
import Testing

extension SystemModules {
    @MainActor @Suite struct IdentityTests {
        @Test func theOwnerIsAskedFor() async throws {
            let page = FakePage(), context = LAContext()
            var error: NSError?
            #expect(!context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) && error?.domain == LAErrorDomain && error?.code == -6)
            await #expect(throws: LAError.self) { try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "To open it") }
            page.known["identity.known"] = { ["canAsk": true] }
            error = nil
            #expect(context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) && error == nil && context.biometryType == .none)
            var told: [(Bool, LAError.Code?)] = []
            func ask(_ context: LAContext) { context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "To open it") { isOwner, error in onMain { told.append((isOwner, (error as? LAError)?.code)) } } }
            ask(context)
            await soon { page.asked("identity.ask").count == 1 }
            page.end("identity.ask")
            await soon { told.count == 1 }
            ask(context)
            await soon { page.asked("identity.ask").count == 2 }
            page.fail("identity.ask", "NotAllowedError")
            await soon { told.count == 2 }
            ask(context)
            await soon { page.asked("identity.ask").count == 3 }
            context.invalidate()
            await soon { told.count == 3 }
            #expect(told.map(\.0) == [true, false, false] && told.map(\.1) == [nil, .userCancel, .appCancel] && page.cancelled.contains(page.asked("identity.ask")[2].number))
            #expect(!context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil))
        }
    }
}
