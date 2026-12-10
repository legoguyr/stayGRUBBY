import Foundation
import SwiftData

/// Combine Dishes (DISH_ORGANIZATION_PLAN §4, owner decisions December 10, 2026): the owner says several
/// Dishes are really one — Mushroom, Butternut Squash and Pea Risotto become *Risotto*. One synced edit:
/// - every cook moves with its ID, ranked item, comparisons, photos, tags, notes, cooked date and Recipe-used
///   provenance (evidence keys on cooks / ranked items, never the Dish), so no rank or score changes;
/// - an unnamed cook takes its old Dish name as its Cook Name, so the difference stays visible (D2);
/// - Dish text fills empty fields, Private Notes and extra Sources are kept as notes, folders are unioned;
/// - the other Dishes are deleted (synced tombstones).
/// - Recipes stay with their cooks (§4a, D6): `recipes` maps a Dish to its Recipe, and every cook of that Dish
///   without a Recipe tie is tied to it. The caller moves each Recipe's home Dish on the server first.
/// Undo is in memory (D3).
@MainActor extension DishIdentityStore {
    enum CombineError: Error, Equatable {
        /// Fewer than two distinct Dishes, the survivor isn't one of them, or the name is empty.
        case invalid
        /// The combined folders would exceed `DishCollectionPolicy.maximumPerDish`.
        case tooManyFolders(Int)
    }

    /// Everything needed to put the Dishes back as they were (held in memory only; never stored or synced).
    struct CombineUndo {
        struct DishState {
            var name: String, categoryCode: String, createdAt: Date
            var publicDescription: String?, privateNotes: String?, cuisine: Cuisine?, collections: [String]
            /// The Source it had: moved to the survivor (`sourceID`) or dropped into notes (`draft`).
            var sourceID: UUID?, sourceDraft: DishSourceDraft?
            var cooks: [(id: UUID, sequence: Int)]
        }
        let survivorID: UUID
        let survivor: DishState
        let absorbed: [DishState]
        /// Cooks whose Cook Name the combine set, with the name it set (cleared on Undo only if unchanged).
        let assignedNames: [UUID: String]
        /// Cooks the combine tied to their old Dish's Recipe (cleared on Undo only if unchanged).
        let assignedRecipes: [UUID: UUID]
    }

    /// Combines `dishes` into `survivor`, renamed `name`. Returns what Undo needs.
    @discardableResult
    static func combine(_ dishes: [Dish], into survivor: Dish, named name: String, recipes: [UUID: UUID] = [:],
                        context: ModelContext) throws -> CombineUndo {
        var seen = Set<UUID>()
        let unique = dishes.filter { seen.insert($0.id).inserted }
        let absorbed = unique.filter { $0.id != survivor.id }
        let cleanName = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        guard unique.contains(where: { $0.id == survivor.id }), !absorbed.isEmpty, !cleanName.isEmpty else { throw CombineError.invalid }
        let folders = DishCollectionPolicy.normalized(unique.flatMap(\.collections))
        let wanted = Set(unique.flatMap(\.collections).map(DishCollectionPolicy.key)).count
        guard wanted <= DishCollectionPolicy.maximumPerDish else { throw CombineError.tooManyFolders(wanted) }

        func state(_ dish: Dish, sourceMoves: Bool) -> CombineUndo.DishState {
            .init(name: dish.name, categoryCode: dish.defaultCategoryCode, createdAt: dish.createdAt,
                  publicDescription: dish.publicDescription, privateNotes: dish.privateNotes, cuisine: dish.cuisine,
                  collections: dish.collections, sourceID: sourceMoves ? dish.source?.id : nil,
                  sourceDraft: sourceMoves ? nil : dish.source.map { DishSourceDraft(source: $0) },
                  cooks: dish.attempts.map { ($0.id, $0.sequenceNumber) })
        }
        let firstSourceOwner = survivor.source == nil ? absorbed.first { $0.source != nil }?.id : nil
        let survivorState = state(survivor, sourceMoves: true)
        let absorbedStates = absorbed.map { state($0, sourceMoves: $0.id == firstSourceOwner) }
        let newKey = DishCollectionPolicy.key(cleanName)

        let baseline = try SyncJournal.begin(context)
        do {
            var assigned: [UUID: String] = [:], tied: [UUID: UUID] = [:]
            for dish in unique {
                guard let recipe = recipes[dish.id] else { continue }
                for cook in dish.attempts where cook.recipeID == nil { cook.recipeID = recipe; cook.updatedAt = .now; tied[cook.id] = recipe }
            }
            // D2: an unnamed cook keeps its old Dish name as its Cook Name, unless that is the new name.
            for dish in unique {
                let oldName = dish.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard DishCollectionPolicy.key(oldName) != newKey, let label = CookName.normalized(oldName) else { continue }
                for cook in dish.attempts where CookName.normalized(cook.versionTitle) == nil {
                    cook.versionTitle = label; cook.updatedAt = .now; assigned[cook.id] = label
                }
            }
            let moving = absorbed.flatMap(\.attempts).sorted {
                ($0.cookedAt ?? $0.createdAt, $0.sequenceNumber, $0.id.uuidString) < ($1.cookedAt ?? $1.createdAt, $1.sequenceNumber, $1.id.uuidString)
            }
            var next = (survivor.attempts.map(\.sequenceNumber).max() ?? 0) + 1
            for cook in moving {
                cook.dish?.attempts.removeAll { $0.id == cook.id }
                cook.dish = survivor; survivor.attempts.append(cook)
                cook.sequenceNumber = next; next += 1; cook.updatedAt = .now
            }
            for dish in absorbed {
                if survivor.publicDescription == nil { survivor.publicDescription = dish.publicDescription }
                if survivor.cuisine == nil { survivor.cuisine = dish.cuisine }
                let keepsSource = survivor.source != nil && dish.source != nil
                survivor.privateNotes = mergedNotes(survivor.privateNotes, dish.privateNotes,
                                                    sourceLabel: dish.source?.summary, keepsSource: keepsSource)
                if survivor.source == nil, let moved = dish.source {
                    dish.source = nil; moved.dish = survivor; survivor.source = moved; moved.updatedAt = .now
                }
            }
            survivor.collections = folders
            survivor.name = cleanName
            for cook in survivor.attempts { cook.rankedItem?.name = cook.displayName }
            for dish in absorbed { context.delete(dish) }
            try SyncJournal.stage(baseline, kind: "combineDishes", context: context)
            try context.save()
            SyncJournal.didCommit(context)
            return CombineUndo(survivorID: survivor.id, survivor: survivorState, absorbed: absorbedStates, assignedNames: assigned, assignedRecipes: tied)
        } catch { context.rollback(); throw error }
    }

    /// Undoes a combine (D3): recreates each absorbed Dish (new internal ID) with its name, text, folders and
    /// Source, moves its cooks back with their original sequence numbers, restores the combined Dish, and clears
    /// only the Cook Names the combine set. Ranking order and scores never change. Returns the recreated Dishes.
    @discardableResult
    static func undoCombine(_ undo: CombineUndo, context: ModelContext) throws -> [Dish] {
        let survivorID = undo.survivorID
        guard let survivor = try context.fetch(FetchDescriptor<Dish>(predicate: #Predicate { $0.id == survivorID })).first
        else { throw CookingStore.StoreError.missingItem }
        let cooksByID = Dictionary(uniqueKeysWithValues: survivor.attempts.map { ($0.id, $0) })
        let baseline = try SyncJournal.begin(context)
        do {
            func restore(_ dish: Dish, _ state: CombineUndo.DishState) {
                dish.name = state.name; dish.publicDescription = state.publicDescription
                dish.privateNotes = state.privateNotes; dish.cuisine = state.cuisine; dish.collections = state.collections
            }
            var recreated: [Dish] = []
            for state in undo.absorbed {
                let dish = Dish(name: state.name, category: DishCategory(rawValue: state.categoryCode) ?? .other, createdAt: state.createdAt)
                restore(dish, state)
                context.insert(dish)
                if let id = state.sourceID, let moved = survivor.source, moved.id == id {
                    survivor.source = nil; moved.dish = dish; dish.source = moved; moved.updatedAt = .now
                } else if let draft = state.sourceDraft {
                    let source = DishSource(type: draft.type); draft.apply(to: source); source.dish = dish; dish.source = source
                    context.insert(source)
                }
                for (id, sequence) in state.cooks {
                    guard let cook = cooksByID[id], cook.dish?.id == survivor.id else { continue }
                    survivor.attempts.removeAll { $0.id == id }
                    cook.dish = dish; dish.attempts.append(cook)
                    cook.sequenceNumber = sequence; cook.updatedAt = .now
                }
                recreated.append(dish)
            }
            restore(survivor, undo.survivor)
            for dish in [survivor] + recreated {
                for cook in dish.attempts {
                    if let set = undo.assignedNames[cook.id], cook.versionTitle == set { cook.versionTitle = nil; cook.updatedAt = .now }
                    if let tie = undo.assignedRecipes[cook.id], cook.recipeID == tie { cook.recipeID = nil; cook.updatedAt = .now }
                    cook.rankedItem?.name = cook.displayName
                }
            }
            try SyncJournal.stage(baseline, kind: "undoCombineDishes", context: context)
            try context.save()
            SyncJournal.didCommit(context)
            return recreated
        } catch { context.rollback(); throw error }
    }
}
