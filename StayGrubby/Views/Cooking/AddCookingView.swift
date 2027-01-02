import SwiftUI
import SwiftData

struct AddCookingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.cookingMediaRoot) private var mediaRoot
    @Environment(\.socialRequest) private var socialRequest
    @Environment(\.socialPublication) private var publication
    @Environment(\.sharedCooking) private var sharedCooking
    @Environment(\.recipeIntake) private var intake
    @Environment(\.scoreMilestoneScope) private var scope
    @Query private var attempts: [CookingAttempt]
    let list: RankingList
    let dish: Dish?
    /// A Recipe's Dish identity to use when this cook creates its Dish (Rank My Version).
    var newDishID: UUID? = nil
    /// Whether the result offers "Add a Recipe?" (the Dish has no Recipe). Nil: only a brand-new Dish
    /// ranked without a Recipe is known to have none.
    var offersRecipe: Bool? = nil
    let origin: SocialCookingClaim?
    /// Rank It from a tag: everything the tagger shared, filled in and editable (December 23, 2026).
    let tagged: TaggedPrefill?
    let onResultClose: () -> Void
    /// Rank a Dish: the owner chose an existing Dish instead of creating one (nil = open the picker).
    var chooseExisting: ((Dish?) -> Void)? = nil
    @State private var draft: CookingDraft
    @State private var sharing = CookingSharingSelection()
    @State private var sharingChoice: Bool?
    @State private var sharingUnavailable = false
    @State private var choosingReaction = false
    @State private var session: RankingEngine?
    @State private var error: String?
    @State private var savedAttempt: CookingAttempt?
    @State private var saving = false
    @State private var saveFailed = false
    @State private var completionSnapshot: RankingCompletionSnapshot?
    @State private var cookedWith = Set<UUID>()
    /// Rank a Dish → Recipe box (owner decision, December 16, 2026): the owner's text, the new Dish's planned
    /// identity (so the Recipe can join it once the cook is saved), and the background work for it.
    @State private var recipeText = ""
    @State private var recipeManual = false
    @State private var plannedDishID = UUID()
    @State private var intakeID: UUID?
    @State private var askingConsent = false
    /// Cancel with something entered asks first (owner, December 18, 2026).
    @State private var confirmingExit = false
    @State private var startingPoint = ""
    /// Rank It: whether the tagger's Recipe joins the new Dish (on by default).
    @State private var addsTaggedRecipe = true
    private var offersRecipeBox: Bool { dish == nil && origin == nil && socialRequest != nil && intake != nil }

    init(list: RankingList, dish: Dish? = nil, newDishID: UUID? = nil, offersRecipe: Bool? = nil, origin: SocialCookingClaim? = nil, tagged: TaggedPrefill? = nil, onResultClose: @escaping () -> Void = {}, chooseExisting: ((Dish?) -> Void)? = nil) {
        self.list = list; self.dish = dish; self.newDishID = newDishID; self.offersRecipe = offersRecipe; self.origin = origin; self.tagged = tagged; self.onResultClose = onResultClose
        self.chooseExisting = dish == nil && origin == nil ? chooseExisting : nil
        var initial = tagged?.draft ?? origin?.draft() ?? dish.map { CookingDraft(dish: $0) } ?? CookingDraft()
        // A Recipe claim can prefill this cook, but it does not replace the linked Dish's own text.
        if let dish {
            // One Dish identity: a Recipe-origin cook of an existing Dish keeps the Dish's name.
            initial.dishName = dish.name
            initial.privateNotes = dish.privateNotes ?? ""
        }
        _draft = State(initialValue: initial)
    }
    /// A lone unnamed first cook shows no "Version 1" (`CookName.label`); Cook Again on an
    /// existing Dish shows its fallback name. Presentation only.
    private var newVersionLabel: String? {
        draft.cleanTitle ?? (dish?.attempts.isEmpty ?? true ? nil : CookName.fallback(sequence: (dish?.attempts.map(\.sequenceNumber).max() ?? 0) + 1))
    }
    private var displayName: String {
        [draft.cleanDishName, newVersionLabel].compactMap { $0 }.joined(separator: " — ")
    }
    var body: some View {
        NavigationStack {
            Group {
                if let savedAttempt {
                    CookingRankingResultView(attempt: savedAttempt, event: completionSnapshot,
                                             onClose: { onResultClose(); dismiss() })
                        .modifier(BackgroundWorkToasts())
                    // The result is just the Dish and Share (owner, December 17, 2026). Posting, Sous Chef tags
                    // and the Recipe box finish in the background and confirm with a small app-wide toast.
                } else if let session {
                    if let opponent = list.items.first(where: { $0.id == session.nextOpponent }) {
                        let opponentAttempt = attempts.first { $0.rankedItemID == opponent.id }
                        ComparisonView(newName: draft.cleanDishName,
                                       existingName: opponentAttempt?.dish?.name ?? opponent.name,
                                       newVersion: newVersionLabel,
                                       existingVersion: opponentAttempt?.meaningfulVersionLabel,
                                       newPreparedPhoto: draft.pendingPhoto,
                                       existingPhoto: opponentAttempt?.primaryImage,
                                       canUndo: session.canUndo,
                                       onAnswer: { self.session?.answer($0) }, onUndo: { self.session?.undo() })
                    } else {
                        VStack(spacing: SGTheme.Space.medium) {
                            if !saveFailed { ProgressView("Finishing your cook…") }
                            else {
                                Text("Your cook hasn’t been saved yet.")
                                Button("Retry", action: save).buttonStyle(SGButtonStyle(prominent: true))
                            }
                        }
                    }
                } else if choosingReaction {
                    InitialReactionView(name: displayName) { reaction in
                        do {
                            session = RankingEngine(itemID: origin?.itemID ?? UUID(), orderedIDs: list.orderedItems.map(\.id), reaction: reaction, context: try list.rankingContext())
                        } catch { self.error = error.localizedDescription }
                    }
                } else {
                    CookingFormScroll(draft: $draft, existingDish: dish != nil, sharingSelection: socialRequest == nil ? nil : $sharing, cookedWith: socialRequest != nil && sharing.configured == true ? $cookedWith : nil,
                                      fallbackCookName: dish?.attempts.isEmpty ?? true ? nil : CookName.fallback(sequence: (dish?.attempts.map(\.sequenceNumber).max() ?? 0) + 1),
                                      chooseExisting: chooseExisting, recipeText: offersRecipeBox ? $recipeText : nil, recipeManual: offersRecipeBox ? $recipeManual : nil,
                                      tagged: tagged, addsTaggedRecipe: $addsTaggedRecipe)
                }
            }
            .navigationTitle(savedAttempt != nil ? "Ranking Result" : session == nil ? (tagged != nil ? "Rank a Dish" : origin?.kind == "recipe" || origin?.recipeSnapshot != nil ? "Rank My Version" : dish == nil ? "Rank a Dish" : "Cook Again") : "Rank this cook")
            .navigationBarTitleDisplayMode(.inline)
            .background(SGTheme.ColorToken.background)
            .toolbar {
                if savedAttempt == nil { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { if hasProgress { confirmingExit = true } else { dismiss() } }.accessibilityIdentifier("cook-cancel") } }
                if choosingReaction && session == nil {
                    ToolbarItem(placement: .confirmationAction) { Button("Edit Details") { choosingReaction = false; sharingChoice = nil; discardRecipe() } }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if savedAttempt == nil && !choosingReaction && session == nil {
                    Button(action: proceed) {
                        Text("Continue").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SGButtonStyle(prominent: true)).disabled(!draft.validForRanking)
                    .padding(SGTheme.Space.medium).background(SGTheme.ColorToken.background)
                }
            }
            .interactiveDismissDisabled(session != nil || hasProgress)
            .onAppear { if startingPoint.isEmpty { startingPoint = progressSignature } }
            .alert(exitTitle, isPresented: $confirmingExit) {
                Button("Discard", role: .destructive) { dismiss() }.accessibilityIdentifier("cook-discard")
                Button("Keep Editing", role: .cancel) {}
            } message: { Text("Your progress won’t be saved.") }
            .sheet(isPresented: $askingConsent) {
                RecipeIntakeConsentSheet(allow: { RecipeImportConsent.acknowledge(scope: scope); askingConsent = false; begin(formatsWithAI: true) },
                                         decline: { askingConsent = false; begin(formatsWithAI: false) })
            }
            .onDisappear { if savedAttempt == nil { discardRecipe() } }
            .task(id: session?.isComplete) { if session?.isComplete == true { save() } }
            .alert("Couldn't save cook", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("Retry", action: save)
                Button("Cancel", role: .cancel) { dismiss() }
            } message: { Text(error ?? "") }
        }
        .deferRemoteCookingUpdates()
        .task {
            guard let socialRequest else { return }
            do {
                let identity = try JSONDecoder().decode(SocialIdentity.self, from: await socialRequest("social_identity", "get", .init()))
                try Task.checkCancellation(); sharing.receive(identity)
            } catch is CancellationError { } catch { sharing.unavailable() }
        }
    }
    private var exitTitle: String { dish == nil && origin == nil ? "Discard this Dish?" : "Discard this cook?" }
    /// What the owner entered, compared with how the form opened (prefilled Dish details don't count).
    private var progressSignature: String {
        [draft.dishName, draft.versionTitle, draft.notes, draft.publicDescription, draft.privateNotes,
         String(describing: draft.cuisine), draft.category.rawValue, draft.dietary.map(\.rawValue).sorted().joined(separator: ","),
         draft.contains.map(\.rawValue).sorted().joined(separator: ","), draft.customTags.joined(separator: ","),
         String(draft.pendingPhoto != nil), String(draft.removeExistingPhoto), String(describing: draft.source),
         recipeText.trimmingCharacters(in: .whitespacesAndNewlines), cookedWith.map(\.uuidString).sorted().joined(separator: ","), String(addsTaggedRecipe)]
            .joined(separator: "\u{1F}")
    }
    /// Anything entered, or ranking already started.
    private var hasProgress: Bool {
        savedAttempt == nil && (choosingReaction || session != nil || (!startingPoint.isEmpty && progressSignature != startingPoint))
    }
    private var hasRecipeText: Bool { offersRecipeBox && !recipeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    /// Continue: straight to ranking. Recipe text starts formatting now; the existing one-time external-AI
    /// notice shows first if it hasn't been acknowledged.
    private func proceed() {
        guard hasRecipeText, !recipeManual else { begin(formatsWithAI: false); return }
        if RecipeImportConsent.acknowledged(scope: scope) { begin(formatsWithAI: true) } else { askingConsent = true }
    }
    private func begin(formatsWithAI: Bool) {
        discardRecipe()
        if hasRecipeText {
            intakeID = intake?.begin(dishID: plannedDishID, dishName: draft.cleanDishName, raw: recipeText, formatsWithAI: formatsWithAI)
        }
        if let recipe = tagged?.recipe, addsTaggedRecipe, dish == nil {
            intakeID = intake?.begin(dishID: plannedDishID, dishName: draft.cleanDishName, copy: recipe, of: tagged?.sourceRecipeID)
        }
        sharingChoice = sharing.selected; choosingReaction = true
    }
    private func discardRecipe() {
        if let intakeID { intake?.discard(intakeID) }
        intakeID = nil
    }

    private func save() {
        guard let session, session.isComplete, savedAttempt == nil, !saving else { return }
        saving = true; error = nil; saveFailed = false
        defer { saving = false }
        do {
            let before = RankingCompletionSnapshot.capture(from: list)
            if !cookedWith.isEmpty || origin != nil {
                guard let sharedCooking else { throw AccountFoundationError.accountNotResolved }
                try sharedCooking.record(itemID: session.itemID, participants: cookedWith.sorted { $0.uuidString < $1.uuidString }, originID: origin?.kind == "recipe" ? nil : origin?.id, recipeOriginID: origin?.recipeOriginID)
            }
            if sharingChoice == true {
                sharingUnavailable = publication?.record(itemID: session.itemID, includePhoto: draft.hasPhoto) != true
            } else {
                try publication?.cancelUnsavedCreation(session.itemID)
            }
            savedAttempt = try CookingStore.create(draft: draft, existingDish: dish, newDishID: newDishID ?? (dish == nil ? plannedDishID : nil), session: session, context: context, mediaDirectory: mediaRoot)
            if let intakeID, let saved = savedAttempt?.dish { intake?.cookSaved(intakeID, dishID: saved.id, dishName: saved.name, source: draft.source) }
            completionSnapshot = before
            if let savedAttempt { publication?.privateSaveFinished(savedAttempt) }
            publication?.retry()
            sharedCooking?.retry()
        }
        catch { saveFailed = true; self.error = error.localizedDescription }
    }
}
