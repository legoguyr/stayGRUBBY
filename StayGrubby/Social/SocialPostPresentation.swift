import SwiftUI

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
        let parts = [distinctCookName(post), metadata(post.metadata)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
    /// The Cook Name, unless it only repeats the Dish name.
    static func distinctCookName(_ post: SocialPost) -> String? {
        let fold: (String) -> String = { $0.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).trimmingCharacters(in: .whitespacesAndNewlines) }
        return post.cookName.flatMap { $0.isEmpty || fold($0) == fold(post.title) ? nil : $0 }
    }
    /// Course and cuisine for the food page's facts line.
    static func facts(_ post: SocialPost) -> [String] {
        [post.metadata?.course.flatMap { DishCategory(rawValue: $0)?.label }, post.metadata?.cuisine?.label].compactMap { $0 }
    }
    /// The people tagged in a post, under its creator: "with Alex, Sam and Jo", or past three
    /// "with Alex and 4 other Sous Chefs". Names are emphasized; tapping lists everyone.
    static func taggedLine(_ people: [SocialPerson]) -> AttributedString {
        var names = people.map(\.displayName)
        if names.count > 3 { names = [names[0], "\(names.count - 1) other Sous Chefs"] }
        var line = AttributedString("with ")
        for (index, name) in names.enumerated() {
            if index > 0 { line += AttributedString(index == names.count - 1 ? " and " : ", ") }
            var part = AttributedString(name)
            part.inlinePresentationIntent = .stronglyEmphasized
            part.foregroundColor = .primary
            line += part
        }
        return line
    }
    /// A remake's credits; none for a cook that isn't one.
    static func remakeCredits(_ value: SocialProvenance?) -> [RemakeCredit] {
        value?.kind == "recreated" ? remakeCredits(creator: value?.creator, original: value?.original) : []
    }
    nonisolated struct RemakeCredit: Identifiable {
        let text: String
        let person: SocialPerson
        let identifier: String
        var id: UUID { person.id }
        var postID: UUID? { person.postID }
    }
    /// The people a remake credits: who it was made from, then the first creator. One person is named once.
    static func remakeCredits(creator: SocialPerson?, original: SocialPerson?) -> [RemakeCredit] {
        var credits: [RemakeCredit] = []
        if let creator { credits.append(.init(text: "Inspired by \(creator.handle)", person: creator, identifier: "inspired-by")) }
        if let original, original.id != creator?.id { credits.append(.init(text: "Original by \(original.handle)", person: original, identifier: "original-by")) }
        return credits
    }
}
