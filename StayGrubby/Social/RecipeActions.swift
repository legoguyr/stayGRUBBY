import SwiftUI

nonisolated enum RecipeSharingPolicy {
    static func initiallyShared(_ recipe: Recipe?) -> Bool { recipe.map { $0.visibility == "friends" } ?? true }
    static func originalCreator(_ content: RecipeContent) -> String? {
        guard let name = content.originalCreator?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
        return name
    }
    static func creatorCredit(_ recipe: Recipe) -> String? {
        if let original = originalCreator(recipe.content) {
            if recipe.isOwner, let ownName = recipe.creator?.displayName, ownName.caseInsensitiveCompare(original) == .orderedSame { return nil }
            return original
        }
        return recipe.isOwner ? nil : recipe.creator?.displayName
    }
}

/// Same native sharing/Send/menu for current and authorized post-pinned Recipe readers, in the shared ⋯ order.
struct RecipeToolbarActions<Edit: View, Organize: View, Remove: View>: ToolbarContent {
    let url: URL?
    let sendContent: SocialSendContent?
    var sendTitle = SendToSousChefsButton.standardTitle
    var disabled = false
    @ViewBuilder let edit: () -> Edit
    @ViewBuilder let organize: () -> Organize
    @ViewBuilder let remove: () -> Remove
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            RecipeLinkShare(url: url).disabled(disabled)
            RecipeActions(sendContent: sendContent, sendTitle: sendTitle, edit: edit, organize: organize, remove: remove).disabled(disabled)
        }.sgIndependentToolbarBackground()
    }
}

/// "Send to Sous Chefs" in any ⋯ menu.
struct SendToSousChefsButton: View {
    static let standardTitle = "Send to Sous Chefs"
    var title = SendToSousChefsButton.standardTitle
    var identifier: String
    var action: () -> Void
    var body: some View { Button(title, systemImage: "person.crop.circle.badge.checkmark", action: action).accessibilityIdentifier(identifier) }
}

struct RecipeLinkShare: View {
    let url: URL?
    var body: some View {
        if let url {
            SocialLinkShareAction(url: url, title: "Share Recipe Link", compact: true).accessibilityIdentifier("recipe-share-link")
        } else {
            SGToolbarIcon(symbol: "square.and.arrow.up").foregroundStyle(SGTheme.ColorToken.unavailable)
                .accessibilityLabel("Recipe sharing off").accessibilityIdentifier("recipe-sharing-off")
        }
    }
}

struct RecipeActions<Edit: View, Organize: View, Remove: View>: View {
    let sendContent: SocialSendContent?
    var sendTitle = SendToSousChefsButton.standardTitle
    @ViewBuilder let edit: () -> Edit
    @ViewBuilder let organize: () -> Organize
    @ViewBuilder let remove: () -> Remove
    @State private var sending: SocialSendContent?
    var body: some View {
        Menu {
            SGActionMenuItems(edit: edit, share: {
                if let sendContent { SendToSousChefsButton(title: sendTitle, identifier: "recipe-send-friend") { sending = sendContent } }
            }, organize: organize, remove: remove)
        } label: { SGToolbarIcon(symbol: "ellipsis") }
            .sgUtilityTint()
            .accessibilityLabel("Recipe actions").accessibilityIdentifier("recipe-actions")
            .sheet(item: $sending) { SocialSendSheet(content: $0) }
    }
}
