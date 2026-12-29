import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(AppLinkRouter.self) private var links
    @Environment(AccountSessionCoordinator.self) private var accountSession
    @State private var activity = SocialActivityCoordinator()
    /// Every fresh launch opens The Pass (owner decision, December 28, 2026). Returning to a running app keeps its place.
    @State private var selection = StayGrubbyTab.launch
    @State private var creating = false
    @State private var grubRankRequest: GrubRankRequest?

    var body: some View {
        tabs
        .sgPlusButton { creating = true }
        .tint(SGTheme.ColorToken.accent)
        .modifier(CreateHost(isChoosing: $creating))
        .environment(\.selectTab, { selection = $0 })
        .environment(\.openGrubRank, { section in grubRankRequest = GrubRankRequest(section: section); selection = .rankings })
        .environment(\.grubRankRequest, grubRankRequest)
        .onChange(of: links.ownKitchenRequests) { _, _ in selection = .profile }
        .modifier(AppLinkPresentation())
        .modifier(SocialActivityHost(coordinator: activity))
        .modifier(SocialPublicationHost())
        .modifier(RecipeIntakeHost())
        .modifier(SocialOnboardingHost())
        #if DEBUG
        .modifier(SocialReviewModifier())
        #endif
        // Outermost, so every tab, sheet and link presentation shares one score gate.
        .modifier(ScoreUnlockEnvironment())

    }

    /// The pages, then +. From iOS 26 the bar sets one place apart on the right, which is where + goes.
    /// + is a button, not a page: `tab` never selects it. `sgPlusButton` draws the red circle over its place.
    @ViewBuilder private var tabs: some View {
        if #available(iOS 26.0, *) {
            TabView(selection: tab) {
                Tab(value: StayGrubbyTab.feed) { pass } label: { label(.feed) }
                Tab(value: StayGrubbyTab.rankings) { grubRank } label: { label(.rankings) }
                Tab(value: StayGrubbyTab.profile) { kitchen } label: { label(.profile) }.badge(activity.unread)
                Tab(value: StayGrubbyTab.create, role: Self.createRole) { createPlace } label: { label(.create) }
            }
        } else {
            TabView(selection: tab) {
                pass.tabItem { label(.feed) }.tag(StayGrubbyTab.feed)
                grubRank.tabItem { label(.rankings) }.tag(StayGrubbyTab.rankings)
                kitchen.tabItem { label(.profile) }.badge(activity.unread).tag(StayGrubbyTab.profile)
                createPlace.tabItem { label(.create) }.tag(StayGrubbyTab.create)
            }
        }
    }
    /// iOS 26 sets the search place apart. iOS 27 keeps a plain search place among the pages and sets the prominent one apart.
    @available(iOS 26.0, *) private static var createRole: TabRole {
        if #available(iOS 27.0, *) { .prominent } else { .search }
    }
    private var pass: some View {
        NavigationStack { SocialFeedView(isSelected: selection == .feed).modifier(SGPrimaryTabChrome()) }
    }
    private var grubRank: some View { HomeView().modifier(SGPrimaryTabChrome()) }
    private var kitchen: some View { NavigationStack { AccountView().modifier(SGPrimaryTabChrome()) } }
    private var createPlace: some View {
        SGTheme.ColorToken.background.ignoresSafeArea().modifier(SGPrimaryTabChrome())
    }
    private func label(_ tab: StayGrubbyTab) -> SGTabLabel { SGTabLabel(tab: tab, selected: selection == tab) }

    /// Tapping + opens the choices and leaves the current tab, and its place, alone.
    private var tab: Binding<StayGrubbyTab> {
        Binding(get: { selection }, set: { next in
            if next == .create { creating = true } else { selection = next }
        })
    }
}

/// Three pages (owner decision, December 16, 2026: Food Bible folded into Grub Rank as its Recipes view) and the
/// app-wide + on its own to their right (owner decision, December 29, 2026): The Pass · Grub Rank · My Kitchen, then +.
enum StayGrubbyTab: Hashable {
    case feed, rankings, profile, create

    static var launch: StayGrubbyTab {
        #if DEBUG
        if DebugReviewConfiguration.current.startsOnGrubRank { return .rankings }
        #endif
        return .feed
    }
}

/// Switches the root tab.
private struct SelectTabKey: EnvironmentKey { static let defaultValue: (StayGrubbyTab) -> Void = { _ in } }
private struct OpenGrubRankKey: EnvironmentKey { static let defaultValue: (GrubRankSection) -> Void = { _ in } }
private struct GrubRankRequestKey: EnvironmentKey { static let defaultValue: GrubRankRequest? = nil }
extension EnvironmentValues {
    var selectTab: (StayGrubbyTab) -> Void {
        get { self[SelectTabKey.self] } set { self[SelectTabKey.self] = newValue }
    }
    /// Opens Grub Rank in a view: Dishes, All Cooks or Recipes.
    var openGrubRank: (GrubRankSection) -> Void {
        get { self[OpenGrubRankKey.self] } set { self[OpenGrubRankKey.self] = newValue }
    }
    var grubRankRequest: GrubRankRequest? {
        get { self[GrubRankRequestKey.self] } set { self[GrubRankRequestKey.self] = newValue }
    }
}

#Preview {
    ContentView().environment(AppLinkRouter()).environment(AccountSessionCoordinator()).modelContainer(try! ModelContainer(for: AppPersistence.schema,
        configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]))
}
