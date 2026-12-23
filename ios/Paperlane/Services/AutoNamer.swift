import Foundation

/// Suggests a document name from the OCR text + date (free). Pure + deterministic.
/// A lightweight, on-device taste of the Pro AI naming; falls back to a date stamp
/// when no usable text was recognized.
enum AutoNamer {
    static func suggest(ocrText: String, date: Date = .now) -> String {
        let firstLine = ocrText
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { $0.count >= 3 || $0.wholeMatch(of: /\p{Han}{2}/) != nil }
        let stamp = date.formatted(date: .abbreviated, time: .omitted)
        guard let line = firstLine else { return String(localized: "Scan \(stamp)") }
        let clipped = line.count > 40
            ? String(line.prefix(40)).trimmingCharacters(in: .whitespaces) + "…"
            : line
        return String(localized: "\(clipped) — \(stamp)")
    }
}
