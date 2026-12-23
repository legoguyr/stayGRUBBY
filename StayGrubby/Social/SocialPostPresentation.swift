import Foundation

nonisolated enum SocialPostPresentation {
    /// No ticking Text(date, style: .relative): age changes only on an ordinary view refresh.
    static func timestamp(_ date: Date, now: Date = .now, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let age = max(0, now.timeIntervalSince(date))
        if age < 60 { return "Just now" }
        if age < 3_600 { return "\(Int(age / 60)) min ago" }
        if age < 86_400 { return "\(Int(age / 3_600)) hr ago" }
        if age < 604_800 { let days = Int(age / 86_400); return "\(days) \(days == 1 ? "day" : "days") ago" }
        let formatter = DateFormatter(); formatter.locale = locale; formatter.calendar = calendar; formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate(calendar.component(.year, from: date) == calendar.component(.year, from: now) ? "MMMd" : "yMMMd")
        return formatter.string(from: date)
    }
    static func metadata(_ value: SharedCookingMetadata?) -> String? {
        let parts = [value?.course.flatMap { DishCategory(rawValue: $0)?.label }, value?.cuisine?.label]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " • ")
    }
    /// One secondary line under the Dish name: Cook Name, then course • cuisine. A Cook Name that only
    /// repeats the Dish name is left out (no repeated metadata).
    static func cookLine(_ post: SocialPost) -> String? {
        let cook = post.cookName
        let fold: (String) -> String = { $0.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).trimmingCharacters(in: .whitespacesAndNewlines) }
        let distinct = cook.flatMap { $0.isEmpty || fold($0) == fold(post.title) ? nil : $0 }
        let parts = [distinct, metadata(post.metadata)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
    /// "Cooked with …" or "Inspired by …" for a post's Shared Cooking provenance.
    static func provenance(_ value: SocialProvenance?) -> String? {
        guard let value else { return nil }
        if value.kind == "recreated" {
            let credits = remakeCredits(creator: value.creator, original: value.original)
            return credits.isEmpty ? nil : credits.map(\.text).joined(separator: " · ")
        }
        if let people = value.people, !people.isEmpty { return "Cooked with " + ListFormatter.localizedString(byJoining: people.map(\.displayName)) }
        return nil
    }
    nonisolated struct RemakeCredit: Identifiable {
        let text: String
        let person: SocialPerson
        let identifier: String
        var id: UUID { person.id }
    }
    /// The people a remake credits: who it was made from, then the first creator. One person is named once.
    static func remakeCredits(creator: SocialPerson?, original: SocialPerson?) -> [RemakeCredit] {
        var credits: [RemakeCredit] = []
        if let creator { credits.append(.init(text: "Inspired by \(creator.handle)", person: creator, identifier: "inspired-by")) }
        if let original, original.id != creator?.id { credits.append(.init(text: "Original by \(original.handle)", person: original, identifier: "original-by")) }
        return credits
    }
}
