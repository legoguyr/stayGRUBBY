import SwiftUI
import UIKit
#if canImport(DeclaredAgeRange)
import DeclaredAgeRange
#endif

/// StayGrubby is for people 18 and older (owner, November 23 and December 30, 2026; Gemini's terms bar apps
/// likely used by under-18s). US app-store age laws (Texas SB 2420, California AB 1043, Alabama, Utah,
/// Louisiana) ask every app to read the platform's age signal and enforce its own age limit, so on iOS 26.2+
/// the app asks Apple's Declared Age Range API and stops a person the signal says is under 18. Where Apple
/// gives no answer (older iOS, no law, declined), the person confirms once that they're 18 or older.
///
/// No birthday is collected and nothing is stored on the server: the app only ever sees Apple's age band, and
/// keeps two local flags (blocked / confirmed adult) so a known minor isn't shown the app on later launches
/// and an adult is asked at most once per install.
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

nonisolated enum AgeGateState: Equatable, Sendable {
    case allowed
    /// Apple's signal (or the person's own answer) says under 18.
    case blocked
    /// No usable signal from Apple and no earlier answer on this iPhone: ask once, "Are you 18 or older?"
    case needsConfirmation
}

nonisolated enum AgeGatePolicy {
    static let minimumAge = 18
    static let blockedKey = "ageGate.blockedUnder18"
    static let confirmedKey = "ageGate.confirmedAdult"

    /// The state after a check (owner, January 1, 2027: "just have it all work", a one-time confirmation is fine).
    /// Apple's signal wins when there is one. Without one, a known minor stays blocked (a lost connection never
    /// unlocks the app), an earlier "I'm 18 or older" answer stands, and otherwise the person is asked once.
    static func state(after signal: AgeSignal, wasBlocked: Bool, confirmedAdult: Bool) -> AgeGateState {
        switch signal {
        case .minor: return .blocked
        case .adult: return .allowed
        case .declined, .notRequired, .unavailable:
            if wasBlocked { return .blocked }
            return confirmedAdult ? .allowed : .needsConfirmation
        }
    }
}

/// Wraps the whole app. A confirmed adult sees no delay: the app shows at once and the check runs alongside it.
struct AgeGate<Content: View>: View {
    @ViewBuilder var content: Content
    @AppStorage(AgeGatePolicy.blockedKey) private var blocked = false
    @AppStorage(AgeGatePolicy.confirmedKey) private var confirmedAdult = false
    @Environment(\.scenePhase) private var phase
    @State private var checkedThisLaunch = false
    @State private var asking = false
    /// Set once this launch's check has answered. Until then only a confirmed adult sees the app, so a first
    /// launch never flashes the app before the question.
    @State private var resolved = false

    var body: some View {
        Group {
            if blocked { AgeBlockedView() }
            else if asking { AgeConfirmationView { adult in
                confirmedAdult = adult
                blocked = !adult
                asking = false
            } }
            else if confirmedAdult || resolved || !Self.checksAge { content }
            else { SGTheme.ColorToken.background.ignoresSafeArea() }
        }
        .task(id: phase) {
            // Once per launch, when the app is active (the system sheet needs a visible window).
            guard phase == .active, !checkedThisLaunch, Self.checksAge else { return }
            checkedThisLaunch = true
            defer { resolved = true }
            let signal = await AgeSignalReader.read()
            switch AgeGatePolicy.state(after: signal, wasBlocked: blocked, confirmedAdult: confirmedAdult) {
            case .allowed:
                blocked = false
                if signal == .adult { confirmedAdult = true }
            case .blocked: blocked = true
            case .needsConfirmation: asking = true
            }
        }
    }

    /// UI tests and isolated review stores never ask (no system sheet or first-run question in automation).
    private static var checksAge: Bool {
        #if DEBUG
        DebugReviewConfiguration.current.storeID == nil && !DevelopmentLibraryAccess.requestedOnLaunch
        #else
        true
        #endif
    }
}

/// Asked once on an iPhone when Apple can't give an age range. No birthday; the answer stays on the device.
struct AgeConfirmationView: View {
    var answer: (Bool) -> Void
    var body: some View {
        VStack(spacing: SGTheme.Space.large) {
            Spacer()
            Image("StayGrubbyWordmark").resizable().scaledToFit().frame(width: 96, height: 54).accessibilityLabel("#stayGRUBBY")
            Text("Are you 18 or older?").font(SGTheme.TypeRole.title).multilineTextAlignment(.center)
            Text("StayGrubby is for adults.").font(SGTheme.TypeRole.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer()
            VStack(spacing: SGTheme.Space.small) {
                Button("Yes, I'm 18 or older") { answer(true) }.buttonStyle(SGButtonStyle(prominent: true)).accessibilityIdentifier("age-confirm-yes")
                Button("No") { answer(false) }.frame(minHeight: SGTheme.Size.minimumTap).accessibilityIdentifier("age-confirm-no")
            }
        }
        .padding(SGTheme.Space.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SGTheme.ColorToken.background)
        .accessibilityIdentifier("age-confirmation")
    }
}

/// The one screen a person under 18 sees. No way around it in the app; Apple's own age settings decide.
struct AgeBlockedView: View {
    var body: some View {
        VStack(spacing: SGTheme.Space.large) {
            Image("StayGrubbyWordmark").resizable().scaledToFit().frame(width: 96, height: 54).accessibilityLabel("#stayGRUBBY")
            SGContentState(title: "StayGrubby is for 18+", symbol: "person.crop.circle.badge.exclamationmark",
                           message: "StayGrubby is only for people 18 and older. If your Apple Account age is wrong, update Settings › your name › Personal Information › Age Range for Apps, then open StayGrubby again.")
        }
        .padding(SGTheme.Space.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SGTheme.ColorToken.background)
        .accessibilityIdentifier("age-blocked")
    }
}

enum AgeSignalReader {
    /// Apple's answer, or `.unavailable` after 20 seconds, so a first launch is never stuck on a blank screen.
    /// (The system sheet, when shown, normally gets an answer well within that.)
    @MainActor static func read() async -> AgeSignal {
        await withTaskGroup(of: AgeSignal.self) { group in
            group.addTask { await readFromApple() }
            group.addTask { try? await Task.sleep(for: .seconds(20)); return .unavailable }
            let first = await group.next() ?? .unavailable
            group.cancelAll()
            return first
        }
    }

    @MainActor private static func readFromApple() async -> AgeSignal {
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
