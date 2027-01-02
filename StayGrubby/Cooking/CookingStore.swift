import Foundation
import SwiftData

@MainActor
enum CookingStore {
    enum StoreError: LocalizedError {
        case missingRanking, invalidDraft, missingItem, duplicateItem, incompleteSession
        var errorDescription: String? {
            switch self {
            case .missingRanking: "The saved cooking ranking could not be found. Your data has not been reset."
            case .invalidDraft: "Enter a Dish name and a cooked date for this cook."
            case .missingItem: "This cook is no longer available."
            case .duplicateItem: "This ranked item already has a cook."
            case .incompleteSession: "Finish the ranking questions before saving."
            }
        }
    }

    /// Additive, idempotent bridge. Never rewrites original item names, scores,
    /// comparison observations, or their timestamps; never combines legacy lists.
    @discardableResult
    static func prepare(context: ModelContext) throws -> RankingList {
        try SyncJournal.requireReady(context)
        let baseline = try SyncJournal.begin(context)
        do {
            let lists = try context.fetch(FetchDescriptor<RankingList>())
            let libraries = try context.fetch(FetchDescriptor<CookingLibrary>())
            let global: RankingList
            if let library = libraries.first(where: { $0.key == "local" }) {
                guard let existing = lists.first(where: { $0.id == library.globalRankingID }) else { throw StoreError.missingRanking }
                global = existing
            } else {
                // Preserve the largest established ranking; stable date/UUID tie breaks.
                if let existing = lists.sorted(by: {
                    if $0.items.count != $1.items.count { return $0.items.count > $1.items.count }
                    if $0.createdAt != $1.createdAt { return $0.createdAt < $1.createdAt }
                    return $0.id.uuidString < $1.id.uuidString
                }).first { global = existing }
                else { global = RankingList(name: "My Cooking"); context.insert(global) }
                context.insert(CookingLibrary(globalRankingID: global.id))
            }
            let attempts = try context.fetch(FetchDescriptor<CookingAttempt>())
            var linked = Set(attempts.map(\.rankedItemID))
            for item in try context.fetch(FetchDescriptor<RankedItem>()) where linked.insert(item.id).inserted {
                let dish = Dish(name: item.name, category: .other, createdAt: item.createdAt)
                let attempt = CookingAttempt(item: item, sequence: 1, category: .other, cookedAt: nil, legacy: true)
                context.insert(dish); context.insert(attempt)
                dish.attempts.append(attempt)
            }
            if context.hasChanges {
                try SyncJournal.stage(baseline, kind: "initialize", context: context)
                try context.save()
                SyncJournal.didCommit(context)
            }
            return global
        } catch { context.rollback(); throw error }
    }

    static func globalRanking(context: ModelContext) throws -> RankingList {
        let libraries = try context.fetch(FetchDescriptor<CookingLibrary>())
        guard let id = libraries.first(where: { $0.key == "local" })?.globalRankingID,
              let list = try context.fetch(FetchDescriptor<RankingList>()).first(where: { $0.id == id }) else { throw StoreError.missingRanking }
        return list
    }

    @discardableResult
    /// `newDishID` keeps an existing Dish identity (a Recipe's Dish that has no row yet).
    static func create(draft: CookingDraft, existingDish: Dish? = nil, newDishID: UUID? = nil, session: RankingEngine,
                       context: ModelContext, mediaDirectory: URL? = nil) throws -> CookingAttempt {
        guard !draft.cleanDishName.isEmpty, draft.cookedAt != nil, draft.validDishText else { throw StoreError.invalidDraft }
        guard session.isComplete else { throw StoreError.incompleteSession }
        let global = try globalRanking(context: context)
        let itemID = session.itemID
        guard try context.fetchCount(FetchDescriptor<RankedItem>(predicate: #Predicate { $0.id == itemID })) == 0
        else { throw StoreError.duplicateItem }
        guard session.orderedIDs.count == global.items.count,
              Set(session.orderedIDs) == Set(global.items.map(\.id)),
              existingDish == nil || existingDish!.attempts.isEmpty || existingDish!.attempts.contains(where: { $0.rankedItem?.list?.id == global.id })
        else { throw RankingStore.EvidenceError.invalidComparison }
        if let photo = draft.pendingPhoto { try requireNewPhoto(photo.id, context: context) }
        let baseline = try SyncJournal.begin(context)
        var writtenMedia: CookingMedia?
        do {
            let dish: Dish
            if let existingDish { dish = existingDish }
            else {
                dish = Dish(name: draft.cleanDishName, category: draft.category, id: newDishID ?? UUID())
                dish.cuisine = draft.cuisine
                context.insert(dish)
                DishSourceStore.apply(draft.source, to: dish, context: context)
            }
            dish.privateNotes = CookingDraft.optional(draft.privateNotes)
            if let labels = draft.collections { dish.collections = DishCollectionPolicy.normalized(labels) }
            let number = (dish.attempts.map(\.sequenceNumber).max() ?? 0) + 1
            let label = [dish.name, CookName.label(custom: draft.cleanTitle, sequence: number, siblingCount: dish.attempts.count + 1)]
                .compactMap { $0 }.joined(separator: " — ")
            let item = try RankingStore.stage(name: label, session: session, to: global, context: context)
            let attempt = CookingAttempt(item: item, sequence: number, category: draft.category, cookedAt: draft.cookedAt)
            context.insert(attempt)
            dish.attempts.append(attempt)
            apply(draft, to: attempt)
            attempt.tags = try tags(for: draft, context: context)
            refreshNameCaches(of: dish)
            if let photo = draft.pendingPhoto {
                let media = try LocalPhotoStore.write(photo, rootURL: mediaDirectory)
                writtenMedia = media
                context.insert(media)
                attempt.media.append(media)
            }
            try SyncJournal.stage(baseline, kind: "createCook", context: context)
            try context.save()
            SyncJournal.didCommit(context)
            return attempt
        } catch {
            if let writtenMedia { LocalPhotoStore.deleteFiles(for: writtenMedia, rootURL: mediaDirectory) }
            context.rollback(); throw error
        }
    }

    static func edit(_ attempt: CookingAttempt, draft: CookingDraft, context: ModelContext,
                     mediaDirectory: URL? = nil) throws {
        guard !draft.cleanDishName.isEmpty, draft.validDishText else { throw StoreError.invalidDraft }
        guard let dish = attempt.dish, attempt.rankedItem != nil else { throw StoreError.missingItem }
        let replacingPhoto = draft.pendingPhoto != nil || draft.removeExistingPhoto
        let oldCover = replacingPhoto ? attempt.primaryImage : nil
        let oldCoverOrder = oldCover?.sortOrder ?? 0
        let retiredFiles = oldCover.map { [($0.displayFilename, $0.thumbnailFilename)] } ?? []
        if let photo = draft.pendingPhoto { try requireNewPhoto(photo.id, context: context) }
        let baseline = try SyncJournal.begin(context)
        var writtenMedia: CookingMedia?
        do {
            let renamed = dish.name != draft.cleanDishName
            dish.name = draft.cleanDishName
            dish.cuisine = draft.cuisine
            dish.privateNotes = CookingDraft.optional(draft.privateNotes)
            if let labels = draft.collections { dish.collections = DishCollectionPolicy.normalized(labels) }
            DishSourceStore.apply(draft.source, to: dish, context: context)
            apply(draft, to: attempt)
            attempt.tags = try tags(for: draft, context: context)
            if replacingPhoto {
                if let oldCover {
                    attempt.media.removeAll { $0.id == oldCover.id }; context.delete(oldCover)
                }
                if let photo = draft.pendingPhoto {
                    let media = try LocalPhotoStore.write(photo, rootURL: mediaDirectory)
                    media.sortOrder = oldCoverOrder
                    writtenMedia = media
                    context.insert(media)
                    attempt.media.append(media)
                }
            }
            // Renaming the shared dish updates display caches only, never preference evidence.
            for sibling in dish.attempts where renamed || sibling.id == attempt.id {
                sibling.rankedItem?.name = sibling.displayName
                sibling.updatedAt = .now
            }
            try SyncJournal.stage(baseline, kind: "editCook", context: context)
            try context.save()
            SyncJournal.didCommit(context)
            for files in retiredFiles {
                LocalPhotoStore.deleteFiles(displayFilename: files.0, thumbnailFilename: files.1,
                                            rootURL: mediaDirectory)
            }
        } catch {
            if let writtenMedia { LocalPhotoStore.deleteFiles(for: writtenMedia, rootURL: mediaDirectory) }
            context.rollback(); throw error
        }
    }

    /// Deletes one cook; its Dish goes with its last cook.
    static func delete(_ attempt: CookingAttempt, context: ModelContext, mediaDirectory: URL? = nil) throws {
        guard attempt.rankedItem != nil else { throw StoreError.missingItem }
        let dish = attempt.dish
        try remove([attempt], kind: "deleteCook", context: context, mediaDirectory: mediaDirectory) {
            if let dish, dish.attempts.isEmpty { context.delete(dish) } else if let dish { refreshNameCaches(of: dish) }
        }
    }

    /// Deletes a Dish with every cook and all their ranking evidence, as one synced edit (January 2, 2027).
    /// Its Recipes are server-side: `DishDeletion` deletes those first.
    static func deleteDish(_ dish: Dish, context: ModelContext, mediaDirectory: URL? = nil) throws {
        try remove(dish.attempts, kind: "deleteDish", context: context, mediaDirectory: mediaDirectory) { context.delete(dish) }
    }

    private static func remove(_ attempts: [CookingAttempt], kind: String, context: ModelContext, mediaDirectory: URL?, finish: () -> Void) throws {
        let items = attempts.compactMap(\.rankedItem), itemIDs = Set(items.map(\.id))
        let lists = items.compactMap(\.list).reduce(into: [RankingList]()) { found, list in if !found.contains(where: { $0.id == list.id }) { found.append(list) } }
        let retiredFiles = attempts.flatMap { $0.media.map { ($0.displayFilename, $0.thumbnailFilename) } }
        let baseline = try SyncJournal.begin(context)
        do {
            // IDs in evidence are scalar values; explicitly remove every incident edge,
            // including repeated/tie/refinement observations before deleting the items.
            let observations = try context.fetch(FetchDescriptor<Comparison>()).filter { itemIDs.contains($0.firstItemID) || itemIDs.contains($0.secondItemID) }
            for observation in observations {
                observation.list?.comparisons.removeAll { $0.id == observation.id }
                context.delete(observation)
            }
            for list in lists { list.items.removeAll { itemIDs.contains($0.id) } }
            for attempt in attempts {
                attempt.dish?.attempts.removeAll { $0.id == attempt.id }
                attempt.tags = []
                context.delete(attempt)
            }
            for item in items { context.delete(item) }
            finish()
            for list in lists { try list.recompute() }
            try SyncJournal.stage(baseline, kind: kind, context: context)
            try context.save()
            SyncJournal.didCommit(context)
            for files in retiredFiles {
                LocalPhotoStore.deleteFiles(displayFilename: files.0, thumbnailFilename: files.1,
                                            rootURL: mediaDirectory)
            }
        } catch { context.rollback(); throw error }
    }

    static func rerank(_ attempt: CookingAttempt, evidence: [PreferenceEvidence], context: ModelContext, reaction: InitialReaction? = nil, reassessment: RankingAssessment? = nil, completionID: UUID = UUID()) throws {
        guard let item = attempt.rankedItem, let list = item.list else { throw StoreError.missingItem }
        guard evidence.allSatisfy({ $0.first == item.id || $0.second == item.id }) else { throw RankingStore.EvidenceError.invalidComparison }
        // The generic batch API appends and globally refits; no old evidence is removed.
        let completed = reaction.map { CompletedRankingReaction(id: completionID, completedAt: .now, reaction: $0, kind: .rerank) }
        try RankingStore.record(evidence, in: list, context: context, completedReaction: completed.map { (item, $0) }, reassessment: reassessment)
    }

    static func requireNewPhoto(_ id: UUID, context: ModelContext) throws {
        let identity = SyncReference(entity: .media, key: id.uuidString).identity
        guard try context.fetchCount(FetchDescriptor<CookingMedia>(predicate: #Predicate { $0.id == id })) == 0,
              try context.fetchCount(FetchDescriptor<SyncTombstone>(predicate: #Predicate { $0.key == identity })) == 0
        else { throw LocalPhotoStore.PhotoError.identityAlreadyUsed }
    }

    /// `RankedItem.name` is a display cache of `displayName`. Refreshing it when a sibling's
    /// "Version N" visibility changes touches no ID, strength, uncertainty or evidence.
    private static func refreshNameCaches(of dish: Dish) {
        for sibling in dish.attempts where sibling.rankedItem?.name != sibling.displayName {
            sibling.rankedItem?.name = sibling.displayName
        }
    }

    private static func apply(_ draft: CookingDraft, to attempt: CookingAttempt) {
        attempt.cookedAt = draft.cookedAt; attempt.versionTitle = draft.cleanTitle
        attempt.notes = CookingDraft.optional(draft.notes); attempt.category = draft.category
        if draft.shouldSavePublicDescription(for: attempt) { attempt.publicDescription = CookDescriptionPolicy.normalized(draft.publicDescription) }
        attempt.updatedAt = .now
    }

    private static func tags(for draft: CookingDraft, context: ModelContext) throws -> [CookingTag] {
        var existing = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<CookingTag>()).map { ($0.key, $0) })
        var result: [CookingTag] = []
        func append(_ kind: CookingTagKind, _ value: String, _ label: String) {
            let key = "\(kind.rawValue):\(value)"
            if let tag = existing[key] { result.append(tag) }
            else {
                let tag = CookingTag(kind: kind, value: value, label: label)
                context.insert(tag); existing[key] = tag; result.append(tag)
            }
        }
        for tag in draft.dietary.sorted(by: { $0.rawValue < $1.rawValue }) { append(.dietary, tag.rawValue, tag.label) }
        for tag in draft.allergy.sorted(by: { $0.rawValue < $1.rawValue }) { append(.allergy, tag.rawValue, tag.label) }
        for tag in draft.contains.sorted(by: { $0.rawValue < $1.rawValue }) { append(.contains, tag.rawValue, tag.label) }
        for label in TagNormalization.deduplicated(draft.customTags) { append(.custom, TagNormalization.key(label), label) }
        return result
    }
}
