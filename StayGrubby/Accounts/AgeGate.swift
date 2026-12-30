import SwiftUI
import UIKit
#if canImport(DeclaredAgeRange)
import DeclaredAgeRange
#endif

/// StayGrubby is for people 18 and older (owner, November 23 and December 30, 2026; Gemini's terms bar apps
/// likely used by under-18s). US app-store age laws (Texas SB 2420, California AB 1043, Alabama, Utah,
/// Louisiana) ask every app to read the platform's age signal and enforce its own age limit, so on iOS 26.2+
/// the app asks Apple's Declared Age Range API and stops a person the signal says is under 18.
///
/// No birthday is collected and nothing is stored on the server: the app only ever sees Apple's age band, and
/// keeps one local "blocked" flag so a known minor isn't shown the app for a moment on later launches.
/// Planned for the first update after 1.0 (owner, December 30, 2026: "roll it into the next update").
nonisolated enum AgeSignal: Equatable, Sendable {
    /// Apple says the person is 18 or older.
    case adult
    /// Apple says the person is under 18.
    case minor
    /// The person declined to share (only possible where no law requires sharing).
    case declined
    /// Apple says no age law applies to this person here, so the app doesn't ask.
    case notRequired
    /// Older iOS, no network, or the service failed: Apple couldn't say.
    case unavailable
}

nonisolated enum AgeGatePolicy {
    static let minimumAge = 18
    static let blockedKey = "ageGate.blockedUnder18"

    /// Whether the app is blocked after a check. A known minor stays blocked when Apple can't answer, so a
    /// lost connection never unlocks the app; every other answer follows Apple's latest signal. Adults are
    /// never locked out because the service failed or the person declined where sharing isn't required.
    static func blocked(after signal: AgeSignal, wasBlocked: Bool) -> Bool {
        switch signal {
        case .minor: true
        case .unavailable: wasBlocked
        case .adult, .declined, .notRequired: false
        }
    }
}

/// Wraps the whole app. Adults see no delay: the app shows at once and the check runs alongside it.
struct AgeGate<Content: View>: View {
    @ViewBuilder var content: Content
    @AppStorage(AgeGatePolicy.blockedKey) private var blocked = false
    @Environment(\.scenePhase) private var phase
    @State private var checkedThisLaunch = false

    var body: some View {
        Group {
            if blocked { AgeBlockedView() } else { content }
        }
        .task(id: phase) {
            // Once per launch, when the app is active (the system sheet needs a visible window).
            guard phase == .active, !checkedThisLaunch, Self.checksAge else { return }
            checkedThisLaunch = true
            let signal = await AgeSignalReader.read()
            blocked = AgeGatePolicy.blocked(after: signal, wasBlocked: blocked)
        }
    }

    /// UI tests and isolated review stores never ask Apple (no system sheet in automation).
    private static var checksAge: Bool {
        #if DEBUG
        DebugReviewConfiguration.current.storeID == nil && !DevelopmentLibraryAccess.requestedOnLaunch
        #else
        true
        #endif
    }
}

/// The one screen a person under 18 sees. No way around it in the app; Apple's own age settings decide.
struct AgeBlockedView: View {
    var body: some View {
        VStack(spacing: SGTheme.Space.large) {
            Image("StayGrubbyWordmark").resizable().scaledToFit().frame(width: 96, height: 54).accessibilityLabel("#stayGRUBBY")
            SGContentState(title: "StayGrubby is for 18+", symbol: "person.crop.circle.badge.exclamationmark",
                           message: "Your Apple Account says you're under 18, so StayGrubby isn't available. If that's wrong, update Settings › your name › Personal Information › Age Range for Apps, then open StayGrubby again.")
        }
        .padding(SGTheme.Space.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SGTheme.ColorToken.background)
        .accessibilityIdentifier("age-blocked")
    }
}

enum AgeSignalReader {
    @MainActor static func read() async -> AgeSignal {
        #if canImport(DeclaredAgeRange)
        guard #available(iOS 26.2, *) else { return .unavailable }
        do {
            // Ask only where Apple says an age law applies; elsewhere nobody sees a sheet.
            guard try await AgeRangeService.shared.isEligibleForAgeFeatures else { return .notRequired }
            guard let presenter = presentingController() else { return .unavailable }
            let response = try await AgeRangeService.shared.requestAgeRange(ageGates: AgeGatePolicy.minimumAge, in: presenter)
            switch response {
            case .declinedSharing: return .declined
            case .sharing(let range):
                // upperBound is nil at or above the highest gate; a value means under 18.
                if let upper = range.upperBound, upper < AgeGatePolicy.minimumAge { return .minor }
                return .adult
            @unknown default: return .unavailable
            }
        } catch {
            return .unavailable
        }
        #else
        return .unavailable
        #endif
    }

    @MainActor private static func presentingController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}
