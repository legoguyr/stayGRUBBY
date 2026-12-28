import SwiftUI

// Shared library chrome (owner steering, November 18, 2026): Grub Rank and Food Bible use the same
// header, search field and filter row. Screens keep their own identity and options.

/// One choice behind the app-wide + (December 28, 2026; it was Grub Rank's own + menu before).
struct SGCreateChoice: Identifiable {
    let title: String
    let detail: String
    let symbol: String
    let identifier: String
    let action: () -> Void
    var id: String { identifier }
}

/// What the tab bar's + opens: a short sheet, as tall as its choices, that scrolls when large text needs more room.
struct SGCreateSheet: View {
    let choices: [SGCreateChoice]
    @State private var height: CGFloat = 320
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                Text("Create").font(SGTheme.TypeRole.section).accessibilityAddTraits(.isHeader)
                ForEach(choices) { choice in
                    Button(action: choice.action) {
                        HStack(spacing: SGTheme.Space.small) {
                            Image(systemName: choice.symbol).font(SGTheme.TypeRole.headline)
                                .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // Stays inside its circle.
                                .foregroundStyle(SGTheme.ColorToken.accent)
                                .frame(width: SGTheme.Size.minimumTap, height: SGTheme.Size.minimumTap)
                                .background(SGTheme.ColorToken.elevatedSurface, in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(choice.title).font(SGTheme.TypeRole.headline).foregroundStyle(SGTheme.ColorToken.primaryText)
                                Text(choice.detail).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                            }
                            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, SGTheme.Space.xSmall).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel(choice.title).accessibilityHint(choice.detail)
                    .accessibilityIdentifier(choice.identifier)
                }
            }
            .padding(.horizontal, SGTheme.Space.margin).padding(.top, SGTheme.Space.large).padding(.bottom, SGTheme.Space.small)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GeometryReader { proxy in
                Color.clear.onAppear { height = proxy.size.height }.onChange(of: proxy.size.height) { _, next in height = next }
            } }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(SGTheme.ColorToken.background)
        .presentationDetents([.height(height)]).presentationDragIndicator(.visible)
    }
}

/// Horizontally scrolling filter chips with one clear X at their end, and a compact circular Sort pinned
/// beside them so it stays reachable while the chips scroll.
struct SGFilterRail<Chips: View, Sort: View>: View {
    var clearActive = false
    var clearTitle = "Clear Filters"
    var clearIdentifier = "clear-filters"
    var clear: () -> Void = {}
    @ViewBuilder var chips: Chips
    @ViewBuilder var sort: Sort
    var body: some View {
        HStack(spacing: SGTheme.Space.xSmall) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: SGTheme.Space.xSmall) {
                    chips
                    if clearActive {
                        SGIconButton(title: clearTitle, symbol: "xmark", action: clear).accessibilityIdentifier(clearIdentifier)
                    }
                }.padding(.vertical, 1)
            }
            // Chips clip at the rail's edge (a soft fade) so they never run under Sort.
            .mask(HStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: SGTheme.Space.medium) })
            sort
        }
    }
}

/// The one tab header (UI overhaul, Nov 18, 2026): wordmark and page name on the left, the page's actions on
/// the right as neutral circular controls (`sgHeaderAction()`). Creating lives in the tab bar's + instead.
/// Used by The Pass, Grub Rank, Food Bible and My Kitchen, so every tab opens the same way.
struct SGLibraryHeader<Trailing: View>: View {
    let page: String
    /// Stable accessibility identifier for the title group.
    var identifier = "primary-brand-title"
    @ViewBuilder var trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        HStack(alignment: .center, spacing: SGTheme.Space.xSmall) {
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) { identity }
                } else { HStack(spacing: SGTheme.Space.small) { identity } }
            }.accessibilityElement(children: .ignore)
                .accessibilityLabel("#stayGRUBBY, \(page)").accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(identifier)
            Spacer(minLength: 0)
            trailing
        }
        .frame(minHeight: SGTheme.Size.minimumTap)
    }
    @ViewBuilder private var identity: some View {
        SGPrimaryBrandTitle(page: page)
        Text(page).font(SGTheme.TypeRole.headline).fixedSize(horizontal: false, vertical: true)
    }
}
extension SGLibraryHeader where Trailing == EmptyView {
    init(page: String, identifier: String = "primary-brand-title") {
        self.init(page: page, identifier: identifier) { EmptyView() }
    }
}

extension View {
    /// Circular neutral utility control in a tab header (notifications, people, settings, share).
    func sgHeaderAction() -> some View {
        sgUtilityTint()
            .frame(width: SGTheme.Size.minimumTap, height: SGTheme.Size.minimumTap)
            .background(SGTheme.ColorToken.elevatedSurface, in: Circle())
            .contentShape(Circle())
    }
    /// Places the shared tab header above a tab's content and hides the system bar for that tab.
    func sgTabHeader<Header: View>(@ViewBuilder _ header: () -> Header) -> some View {
        let header = header()
        return toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                header.padding(.horizontal, SGTheme.Space.medium).padding(.vertical, SGTheme.Space.xSmall)
                    .background(SGTheme.ColorToken.background)
            }
    }
}
