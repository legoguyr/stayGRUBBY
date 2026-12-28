import PhotosUI
import SwiftUI
import UIKit

struct CookingPhotoEditor: View {
    @Binding var draft: CookingDraft
    @State private var loading = false

    var body: some View {
        let hasPhoto = draft.hasPhoto
        VStack(alignment: .leading, spacing: SGTheme.Space.small) {
            DishPhoto(media: draft.removeExistingPhoto ? nil : draft.existingPhoto,
                      prepared: draft.pendingPhoto, name: draft.cleanDishName.isEmpty ? "dish" : draft.cleanDishName)
                .frame(maxWidth: .infinity).frame(height: hasPhoto ? SGTheme.Size.editorPhotoHeight : SGTheme.Size.placeholderHeight)
                .clipShape(RoundedRectangle(cornerRadius: SGTheme.Radius.card, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: SGTheme.Radius.card, style: .continuous)
                        .stroke(SGTheme.ColorToken.border)
                }
            if draft.existingPhotoCount > 1 {
                Label("Cover photo · \(draft.existingPhotoCount) photos in this cook", systemImage: "square.stack")
                    .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                    .accessibilityIdentifier("cook-photo-collection")
            }
            SGPhotoControls(hasPhoto: hasPhoto, chooseIdentifier: "cook-photo-choose", removeIdentifier: "cook-photo-remove", loading: $loading,
                            prepare: { try LocalPhotoStore.prepare(data: $0) }, use: { draft.usePhoto($0) }) {
                draft.pendingPhoto = nil
                draft.removeExistingPhoto = true
            }
        }
    }
}
