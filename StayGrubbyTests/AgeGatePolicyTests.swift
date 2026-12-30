import Testing
@testable import StayGrubby

struct AgeGatePolicyTests {
    @Test func minorIsBlocked() {
        #expect(AgeGatePolicy.blocked(after: .minor, wasBlocked: false))
        #expect(AgeGatePolicy.blocked(after: .minor, wasBlocked: true))
    }
    @Test func adultAndNoLawAreNeverBlocked() {
        for signal in [AgeSignal.adult, .declined, .notRequired] {
            #expect(!AgeGatePolicy.blocked(after: signal, wasBlocked: false))
            #expect(!AgeGatePolicy.blocked(after: signal, wasBlocked: true))
        }
    }
    @Test func failedCheckKeepsTheLastAnswer() {
        #expect(!AgeGatePolicy.blocked(after: .unavailable, wasBlocked: false))
        #expect(AgeGatePolicy.blocked(after: .unavailable, wasBlocked: true))
    }
}
