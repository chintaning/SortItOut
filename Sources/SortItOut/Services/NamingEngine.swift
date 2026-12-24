import Foundation

/// Shared token replacement, path validation, and collision-free versioning
/// used across both BaseIt (project scaffolding) and SortItOut (asset filing).
enum NamingEngine {
    static func formatDate(_ date: Date = Date(), format: String = DateFormatOption.isoDash.rawValue) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    /// Replaces `{DATE}`, `{YEAR}`, `{MONTH}`, and finally `{NAME}` (last to avoid token injection).
    static func fill(
        _ template: String,
        name: String,
        date: Date = Date(),
        dateFormat: String = DateFormatOption.isoDash.rawValue
    ) -> String {
        let formattedDate = formatDate(date, format: dateFormat)
        let year = formatDate(date, format: "yyyy")
        let month = formatDate(date, format: "MM")
        return template
            .replacingOccurrences(of: "{DATE}", with: formattedDate)
            .replacingOccurrences(of: "{YEAR}", with: year)
            .replacingOccurrences(of: "{MONTH}", with: month)
            .replacingOccurrences(of: "{NAME}", with: name)
    }

    /// Validates a single path segment (no empty, leading dot, slash, or colon).
    static func isSafeSegment(_ value: String) -> Bool {
        !value.isEmpty && !value.hasPrefix(".") && !value.contains("/") && !value.contains(":")
    }

    static func sanitizeFileComponent(_ value: String) -> String {
        let invalid = CharacterSet(charactersIn: "/:\\?*\"<>|")
        let parts = value.components(separatedBy: invalid).filter { !$0.isEmpty }
        let joined = parts.joined(separator: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? "Project" : joined
    }

    /// Builds a collision-free target URL, never overwriting existing files.
    static func uniqueTargetURL(
        for sourceFile: URL,
        in destinationFolder: URL,
        projectName: String,
        category: AssetCategory,
        rename: Bool,
        dateFormat: String = DateFormatOption.isoDash.rawValue,
        date: Date = Date(),
        fileManager: FileManager = .default
    ) -> URL {
        let originalName = sourceFile.deletingPathExtension().lastPathComponent
        let dateString = formatDate(date, format: dateFormat)
        let baseName = rename
            ? "\(sanitizeFileComponent(projectName))_\(category.rawValue)_\(dateString)"
            : originalName
        let ext = sourceFile.pathExtension.isEmpty ? "" : "." + sourceFile.pathExtension

        var version = 1
        var target = destinationFolder.appendingPathComponent(
            rename ? "\(baseName)_v01\(ext)" : "\(baseName)\(ext)"
        )

        while fileManager.fileExists(atPath: target.path) {
            version += 1
            target = destinationFolder.appendingPathComponent(
                baseName + String(format: "_v%02d", version) + ext
            )
        }

        return target
    }
}
