import SwiftUI

/// Settings › Storage (speed round 2, January 1, 2027): how much the app keeps on this phone to open
/// screens and photos quickly, and a button to clear it. Clearing removes only copies that can be downloaded
/// again (`AccountContentCache.clearSavedData`); your Dishes, cooks, Recipes, your own photos and anything
/// still syncing stay untouched.
struct SavedDataSection: View {
    @Environment(\.accountContentCache) private var cache
    @State private var bytes: Int?
    @State private var confirming = false
    @State private var cleared = false
    var body: some View {
        if let cache {
            Section {
                LabeledContent("Saved for speed", value: bytes.map(Self.format) ?? "…")
                    .accessibilityIdentifier("settings-saved-data-size")
                Button("Clear Saved Data", role: .destructive) { confirming = true }
                    .disabled(bytes == 0).accessibilityIdentifier("settings-clear-saved-data")
            } header: { Text("Storage") } footer: {
                Text(cleared ? "Cleared. Photos and screens download again as you open them."
                     : "Photos and screens from The Pass and Sous Chefs are kept on this phone so they open instantly (up to about 300 MB). Clearing never removes your Dishes, cooks, Recipes or your own photos.")
            }
            .task { bytes = cache.savedDataBytes }
            .confirmationDialog("Clear saved data?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Clear Saved Data", role: .destructive) {
                    cache.clearSavedData(); bytes = cache.savedDataBytes; cleared = true
                }
            } message: { Text("Saved photos and screens are removed from this phone and download again when you open them. Your Dishes, cooks, Recipes and photos aren’t affected.") }
        }
    }
    nonisolated static func format(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}
