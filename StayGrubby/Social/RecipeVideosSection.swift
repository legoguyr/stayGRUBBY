import SwiftUI

/// Lets a Recipe's owner change its videos; readers get the section without it.
struct RecipeVideoEditing {
    var recipeTitle: String
    /// The Recipe's own Source link, offered first when it is already a video.
    var sourceLink: String?
    /// Returns what to tell the person if it couldn't be saved.
    var save: @MainActor ([RecipeVideo]) async -> String?
}

/// Videos on the shared Recipe page, between the actions and Ingredients. Rows are plain text: nothing is
/// fetched from a video service until a row is tapped.
struct RecipeVideosSection: View {
    let videos: [RecipeVideo]
    var editing: RecipeVideoEditing? = nil
    @Environment(\.featureFlags) private var flags
    @State private var watching: RecipeVideo?
    @State private var adding = false
    @State private var removing: RecipeVideo?
    @State private var busy = false
    @State private var failure: String?
    private var playable: [RecipeVideo] { videos.filter { $0.known != nil } }
    var body: some View {
        if flags.isOn(.recipeVideos), !playable.isEmpty || editing != nil {
            VStack(alignment: .leading, spacing: SGTheme.Space.compact) {
                SGSectionHeader(title: "Videos") {
                    if editing != nil, videos.count < RecipeVideo.limit {
                        Button("Add Video") { adding = true }
                            .font(SGTheme.TypeRole.secondary.weight(.semibold)).foregroundStyle(SGTheme.ColorToken.accent)
                            .frame(minHeight: SGTheme.Size.minimumTap).contentShape(Rectangle()).buttonStyle(.plain)
                            .disabled(busy).accessibilityIdentifier("recipe-video-add")
                    }
                }
                if playable.isEmpty {
                    Text("Add a YouTube, TikTok or Instagram video that helps you cook this.")
                        .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                ForEach(playable, id: \.self) { video in
                    HStack(spacing: 0) {
                        Button { watching = video } label: { RecipeVideoRow(title: video.name, detail: video.detail, tall: video.isTall) }
                            .buttonStyle(.plain).accessibilityHint("Plays the video").accessibilityIdentifier("recipe-video-\(video.id)")
                        if editing != nil {
                            Menu { Button("Remove Video", systemImage: "trash", role: .destructive) { removing = video } }
                                label: { Image(systemName: "ellipsis").frame(width: SGTheme.Size.minimumTap, height: SGTheme.Size.minimumTap).contentShape(Rectangle()) }
                                .tint(.secondary).disabled(busy).accessibilityLabel("Options for \(video.name)").accessibilityIdentifier("recipe-video-options-\(video.id)")
                        }
                    }
                    Divider().accessibilityHidden(true)
                }
                if let failure { Text(failure).font(SGTheme.TypeRole.secondary).foregroundStyle(SGTheme.ColorToken.destructive).accessibilityIdentifier("recipe-video-failure") }
            }
            .sheet(item: $watching) { RecipeVideoWatchView(video: $0).presentationDetents($0.isTall ? [.large] : [.medium, .large]) }
            .sheet(isPresented: $adding) { if let editing { AddRecipeVideoView(existing: videos, editing: editing) } }
            .confirmationDialog("Remove this video?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { video in
                Button("Remove Video", role: .destructive) { Task { await remove(video) } }.accessibilityIdentifier("recipe-video-remove-confirm")
            } message: { _ in Text("It comes off this Recipe. The video itself isn’t changed.") }
        }
    }
    private func remove(_ video: RecipeVideo) async {
        guard let editing else { return }; busy = true; defer { busy = false }
        failure = await editing.save(videos.filter { !$0.isSame(video) })
    }
}

/// One video, in the Recipe and in YouTube's results.
struct RecipeVideoRow: View {
    let title: String
    let detail: String
    var tall = false
    var picture: URL? = nil
    var body: some View {
        HStack(spacing: SGTheme.Space.small) {
            ZStack {
                SGTheme.ColorToken.elevatedSurface
                if let picture { AsyncImage(url: picture) { $0.resizable().scaledToFill() } placeholder: { Color.clear } }
                Image(systemName: "play.fill").foregroundStyle(picture == nil ? SGTheme.ColorToken.primaryText : .white).shadow(radius: picture == nil ? 0 : 3)
            }
            .frame(width: picture == nil ? 64 : 104, height: picture == nil ? 48 : 58).clipShape(RoundedRectangle(cornerRadius: SGTheme.Radius.field)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(SGTheme.TypeRole.body.weight(.semibold)).foregroundStyle(SGTheme.ColorToken.primaryText).lineLimit(3)
                if !detail.isEmpty { Text(detail).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).lineLimit(2) }
            }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, SGTheme.Space.xSmall).frame(minHeight: SGTheme.Size.minimumTap).contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}

/// Add a Video: paste a link from any of the three services, or search YouTube.
struct AddRecipeVideoView: View {
    let existing: [RecipeVideo]
    let editing: RecipeVideoEditing
    @Environment(\.dismiss) private var dismiss
    @Environment(\.recipeVideoFinder) private var finder
    @State private var link = ""
    @State private var query = ""
    @State private var results: [YouTubeVideo]?
    @State private var chosen: RecipeVideo?
    @State private var title = ""
    @State private var previewing = false
    @State private var busy = false
    @State private var saving = false
    @State private var message: String?
    @State private var searchMessage: String?
    /// The Recipe may already link to a video as its Source.
    private var source: String? {
        guard let link = editing.sourceLink else { return nil }
        switch RecipeVideoLink.read(link) {
        case .video(let video): return existing.contains(where: video.isSame) ? nil : link
        case .short: return link
        case .unsupported: return nil
        }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: SGTheme.Space.large) {
                    if let chosen { review(chosen) } else { picker }
                }.padding(SGTheme.Space.medium).frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively).background(SGTheme.ColorToken.background)
            .navigationTitle("Add a Video").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if chosen == nil { Button("Cancel") { dismiss() } }
                    else { Button("Back") { chosen = nil; previewing = false; message = nil }.disabled(saving).accessibilityIdentifier("recipe-video-back") }
                }
                if chosen != nil {
                    ToolbarItem(placement: .confirmationAction) { Button("Add") { Task { await add() } }.disabled(saving).accessibilityIdentifier("recipe-video-save") }
                }
            }
            .interactiveDismissDisabled(saving)
        }.onAppear { if query.isEmpty { query = editing.recipeTitle } }
    }
    @ViewBuilder private var picker: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.small) {
            SGSectionHeader(title: "Have a link?")
            Text("YouTube, TikTok or Instagram. Open the video, tap Share, then Copy Link.")
                .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: SGTheme.Space.small) {
                TextField("Video link", text: $link).font(SGTheme.TypeRole.body).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.go).onSubmit { Task { await open(link) } }.sgField().accessibilityIdentifier("recipe-video-link")
                // Apple's own Paste button reads the clipboard only when tapped, with no permission alert.
                PasteButton(payloadType: String.self) { values in
                    guard let text = values.first else { return }
                    Task { @MainActor in link = String(text.prefix(2000)); await open(link) }
                }.buttonBorderShape(.roundedRectangle(radius: SGTheme.Radius.field)).tint(SGTheme.ColorToken.buttonAccent)
            }
            if !link.isEmpty {
                Button { Task { await open(link) } } label: { Text(busy ? "Checking…" : "Use This Link").frame(maxWidth: .infinity) }
                    .buttonStyle(SGButtonStyle(prominent: true)).disabled(busy).accessibilityIdentifier("recipe-video-use-link")
            }
            if let source, link.isEmpty {
                Button { Task { await open(source) } } label: { RecipeVideoRow(title: "Use this Recipe’s own link", detail: URL(string: source)?.host() ?? "") }
                    .buttonStyle(.plain).disabled(busy).accessibilityIdentifier("recipe-video-use-source")
            }
            if let message { Text(message).font(SGTheme.TypeRole.secondary).foregroundStyle(SGTheme.ColorToken.destructive).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("recipe-video-message") }
        }
        VStack(alignment: .leading, spacing: SGTheme.Space.small) {
            SGSectionHeader(title: "Find one on YouTube")
            // Searches run on tap, not while typing: YouTube gives the whole app 100 a day.
            SGSearchField(placeholder: "Search YouTube", text: $query, identifier: "recipe-video-search").onSubmit { Task { await search() } }
            Button { Task { await search() } } label: { Text("Search YouTube").frame(maxWidth: .infinity) }
                .buttonStyle(SGButtonStyle()).disabled(busy || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty).accessibilityIdentifier("recipe-video-search-run")
            if let searchMessage { Text(searchMessage).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("recipe-video-search-message") }
            if busy { SGLoadingState(label: "Looking") }
            else if let results {
                if results.isEmpty { Text("Nothing found. Try fewer words.").font(SGTheme.TypeRole.body).foregroundStyle(.secondary) }
                ForEach(results) { result in
                    Button { choose(result.video) } label: {
                        RecipeVideoRow(title: result.title, detail: [result.creator, result.length].compactMap { $0 }.joined(separator: " · "), picture: result.picture)
                    }.buttonStyle(.plain).accessibilityIdentifier("recipe-video-result-\(result.id)")
                    Divider().accessibilityHidden(true)
                }
                if !results.isEmpty { RecipeVideoTerms(video: RecipeVideo(.youtube, "")) }
            }
        }
    }
    @ViewBuilder private func review(_ video: RecipeVideo) -> some View {
        if previewing {
            RecipeVideoPlayer(video: video).frame(maxHeight: 460).frame(maxWidth: .infinity)
        } else {
            Button { previewing = true } label: { RecipeVideoRow(title: video.title ?? "\(video.known?.name ?? "") video", detail: [video.known?.name, video.creator].compactMap { $0 }.joined(separator: " · ")) }
                .buttonStyle(.plain).accessibilityHint("Plays it here").accessibilityIdentifier("recipe-video-preview")
            Text("Tap to watch it first.").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
        }
        // YouTube's own titles stay as they are; the other two don't give one.
        if video.known != .youtube {
            VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                Text("Name this video (optional)").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                TextField("How to fry the eggplant", text: $title).font(SGTheme.TypeRole.body).sgField().accessibilityIdentifier("recipe-video-title")
            }
        }
        Text("Anyone who can see this Recipe can watch it.").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
        RecipeVideoTerms(video: video)
        if let message { Text(message).font(SGTheme.TypeRole.secondary).foregroundStyle(SGTheme.ColorToken.destructive).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("recipe-video-message") }
    }
    private func choose(_ video: RecipeVideo) {
        guard !existing.contains(where: video.isSame) else { message = "That video is already on this Recipe."; return }
        message = nil; title = ""; previewing = false; chosen = video
    }
    private func open(_ text: String) async {
        guard let finder, !busy else { return }; busy = true; message = nil; defer { busy = false }
        do { choose(try await finder.video(from: text)) }
        catch is CancellationError {} catch { message = (error as? RecipeVideoError ?? .connection).message }
    }
    private func search() async {
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let finder, !busy, !words.isEmpty else { return }; busy = true; searchMessage = nil; defer { busy = false }
        do { results = try await finder.youTube(.search(words)).filter(\.playable) }
        catch is CancellationError {} catch { results = nil; searchMessage = (error as? RecipeVideoError ?? .connection).message }
    }
    private func add() async {
        guard var video = chosen, !saving else { return }; saving = true; message = nil; defer { saving = false }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { video.title = String(name.prefix(120)) }
        if let failure = await editing.save(existing + [video]) { message = failure } else { dismiss() }
    }
}
