import SwiftUI
import PhotosUI
import CryptoKit

nonisolated struct RecipePhotoDescriptor: Codable, Sendable {
    let id: UUID
    let path: String
    let sha256: String
    let ready: Bool
}
@MainActor enum RecipePhotoService {
    static func digest(_ bytes: Data) -> String { SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined() }
    static func upload(_ bytes: Data, id: UUID, request: SocialRequest, media: SocialMediaRequest) async throws -> UUID {
        guard SocialMediaRules.validJPEG(bytes) else { throw AccountFoundationError.invalidResolution }
        var payload = SocialPayload(); payload.assetID = id; payload.photoHash = digest(bytes); payload.photoBytes = bytes.count
        let descriptor = try JSONDecoder().decode(RecipePhotoDescriptor.self, from: await request("recipes", "prepare_photo", payload))
        guard descriptor.id == id, descriptor.sha256 == payload.photoHash, SocialMediaRules.validPath(descriptor.path) else { throw AccountFoundationError.invalidResolution }
        if !descriptor.ready { _ = try await media(.recipeUpload(path: descriptor.path, bytes: bytes)) }
        let restored = try await media(.recipeDownload(path: descriptor.path))
        guard digest(restored) == descriptor.sha256, SocialMediaRules.validJPEG(restored) else { throw AccountFoundationError.invalidResolution }
        _ = try await request("recipes", "complete_photo", payload)
        return id
    }
    static func descriptor(_ id: UUID, request: SocialRequest) async throws -> RecipePhotoDescriptor {
        let descriptor = try JSONDecoder().decode(RecipePhotoDescriptor.self, from: await request("recipes", "photo", .init(assetID: id)))
        guard descriptor.id == id, descriptor.ready, SocialMediaRules.validPath(descriptor.path) else { throw AccountFoundationError.invalidResolution }
        return descriptor
    }
    static func download(_ id: UUID, request: SocialRequest, media: SocialMediaRequest) async throws -> Data {
        let descriptor = try await descriptor(id, request: request)
        let bytes = try await media(.recipeDownload(path: descriptor.path))
        guard SocialMediaRules.validJPEG(bytes), digest(bytes) == descriptor.sha256 else { throw AccountFoundationError.invalidResolution }
        return bytes
    }
}
@MainActor enum RecipePhotoPolicy {
    /// The cook whose photo stands in when the Recipe has no photo of its own: the linked cook when it
    /// has a photo, else the Dish's representative cook (`dish` is always the viewer's own Dish). An exact
    /// link to a cook that was 86'd or has no photo no longer leaves an empty frame (MVP stabilization).
    static func fallbackCook(ownedPhoto: UUID?, cook: CookingAttempt?, dish: Dish?, exactLink: Bool) -> CookingAttempt? {
        guard ownedPhoto == nil else { return nil }
        if let cook, cook.primaryImage != nil { return cook }
        return dish?.cookbookRepresentativeCook ?? cook
    }
}
/// Recipe bytes take precedence; linked cook photography remains a read-only fallback, also shown
/// when the Recipe photo can't be fetched (never an empty frame when the Dish has a photo).
/// Recipe photo assets are immutable per ID (a replacement is a new asset), so verified bytes and the
/// decoded image are cached by asset ID in the account cache: no repeat RPC or download, no flash.
struct RecipePhoto: View {
    let id: UUID?
    var dish: Dish? = nil
    var name: String
    var cook: CookingAttempt? = nil
    var exactCookLink = false
    var preview: Data? = nil
    /// The frame this photo fills; a cook-photo fallback in a row thumbnail loads the thumbnail rendition.
    var role: SGPhotoRole = .hero
    /// Page heroes open the full-screen viewer; rows and links own their tap.
    private var opensViewer = false
    @Environment(\.socialRequest) private var request
    @Environment(\.socialMedia) private var media
    @Environment(\.accountContentCache) private var cache
    @State private var refresh = UUID()
    @State private var loaded: UIImage?
    @State private var loadedID: UUID?
    @State private var unavailable = false
    private var fallbackCook: CookingAttempt? { RecipePhotoPolicy.fallbackCook(ownedPhoto: unavailable ? nil : id, cook: cook, dish: dish, exactLink: exactCookLink) }
    static func cacheKey(_ id: UUID) -> String { "recipe-asset/\(id.uuidString.lowercased())" }
    private var image: UIImage? {
        if let preview { return UIImage(data: preview) }
        guard let id else { return nil }
        if loadedID == id, let loaded { return loaded }
        // Recently authorized and decoded: show it in the first frame.
        if let descriptor = cache?.recipePhotoDescriptor(id) {
            return AuthorizedRemoteImage.cachedImage(key: Self.cacheKey(id), action: .recipeDownload(path: descriptor.path), cache: cache)
        }
        return nil
    }
    init(id: UUID?, dish: Dish? = nil, name: String, cook: CookingAttempt? = nil, exactCookLink: Bool = false,
         preview: Data? = nil, role: SGPhotoRole = .hero) {
        self.id = id; self.dish = dish; self.name = name; self.cook = cook
        self.exactCookLink = exactCookLink; self.preview = preview; self.role = role
    }
    func openingViewer() -> RecipePhoto { var copy = self; copy.opensViewer = true; return copy }
    /// What the viewer shows: the Recipe's own photo already on screen, else the cook photo standing in for it.
    private var viewerItems: [SGPhotoViewerItem] {
        if let image { return [.image(image, label: name)] }
        return fallbackCook?.primaryImage.map { [.local($0, label: name)] } ?? []
    }
    var body: some View {
        if opensViewer { photo.sgOpensPhotoViewer { viewerItems } } else { photo }
    }
    private var photo: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else if id != nil && !unavailable { SGPhotoPlaceholder().overlay { ProgressView() } }
            else { CookbookPhoto(dish: dish, name: name, role: role, cook: fallbackCook) }
        }.clipped().accessibilityElement(children: .ignore).accessibilityLabel("Photo for \(name)")
            .accessibilityValue(image != nil ? "Recipe photo" : fallbackCook?.primaryImage != nil ? (exactCookLink || cook != nil ? "Linked cook photo" : "Dish family photo") : id != nil && !unavailable ? "Recipe photo loading" : "StayGrubby placeholder")
            .modifier(RemoteImageRefresh { clears in if clears { loaded = nil; loadedID = nil }; unavailable = false; refresh = UUID() })
            .task(id: "\(id?.uuidString ?? "")/\(refresh)") {
                unavailable = false
                if loadedID != id { loaded = nil; loadedID = nil }
                guard let id else { return }
                guard let request, let media else { unavailable = true; return }
                do {
                    let descriptor: RecipePhotoDescriptor
                    if let known = cache?.recipePhotoDescriptor(id) { descriptor = known }
                    else { descriptor = try await RecipePhotoService.descriptor(id, request: request); cache?.storeRecipePhotoDescriptor(descriptor) }
                    let image = try await AuthorizedRemoteImage.load(key: Self.cacheKey(id), action: .recipeDownload(path: descriptor.path),
                                                                     expectedHash: descriptor.sha256, cache: cache, media: media)
                    try Task.checkCancellation(); loaded = image; loadedID = id
                } catch is CancellationError {} catch { cache?.forgetRecipePhotoDescriptor(id); loaded = nil; loadedID = nil; unavailable = true }
            }
    }
}

struct RecipePhotoEditor: View {
    let id: UUID?
    var dish: Dish?
    var cook: CookingAttempt? = nil
    var exactCookLink = false
    let name: String
    @Binding var bytes: Data?
    @Binding var removed: Bool
    @Binding var assetID: UUID
    @Binding var loading: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.small) {
            RecipePhoto(id: removed ? nil : id, dish: dish, name: name, cook: cook, exactCookLink: exactCookLink, preview: bytes).frame(height: 200).clipShape(RoundedRectangle(cornerRadius: 16))
            #if DEBUG
            if DebugReviewConfiguration.current.storeID != nil && ProcessInfo.processInfo.arguments.contains("--recipe-photo-review") {
                Button("Use Test Recipe Photo") { bytes = SocialReview.avatarFixture; assetID = UUID(); removed = false }.accessibilityIdentifier("recipe-photo-fixture")
            }
            #endif
            SGPhotoControls(hasPhoto: bytes != nil || (!removed && id != nil), chooseIdentifier: "recipe-photo-choose", removeIdentifier: "recipe-photo-remove", loading: $loading,
                            prepare: { try LocalPhotoStore.prepare(data: $0).displayData },
                            use: { bytes = $0; assetID = UUID(); removed = false }) { bytes = nil; removed = true }
            Text("Recipe photos stay separate from your cook’s photos.").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary)
        }
    }
}
