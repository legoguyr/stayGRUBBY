import SwiftUI

nonisolated enum SocialSendContent: Equatable, Identifiable, Sendable {
    case recipe(UUID), post(UUID)
    var id: String { type + ":" + target.uuidString }
    var type: String { switch self { case .recipe: "recipe"; case .post: "post" } }
    var target: UUID { switch self { case .recipe(let id), .post(let id): id } }
    func payload(query: String = "", after: String? = nil, peer: UUID? = nil, origin: UUID? = nil) -> SocialPayload {
        var value = SocialPayload(); value.targetType = type; value.targetID = target
        value.query = query; value.afterUsername = after; value.peerID = peer; value.originID = origin
        return value
    }
}

struct SocialSendSheet: View {
    let content: SocialSendContent
    @Environment(\.socialRequest) private var request
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    /// Most-tagged first, but only among the people the server says can receive this.
    @State private var model = SousChefPickerModel()
    @State private var batch = SocialSendBatch()
    @State private var query = ""
    var body: some View {
        SousChefPicker(title: "Send to Sous Chefs", model: model, query: $query, showsPeople: !batch.complete, busy: batch.busy,
                       emptyMessage: "Only current Sous Chefs who already have access appear here.", rowIdentifier: "send-recipient", doneIdentifier: "social-send-done",
                       isSelected: { batch.selected[$0.id] != nil }, settled: { batch.delivered.contains($0.id) },
                       toggle: { batch.toggle($0) }, load: { await load(after: $0) }, done: { dismiss() }) {
            if batch.complete {
                Label("Sent", systemImage: "checkmark.circle.fill").accessibilityIdentifier("social-send-success")
                Text("Your Sous Chefs can open it from their New Ticket.").foregroundStyle(.secondary)
            }
        } footer: {
            if !batch.complete {
                VStack(spacing: SGTheme.Space.small) {
                    if !batch.selected.isEmpty { Text("\(batch.selected.count) selected").font(SGTheme.TypeRole.footnote) }
                    if !batch.failed.isEmpty {
                        Text("Couldn’t send to \(batch.failed.count). Retry or refresh Sous Chefs.").font(SGTheme.TypeRole.footnote).foregroundStyle(SGTheme.ColorToken.destructive).accessibilityIdentifier("social-send-error")
                        Button("Refresh Sous Chefs") { Task { batch.suspend(); await load() } }
                    }
                    Button(batch.busy ? "Sending…" : batch.failed.isEmpty ? "Send" : "Retry Unsent") { Task { await send() } }
                        .buttonStyle(SGButtonStyle(prominent: true)).disabled(batch.pending.isEmpty || batch.busy || model.loading || model.failed)
                        .accessibilityIdentifier("social-send-confirm")
                }.padding().frame(maxWidth: .infinity).background(SGTheme.ColorToken.background)
            }
        }
        .task(id: query) {
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            guard !batch.busy else { return }; await load()
        }
        .onChange(of: phase) { _, next in
            model.clear(); batch.suspend()
            if next == .active { Task { await load() } }
        }
        .onDisappear { model.cancel(); batch.suspend() }
        .interactiveDismissDisabled(batch.busy)
    }
    private func load(after: String? = nil) async {
        await model.load(after: after, request: request) { cursor in
            guard let request else { throw URLError(.userAuthenticationRequired) }
            var page = try JSONDecoder().decode(SocialPeoplePage.self, from: await request("social_send", "recipients", content.payload(query: query, after: cursor)))
            page.people.removeAll { $0.relationship != .friends }
            return page
        }
    }
    private func send() async {
        guard let request else { return }
        await batch.send(content: content, request: request)
    }
}
