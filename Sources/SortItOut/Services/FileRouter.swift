import Foundation

enum FileRouter {
    private static let ignoredDirectoryNames: Set<String> = [
        ".git", ".svn", "node_modules", ".Trash", "__MACOSX",
        "Adobe After Effects Auto-Save", "Adobe Premiere Pro Auto-Save",
        "Adobe Premiere Pro Video Previews", "Adobe Premiere Pro Audio Previews",
        "Media Cache", "Media Cache Files", "Peak Files"
    ]

    /// Returns direct non-hidden subdirectories inside `url`, sorted alphabetically.
    static func folders(in url: URL, fileManager: FileManager = .default) -> [URL] {
        folderEntries(in: url, fileManager: fileManager, sortByRecency: false).map(\.url)
    }

    /// Returns direct non-hidden subdirectories inside `url`, sorted by most recently modified first.
    static func folderEntries(
        in url: URL,
        relativeTo base: URL? = nil,
        fileManager: FileManager = .default,
        sortByRecency: Bool = true
    ) -> [FolderEntry] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .contentModificationDateKey, .isPackageKey]
        let all = (try? fileManager.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: keys,
            options: .skipsHiddenFiles
        )) ?? []

        let basePath = (base ?? url).standardizedFileURL.path

        let entries = all.compactMap { item -> FolderEntry? in
            let values = try? item.resourceValues(forKeys: Set(keys))
            guard values?.isDirectory == true, values?.isPackage != true else { return nil }
            let name = item.lastPathComponent
            if ignoredDirectoryNames.contains(name) { return nil }
            let modified = values?.contentModificationDate ?? .distantPast
            let fullPath = item.standardizedFileURL.path
            let rel: String
            if fullPath.hasPrefix(basePath + "/") {
                rel = String(fullPath.dropFirst(basePath.count + 1))
            } else {
                rel = name
            }
            return FolderEntry(url: item, name: name, modifiedDate: modified, relativePath: rel)
        }

        if sortByRecency {
            return entries.sorted {
                if $0.modifiedDate != $1.modifiedDate {
                    return $0.modifiedDate > $1.modifiedDate
                }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }
        return entries.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    /// Recursively searches nested folders under `root` up to `maxDepth` levels, sorted by relevance and recency.
    static func searchNestedFolders(
        in root: URL,
        query: String,
        maxDepth: Int = 5,
        maxVisited: Int = 600,
        maxResults: Int = 40,
        fileManager: FileManager = .default
    ) -> [FolderEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let queryLower = trimmed.lowercased()

        let basePath = root.standardizedFileURL.path
        let keys: [URLResourceKey] = [.isDirectoryKey, .contentModificationDateKey, .isPackageKey]

        var queue: [(url: URL, depth: Int)] = [(root, 0)]
        var visited = 0
        var matches: [FolderEntry] = []

        while !queue.isEmpty && visited < maxVisited {
            let current = queue.removeFirst()
            guard current.depth < maxDepth else { continue }

            let children = (try? fileManager.contentsOfDirectory(
                at: current.url,
                includingPropertiesForKeys: keys,
                options: .skipsHiddenFiles
            )) ?? []

            for child in children {
                visited += 1
                if visited >= maxVisited { break }

                let values = try? child.resourceValues(forKeys: Set(keys))
                guard values?.isDirectory == true, values?.isPackage != true else { continue }

                let name = child.lastPathComponent
                if ignoredDirectoryNames.contains(name) { continue }

                if name.localizedCaseInsensitiveContains(trimmed) {
                    let modified = values?.contentModificationDate ?? .distantPast
                    let fullPath = child.standardizedFileURL.path
                    let rel = fullPath.hasPrefix(basePath + "/")
                        ? String(fullPath.dropFirst(basePath.count + 1))
                        : name
                    matches.append(FolderEntry(url: child, name: name, modifiedDate: modified, relativePath: rel))
                }

                if current.depth + 1 < maxDepth {
                    queue.append((child, current.depth + 1))
                }
            }
        }

        let sorted = matches.sorted { a, b in
            let aExact = a.name.lowercased() == queryLower
            let bExact = b.name.lowercased() == queryLower
            if aExact != bExact { return aExact }

            let aPrefix = a.name.lowercased().hasPrefix(queryLower)
            let bPrefix = b.name.lowercased().hasPrefix(queryLower)
            if aPrefix != bPrefix { return aPrefix }

            if a.modifiedDate != b.modifiedDate {
                return a.modifiedDate > b.modifiedDate
            }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }

        return Array(sorted.prefix(maxResults))
    }

    /// Resolves the destination subfolder for a category within a project.
    /// Order: remembered override -> blueprint routing map -> exact match -> token match -> default new folder.
    static func resolveSubfolder(
        for category: AssetCategory,
        in project: URL,
        existingFolders: [URL],
        rememberedName: String? = nil,
        blueprintRoute: String? = nil
    ) -> SubfolderResolution {
        if let rememberedName, !rememberedName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let trimmed = rememberedName.trimmingCharacters(in: .whitespacesAndNewlines)
            if let existing = existingFolders.first(where: { $0.lastPathComponent == trimmed }) {
                return .remembered(existing)
            }
            return .remembered(project.appendingPathComponent(trimmed, isDirectory: true))
        }

        if let blueprintRoute, !blueprintRoute.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let parts = blueprintRoute
                .split(separator: "/")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            if !parts.isEmpty {
                let url = parts.reduce(project) { $0.appendingPathComponent($1, isDirectory: true) }
                return .blueprint(url)
            }
        }

        let targetName = category.rawValue
        let targetLower = targetName.lowercased()

        // Exact case-insensitive match (e.g. "Footage")
        if let exact = existingFolders.first(where: {
            $0.lastPathComponent.caseInsensitiveCompare(targetName) == .orderedSame
        }) {
            return .matched(exact)
        }

        // Separate word/segment match (e.g. "01_Footage", "02-Audio", "Footage RAW")
        if let tokenMatch = existingFolders.first(where: { folder in
            let tokens = folder.lastPathComponent
                .lowercased()
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }
            return tokens.contains(targetLower)
        }) {
            return .matched(tokenMatch)
        }

        return .defaultNew(project.appendingPathComponent(targetName, isDirectory: true))
    }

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
        NamingEngine.uniqueTargetURL(
            for: sourceFile,
            in: destinationFolder,
            projectName: projectName,
            category: category,
            rename: rename,
            dateFormat: dateFormat,
            date: date,
            fileManager: fileManager
        )
    }

    static func sanitizeFileComponent(_ value: String) -> String {
        NamingEngine.sanitizeFileComponent(value)
    }
}
