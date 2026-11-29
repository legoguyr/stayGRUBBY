import Foundation

/// One resolver for a cook's user-facing name (FOOD_ARCHITECTURE §4.2).
///
/// The custom name is stored in the existing `versionTitle` / `version_title` field.
/// Without one, a cook shows the fallback "Cook N" from its stable `sequenceNumber`
/// (never renumbered). A lone unnamed cook shows no label. Names are labels only:
/// identity, ranking evidence and Recipe provenance key on IDs, never on this value.
nonisolated enum CookName {
    /// Matches the server limit for shared cook names (`social_posts.version_title`).
    static let maximumLength = 200

    /// Trims, collapses internal whitespace runs and bounds the length. Empty becomes nil,
    /// which returns the cook to its fallback name.
    static func normalized(_ value: String?) -> String? {
        guard let value else { return nil }
        let collapsed = value.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !collapsed.isEmpty else { return nil }
        return String(collapsed.prefix(maximumLength))
    }

    static func fallback(sequence: Int) -> String { "Cook \(sequence)" }

    /// Display form of a stored cook name. Posts written before November 29, 2026 (and the
    /// server's post snapshot) carry the old "Version N" fallback; it reads as "Cook N".
    /// Stored values are never rewritten.
    static func displayed(_ value: String?) -> String? {
        guard let value = normalized(value) else { return nil }
        let parts = value.split(separator: " ")
        if parts.count == 2, parts[0] == "Version", let n = Int(parts[1]), n > 0 { return fallback(sequence: n) }
        return value
    }

    /// The name shown wherever a cook needs a label, or nil for a lone unnamed first cook.
    static func label(custom: String?, sequence: Int, siblingCount: Int) -> String? {
        if let custom = normalized(custom) { return custom }
        return siblingCount > 1 || sequence > 1 ? fallback(sequence: sequence) : nil
    }

    /// The name with its fallback always shown, used as the Cook Name field placeholder.
    static func name(custom: String?, sequence: Int) -> String {
        normalized(custom) ?? fallback(sequence: sequence)
    }
}
