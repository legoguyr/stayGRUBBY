import Foundation

/// What a Recipe remembers about where it came from, beside its one-line `source` and `externalURL` (which stay
/// for older versions and for search). Nil on a Recipe leaves the saved details alone; an empty value removes them.
nonisolated struct RecipeSourceDetails: Codable, Hashable, Sendable {
    /// own, cookbook, online, restaurant, family, sousChef or other.
    var kind: String? = nil
    /// The book, restaurant, person or place; for Online, the Recipe's title there.
    var name: String? = nil
    var author: String? = nil
    var page: String? = nil
    /// Where the restaurant is.
    var place: String? = nil
    var personID: UUID? = nil
    /// "I changed the Recipe": reads "Adapted from" instead of "From".
    var changed: Bool? = nil
    /// The Sous Chef as the viewer may see them today. Comes from the server; never saved.
    var person: SocialPerson? = nil
}

/// A Recipe's Source uses the same choices as a Dish's (owner request, December 26, 2026), plus a Sous Chef and
/// "I changed the Recipe". Recipes saved before the details existed read from their line: a line with a link is
/// Online, any other line is Other, and lines this picker wrote ("Cookbook · Zahav") carry their choice.
@MainActor enum RecipeSource {
    private static let separator = " · "
    /// Labels the AI used to write for the text it was given. They name no source, so they are never shown.
    nonisolated private static let inputLabels: Set<String> = ["user dictation", "provided recipe text", "provided recipe transcript", "provided recipe"]
    nonisolated static func line(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty, !inputLabels.contains(text.lowercased()) else { return nil }
        return text
    }

    static func draft(_ content: RecipeContent) -> DishSourceDraft? {
        let text = line(content.source) ?? "", link = content.externalURL ?? ""
        if let details = content.sourceDetails, let value = structured(details, text: text, link: link) { return value }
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
    private static func structured(_ details: RecipeSourceDetails, text: String, link: String) -> DishSourceDraft? {
        let name = details.name ?? ""
        var value: DishSourceDraft
        switch details.kind {
        case "own": value = DishSourceDraft(type: .original)
        case "cookbook":
            value = DishSourceDraft(type: .cookbook); value.cookbookTitle = name
            value.cookbookAuthors = details.author ?? ""; value.cookbookPage = details.page ?? ""
        case "restaurant": value = DishSourceDraft(type: .restaurant); value.restaurantName = name; value.restaurantLocation = details.place ?? ""
        case "online":
            value = DishSourceDraft(type: .onlineRecipe); value.onlineURL = link; value.onlineRecipeName = name
            value.onlineWebsite = typed(text)?.onlineWebsite ?? text
        case "family": value = DishSourceDraft(type: .friendFamily); value.friendName = name
        case "sousChef": value = DishSourceDraft(sousChef: details.person, id: details.personID)
        case "other": value = DishSourceDraft(type: .other); value.otherName = name
        default: return nil
        }
        value.changed = details.changed == true
        return value
    }
    /// Writes a changed choice back; an unchanged one leaves the Recipe exactly as it was.
    static func apply(_ source: DishSourceDraft?, to content: inout RecipeContent) {
        let previous = draft(content)
        guard source != previous else { return }
        guard let source else { content.source = nil; content.externalURL = nil; content.sourceDetails = RecipeSourceDetails(); return }
        func named(_ name: String) -> String {
            CookingDraft.optional(name).map { source.type.label + separator + $0 } ?? source.type.label
        }
        func clean(_ text: String, _ limit: Int) -> String? { CookingDraft.optional(text).map { String($0.prefix(limit)) } }
        var details = RecipeSourceDetails(changed: source.changed ? true : nil), link: String?
        switch source.choice {
        case .myOwn: content.source = source.type.label; details.kind = "own"; details.changed = nil
        case .cookbook:
            content.source = named(source.cookbookTitle); details.kind = "cookbook"; details.name = clean(source.cookbookTitle, 200)
            details.author = clean(source.cookbookAuthors, 200); details.page = clean(source.cookbookPage, 20)
        case .restaurant:
            content.source = named(source.restaurantName); details.kind = "restaurant"
            details.name = clean(source.restaurantName, 200); details.place = clean(source.restaurantLocation, 120)
        case .friendFamily: content.source = named(source.friendName); details.kind = "family"; details.name = clean(source.friendName, 200)
        case .online:
            let social = source.type == .socialMedia, name = social ? source.socialCreator : source.onlineWebsite
            link = secureLink(social ? source.socialURL : source.onlineURL)
            content.source = link == nil ? named(name) : CookingDraft.optional(name)
            details.kind = "online"; details.name = clean(social ? source.socialDishName : source.onlineRecipeName, 200)
        case .sousChef:
            content.source = SourceChoice.sousChef.label; details.kind = "sousChef"
            details.personID = source.personID; details.person = source.person
        case .other: content.source = CookingDraft.optional(source.otherName) ?? source.type.label; details.kind = "other"; details.name = clean(source.otherName, 200)
        }
        // A link that belongs to another kind of source is kept until the choice changes.
        if source.choice == .online { content.externalURL = link }
        else if previous?.choice != source.choice { content.externalURL = nil }
        content.sourceDetails = details
    }
    /// How the Source reads in a details row; a plain line stays exactly as it was written.
    static func summary(_ source: DishSourceDraft) -> String {
        if source.isSousChef { return SourceChoice.sousChef.label + (source.person.map { separator + $0.handle } ?? "") }
        if source.type == .other, let name = CookingDraft.optional(source.otherName) { return name }
        if source.type == .onlineRecipe, CookingDraft.optional(source.onlineWebsite) == nil, let host = host(source.onlineURL) { return source.type.label + separator + host }
        return source.summary
    }
    static func host(_ link: String) -> String? {
        guard let host = secureLink(link).flatMap(URL.init(string:))?.host(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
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
        if text == SourceChoice.sousChef.label { return DishSourceDraft(sousChef: nil, id: nil) }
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
