import Foundation

/// Beta-editable product selections. Persisted enum codes remain stable.
nonisolated enum CookingProductOptions {
    static let courseTitle = "Course"
    static let courses = DishCategory.allCases
    /// User-facing Dietary choices, each group alphabetical. Presentation only:
    /// persisted DietaryTag codes and their stored order are unchanged.
    static let diets = alphabetical(DietaryTag.allCases.filter { !certificationTags.contains($0) })
    static let certifications = alphabetical(DietaryTag.allCases.filter { certificationTags.contains($0) })
    static let dietary = diets + certifications
    private static let certificationTags: Set<DietaryTag> = [.kosher, .halal]
    private static func alphabetical(_ tags: [DietaryTag]) -> [DietaryTag] {
        tags.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }
    static let allergens = Allergen.allCases
    static let allergenSafetyText = "Based on the allergens you’ve marked. Not marked contains does not mean allergen-free. Always verify ingredients for allergy safety."
    static let sources = SourceChoice.allCases.filter { $0 != .sousChef }
    /// A Recipe can also come from a Sous Chef.
    static let recipeSources = SourceChoice.allCases
}

/// The Source choices, in the order they are offered, over seven compatible persisted Source codes.
nonisolated enum SourceChoice: String, CaseIterable, Identifiable {
    case myOwn, cookbook, online, restaurant, friendFamily, sousChef, other
    var id: String { rawValue }
    var label: String {
        switch self {
        case .myOwn: "My Own"
        case .online: "Online"
        case .cookbook: "Cookbook"
        case .restaurant: "Restaurant"
        case .friendFamily: "Friend / Family"
        case .sousChef: "Sous Chef"
        case .other: "Other"
        }
    }
    var symbol: String {
        switch self {
        case .myOwn: "person"
        case .online: "globe"
        case .cookbook: "text.book.closed"
        case .restaurant: "fork.knife"
        case .friendFamily: "house"
        case .sousChef: "person.2"
        case .other: "text.bubble"
        }
    }
    var storedType: DishSourceType {
        switch self {
        case .myOwn: .original
        case .online: .onlineRecipe
        case .cookbook: .cookbook
        case .restaurant: .restaurant
        case .friendFamily: .friendFamily
        case .sousChef, .other: .other
        }
    }
    init(type: DishSourceType) {
        switch type {
        case .original: self = .myOwn
        case .onlineRecipe, .socialMedia: self = .online
        case .cookbook: self = .cookbook
        case .restaurant: self = .restaurant
        case .friendFamily: self = .friendFamily
        case .other: self = .other
        }
    }
}
