import Foundation

enum Scaffolder {
    static let appSupportDir: URL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("SortItOut", isDirectory: true)

    static let legacyBaseItDir: URL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("BaseIt", isDirectory: true)

    static var templatesDir: URL {
        appSupportDir.appendingPathComponent("Templates", isDirectory: true)
    }

    static func templateURL(for starter: Starter, baseDir: URL = appSupportDir) -> URL {
        let safeFile = (starter.file as NSString).lastPathComponent
        return baseDir.appendingPathComponent("Templates/\(starter.id)/\(safeFile)")
    }

    static func removeTemplate(_ starter: Starter, baseDir: URL = appSupportDir) {
        let dir = baseDir.appendingPathComponent("Templates/\(starter.id)")
        try? FileManager.default.removeItem(at: dir)
    }

    /// Creates a project folder tree and copies/renames any attached starter files.
    /// Rolls back the newly created root directory if anything fails midway.
    static func generate(
        _ blueprint: Blueprint,
        name: String,
        in parent: URL,
        date: Date = Date(),
        dateFormat: String = DateFormatOption.isoDash.rawValue,
        templateBaseDir: URL = appSupportDir,
        fileManager: FileManager = .default
    ) throws -> (root: URL, firstStarter: URL?) {
        let rootName = NamingEngine.fill(blueprint.rootPattern, name: name, date: date, dateFormat: dateFormat)
        guard NamingEngine.isSafeSegment(name), NamingEngine.isSafeSegment(rootName) else {
            throw Problem(errorDescription: "Invalid name (no / or :, can't start with a dot).")
        }

        let root = parent.appendingPathComponent(rootName, isDirectory: true)
        if fileManager.fileExists(atPath: root.path) {
            throw Problem(errorDescription: "That folder already exists. Change the name.", existing: root)
        }

        func inside(_ rawPath: String) throws -> URL {
            let trimmed = rawPath.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { return root }
            let filled = NamingEngine.fill(trimmed, name: name, date: date, dateFormat: dateFormat)
            let parts = filled
                .split(separator: "/", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            for part in parts {
                guard NamingEngine.isSafeSegment(part) else {
                    throw Problem(errorDescription: "Invalid subfolder segment '\(part)' (no empty segments, :, or leading dot).")
                }
            }
            return parts.reduce(root) { $0.appendingPathComponent($1, isDirectory: true) }
        }

        var firstStarter: URL?
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        do {
            for line in blueprint.folderLines {
                try fileManager.createDirectory(at: try inside(line), withIntermediateDirectories: true)
            }
            for starter in blueprint.starters {
                let source = templateURL(for: starter, baseDir: templateBaseDir)
                guard fileManager.fileExists(atPath: source.path) else {
                    throw Problem(errorDescription: "Starter file '\(starter.file)' is missing.")
                }
                let dir = try inside(starter.folder)
                try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
                let newName = NamingEngine.fill(
                    starter.pattern.trimmingCharacters(in: .whitespaces),
                    name: name,
                    date: date,
                    dateFormat: dateFormat
                )
                guard NamingEngine.isSafeSegment(newName) else {
                    throw Problem(errorDescription: "Invalid starter file name '\(newName)'.")
                }
                let ext = (starter.file as NSString).pathExtension
                let target = dir.appendingPathComponent(ext.isEmpty ? newName : "\(newName).\(ext)")
                if fileManager.fileExists(atPath: target.path) {
                    throw Problem(errorDescription: "Duplicate starter file target: '\(target.lastPathComponent)'.")
                }
                try fileManager.copyItem(at: source, to: target)
                if firstStarter == nil { firstStarter = target }
            }
        } catch {
            try? fileManager.removeItem(at: root)
            throw error
        }

        return (root, firstStarter)
    }

    /// Reads a folder's nested directory structure (skipping hidden files and package bundles) into a Blueprint.
    static func captureFolderTree(from url: URL, fileManager: FileManager = .default) -> Blueprint? {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey]
        guard url.hasDirectoryPath,
              let enumerator = fileManager.enumerator(
                at: url,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants, .producesRelativePathURLs]
              ) else {
            return nil
        }

        var found: [String] = []
        for case let item as URL in enumerator {
            let values = try? item.resourceValues(forKeys: Set(keys))
            if values?.isDirectory == true && values?.isPackage != true {
                found.append(item.relativePath)
            }
        }

        // Auto-infer routing hints for standard creative folder names
        var routing: [String: String] = [:]
        for path in found {
            let lower = (path as NSString).lastPathComponent.lowercased()
            if routing[AssetCategory.footage.rawValue] == nil && lower.contains("footage") {
                routing[AssetCategory.footage.rawValue] = path
            } else if routing[AssetCategory.audio.rawValue] == nil && lower.contains("audio") {
                routing[AssetCategory.audio.rawValue] = path
            } else if routing[AssetCategory.graphics.rawValue] == nil && (lower.contains("graphic") || lower.contains("asset")) {
                routing[AssetCategory.graphics.rawValue] = path
            } else if routing[AssetCategory.references.rawValue] == nil && lower.contains("ref") {
                routing[AssetCategory.references.rawValue] = path
            }
        }

        return Blueprint(
            name: url.lastPathComponent,
            folders: found.sorted().joined(separator: "\n"),
            routing: routing
        )
    }

    /// Best-effort one-time migration from `~/Library/Application Support/BaseIt/`.
    static func migrateLegacyBaseItIfNeeded(
        blueprintsFile: URL,
        fileManager: FileManager = .default
    ) -> BlueprintData? {
        let legacyFile = legacyBaseItDir.appendingPathComponent("blueprints.json")
        guard !fileManager.fileExists(atPath: blueprintsFile.path),
              fileManager.fileExists(atPath: legacyFile.path),
              let data = try? Data(contentsOf: legacyFile),
              let decoded = try? JSONDecoder().decode(BlueprintData.self, from: data) else {
            return nil
        }

        // Copy starter template files into SortItOut's Templates directory
        let legacyTemplates = legacyBaseItDir.appendingPathComponent("Templates", isDirectory: true)
        if fileManager.fileExists(atPath: legacyTemplates.path) {
            try? fileManager.createDirectory(at: appSupportDir, withIntermediateDirectories: true)
            let destTemplates = templatesDir
            if !fileManager.fileExists(atPath: destTemplates.path) {
                try? fileManager.copyItem(at: legacyTemplates, to: destTemplates)
            }
        }
        return decoded
    }
}
