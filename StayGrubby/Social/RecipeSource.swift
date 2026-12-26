import Foundation

/// A Recipe's Source uses the same choices as a cook's (My Own, Online, Cookbook…; owner request, December 26,
/// 2026). A Recipe still stores one line of text and one link, so nothing changed on the server and Recipes
/// saved before this read as they did: a line with a link is Online, any other line is Other, and only lines
/// this picker wrote ("Cookbook · Zahav") carry their choice.
@MainActor enum RecipeSource {
    private static let separator = " · "

    static func draft(_ content: RecipeContent) -> DishSourceDraft? {
        let text = content.source?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let link = content.externalURL ?? ""
        if let known = typed(text) {
            var value = known
            if value.type == .onlineRecipe { value.onlineURL = link }
            return value
        }
        guard !text.isEmpty || !link.isEmpty else { return nil }
        var value = DishSourceDraft(type: link.isEmpty ? .other : .onlineRecipe)
        if link.isEmpty { value.otherName = text } else { value.onlineURL = link; value.onlineWebsite = text }
        return value
    }
    /// Writes the choice back. A link that belongs to another kind of source is kept until the choice changes.
    static func apply(_ source: DishSourceDraft?, to content: inout RecipeContent) {
        let previous = draft(content)?.type
        guard let source else { content.source = nil; content.externalURL = nil; return }
        func named(_ name: String) -> String {
            CookingDraft.optional(name).map { source.type.label + separator + $0 } ?? source.type.label
        }
        switch source.type {
        case .original: content.source = source.type.label
        case .cookbook: content.source = named(source.cookbookTitle)
        case .restaurant: content.source = named(source.restaurantName)
        case .friendFamily: content.source = named(source.friendName)
        case .onlineRecipe, .socialMedia:
            let link = secureLink(source.type == .socialMedia ? source.socialURL : source.onlineURL)
            let name = source.type == .socialMedia ? source.socialCreator : source.onlineWebsite
            content.externalURL = link
            content.source = link == nil ? named(name) : CookingDraft.optional(name)
            return
        case .other: content.source = CookingDraft.optional(source.otherName) ?? source.type.label
        }
        if previous != source.type { content.externalURL = nil }
    }
    /// How the Source reads: the cook's wording, except a plain line stays exactly as it was written.
    static func summary(_ source: DishSourceDraft) -> String {
        if source.type == .other, let name = CookingDraft.optional(source.otherName) { return name }
        if source.type == .onlineRecipe, CookingDraft.optional(source.onlineWebsite) == nil,
           let host = URL(string: source.onlineURL)?.host() { return source.type.label + separator + (host.hasPrefix("www.") ? String(host.dropFirst(4)) : host) }
        return source.summary
    }
    /// The server keeps only https links; people paste "www.…" and "http://…".
    static func secureLink(_ text: String) -> String? {
        guard let text = CookingDraft.optional(text) else { return nil }
        let lower = text.lowercased()
        if lower.hasPrefix("https://") { return "https://" + text.dropFirst(8) }
        if lower.hasPrefix("http://") { return "https://" + text.dropFirst(7) }
        return "https://" + text
    }
    private static func typed(_ text: String) -> DishSourceDraft? {
        for type in [DishSourceType.original, .cookbook, .restaurant, .friendFamily, .onlineRecipe] {
            guard text == type.label || (type != .original && text.hasPrefix(type.label + separator)) else { continue }
            let name = text == type.label ? "" : String(text.dropFirst(type.label.count + separator.count))
            var value = DishSourceDraft(type: type)
            switch type {
            case .cookbook: value.cookbookTitle = name
            case .restaurant: value.restaurantName = name
            case .friendFamily: value.friendName = name
            case .onlineRecipe: value.onlineWebsite = name
            default: break
            }
            return value
        }
        return nil
    }
}
