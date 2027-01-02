import PhotosUI
import SwiftUI

// The small shared controls (owner request, December 26, 2026): one loading problem, one Load More, one ⋯ menu
// order, one details row and one set of photo buttons, wherever each appears.

/// A part of a page that couldn't load: one plain sentence and Retry. Whole-page problems use `SGContentState`.
struct SGLoadFailure: View {
    let message: String
    /// Names the message (`<identifier>-error`) and the button (`<identifier>-retry`).
    let identifier: String
    var retry: () -> Void
    init(_ message: String, identifier: String, retry: @escaping () -> Void) {
        self.message = message; self.identifier = identifier; self.retry = retry
    }
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
            Text(message).font(SGTheme.TypeRole.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("\(identifier)-error")
            Button("Retry", action: retry).buttonStyle(SGButtonStyle(compact: true)).accessibilityIdentifier("\(identifier)-retry")
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The next page of any list.
struct SGLoadMore: View {
    var loading = false
    var identifier = "load-more"
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(loading ? "Loading…" : "Load More").frame(maxWidth: .infinity)
        }.buttonStyle(SGButtonStyle(compact: true)).disabled(loading).accessibilityIdentifier(identifier)
    }
}

/// Every ⋯ menu's contents in one order: edit, share, organize, then anything that removes, reports or blocks.
/// A menu leaves out the groups it doesn't have.
struct SGActionMenuItems<Edit: View, Share: View, Organize: View, Remove: View>: View {
    @ViewBuilder var edit: Edit
    @ViewBuilder var share: Share
    @ViewBuilder var organize: Organize
    @ViewBuilder var remove: Remove
    var body: some View {
        Section { edit }
        Section { share }
        Section { organize }
        Section { remove }
    }
}

/// Side by side at ordinary sizes, one under the other at accessibility text sizes, so a word is never squeezed
/// into a box too narrow for it (owner request, December 28, 2026). A `Spacer` between the parts is harmless.
struct SGWrapStack<Content: View>: View {
    var alignment: VerticalAlignment = .center
    var spacing: CGFloat = SGTheme.Space.small
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var textSize
    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing)) : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout { content }
    }
}

/// Chips that wrap onto the next line when a row is full.
nonisolated struct SGFlow: Layout {
    let spacing: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, arrange(subviews, width: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }
    private func arrange(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        return subviews.map { view in
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            defer { x += size.width + spacing; rowHeight = max(rowHeight, size.height) }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
}

private struct SGLineLimit: ViewModifier {
    let lines: Int
    @Environment(\.dynamicTypeSize) private var textSize
    func body(content: Content) -> some View { content.lineLimit(textSize.isAccessibilitySize ? nil : lines) }
}
extension View {
    /// Keeps lists tidy at ordinary sizes; at accessibility text sizes the text wraps instead of being cut off.
    func sgLineLimit(_ lines: Int) -> some View { modifier(SGLineLimit(lines: lines)) }
}

/// "Source   Cookbook · Zahav ›": one detail and its value.
struct SGDetailLabel: View {
    let title: String
    let value: String
    var symbol = "chevron.right"
    var body: some View {
        HStack(spacing: SGTheme.Space.small) {
            SGWrapStack(spacing: SGTheme.Space.xSmall) {
                Text(title).foregroundStyle(SGTheme.ColorToken.primaryText).layoutPriority(1) // wraps only when it must
                Text(value.isEmpty ? "None" : value).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: textAlignment).multilineTextAlignment(textSize.isAccessibilitySize ? .leading : .trailing)
            }
            Image(systemName: symbol).font(.caption.weight(.semibold)).foregroundStyle(.secondary).accessibilityHidden(true)
        }.frame(minHeight: SGTheme.Size.minimumTap).contentShape(Rectangle())
    }
    @Environment(\.dynamicTypeSize) private var textSize
    private var textAlignment: Alignment { textSize.isAccessibilitySize ? .leading : .trailing }
}

/// A detail that opens its editor.
struct SGDetailRow: View {
    let title: String
    let value: String
    var action: () -> Void
    var body: some View {
        Button(action: action) { SGDetailLabel(title: title, value: value) }.buttonStyle(.plain)
    }
}

/// Choose Photo / Replace Photo and Remove, for a cook, a Recipe and a profile. The picked image is prepared off
/// the main thread by the host's `prepare` (each keeps its own rules) and handed back once ready.
struct SGPhotoControls<Prepared: Sendable>: View {
    let hasPhoto: Bool
    var chooseIdentifier: String
    var removeIdentifier: String
    @Binding var loading: Bool
    let prepare: @Sendable (Data) throws -> Prepared
    let use: (Prepared) -> Void
    let remove: () -> Void
    @State private var selection: PhotosPickerItem?
    @State private var failed = false
    var body: some View {
        // Side by side when the words fit, otherwise one under the other (large text never breaks a word).
        ViewThatFits(in: .horizontal) {
            HStack(spacing: SGTheme.Space.small) { controls }
            VStack(alignment: .leading, spacing: SGTheme.Space.small) { controls }
        }
        .task(id: selection) {
            guard let selection else { return }
            loading = true; defer { loading = false }
            do {
                guard let data = try await selection.loadTransferable(type: Data.self) else { throw LocalPhotoStore.PhotoError.unreadableImage }
                let work = prepare
                let prepared = try await Task.detached { try work(data) }.value
                try Task.checkCancellation(); use(prepared)
            } catch is CancellationError {} catch { failed = true }
        }
        .alert("Couldn’t use that photo", isPresented: $failed) { Button("OK", role: .cancel) {} } message: { Text("Choose it again or try another image.") }
    }
    @ViewBuilder private var controls: some View {
        PhotosPicker(selection: $selection, matching: .images) {
            Label(hasPhoto ? "Replace Photo" : "Choose Photo", systemImage: hasPhoto ? "photo.badge.arrow.down" : "photo.badge.plus")
                .frame(minHeight: SGTheme.Size.minimumTap)
        }.buttonStyle(SGButtonStyle()).disabled(loading).accessibilityIdentifier(chooseIdentifier)
        if hasPhoto {
            Button("Remove", role: .destructive) { selection = nil; remove() }
                .buttonStyle(SGButtonStyle()).frame(minHeight: SGTheme.Size.minimumTap).accessibilityIdentifier(removeIdentifier)
        }
        if loading { ProgressView().accessibilityLabel("Preparing photo") }
    }
}
