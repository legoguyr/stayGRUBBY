import Testing
@testable import StayGrubby

struct AgeGatePolicyTests {
    @Test func appleSignalDecides() {
        for blocked in [false, true] { for confirmed in [false, true] {
            #expect(AgeGatePolicy.state(after: .minor, wasBlocked: blocked, confirmedAdult: confirmed) == .blocked)
            #expect(AgeGatePolicy.state(after: .adult, wasBlocked: blocked, confirmedAdult: confirmed) == .allowed)
        } }
    }
    @Test func noSignalAsksOnceThenRemembers() {
        for signal in [AgeSignal.declined, .notRequired, .unavailable] {
            #expect(AgeGatePolicy.state(after: signal, wasBlocked: false, confirmedAdult: false) == .needsConfirmation)
            #expect(AgeGatePolicy.state(after: signal, wasBlocked: false, confirmedAdult: true) == .allowed)
        }
    }
    @Test func knownMinorStaysBlockedWithoutASignal() {
        for signal in [AgeSignal.declined, .notRequired, .unavailable] {
            #expect(AgeGatePolicy.state(after: signal, wasBlocked: true, confirmedAdult: false) == .blocked)
        }
    }
}
