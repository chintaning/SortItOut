import AppKit
import Combine
import Foundation
import ServiceManagement

struct SubfolderPickerContext: Identifiable, Equatable {
    let project: URL
    let categories: [AssetCategory]
    var id: String { project.path }
}

enum DestinationSource: String {
    case finder = "Finder"
    case pinned = "Pinned"
    case root = "Root"
    case custom = "Custom"
}

@MainActor
final class Store: ObservableObject {
    // MARK: - Shared Settings & SortItOut State

    @Published var root: URL? {
        didSet {
            UserDefaults.standard.set(root, forKey: Self.rootKey)
            if let root {
                blueprintData.defaultRoot = root.path
            }
            if currentFolder == nil || root != oldValue {
                currentFolder = root
            }
        }
    }
    @Published var currentFolder: URL?
    @Published var pinnedFolderPaths: [String] {
        didSet { UserDefaults.standard.set(pinnedFolderPaths, forKey: Self.pinnedKey) }
    }
    @Published var autoSortByType: Bool {
        didSet { UserDefaults.standard.set(autoSortByType, forKey: Self.autoSortKey) }
    }
    @Published var recent: [String] {
        didSet { UserDefaults.standard.set(recent, forKey: Self.recentKey) }
    }
    /// Remembered per-project subfolder overrides: `[projectName: [categoryRawValue: subfolderName]]`
    @Published var subfolderOverrides: [String: [String: String]] {
        didSet { UserDefaults.standard.set(subfolderOverrides, forKey: Self.overridesKey) }
    }
    /// Maps created project path -> Blueprint UUID string for exact routing when sorting assets
    @Published var projectBlueprints: [String: String] {
        didSet { UserDefaults.standard.set(projectBlueprints, forKey: Self.projectBlueprintsKey) }
    }
    @Published var dateFormat: DateFormatOption {
        didSet { UserDefaults.standard.set(dateFormat.rawValue, forKey: Self.dateFormatKey) }
    }
    @Published var history: [DropRecord] {
        didSet { persistDropHistory() }
    }
    @Published var createdHistory: [CreatedProjectRecord] {
        didSet { persistCreatedHistory() }
    }
    @Published var pendingFiles: [PendingFile] = []
    @Published var message = ""
    @Published var isErrorMessage = false
    @Published var lastCopies: [URL] = []
    @Published var pickerContext: SubfolderPickerContext?
    @Published var launchAtLogin = false
    @Published var launchAtLoginError: String?

    // MARK: - BaseIt / Create State

    @Published var blueprintData: BlueprintData {
        didSet { scheduleBlueprintSave() }
    }
    @Published var projectName = ""
    @Published var selectedBlueprintIndex = 0
    @Published var createDestination: URL
    @Published var createDestinationSource: DestinationSource = .root
    @Published var createMessage = ""
    @Published var existingProjectURL: URL?
    @Published var finderDenied = false
    @Published var hotkeyError = ""
    @Published var saveError = ""
    @Published var hudOpenCount = 0

    let files = FileManager.default
    static let blueprintsFile = Scaffolder.appSupportDir.appendingPathComponent("blueprints.json")
    private var saveWork: DispatchWorkItem?

    private static let rootKey = "root"
    private static let recentKey = "recent"
    private static let pinnedKey = "pinnedFolderPaths"
    private static let autoSortKey = "autoSortByType"
    private static let overridesKey = "subfolderOverrides"
    private static let projectBlueprintsKey = "projectBlueprints"
    private static let dateFormatKey = "dateFormat"
    private static let dropHistoryKey = "dropHistory"
    private static let createdHistoryKey = "createdProjectHistory"
    private static let maxHistoryCount = 12

    var pending: [URL] {
        pendingFiles.map(\.url)
    }

    init() {
        let savedRoot = UserDefaults.standard.url(forKey: Self.rootKey)
        self.root = savedRoot
        self.currentFolder = savedRoot
        self.pinnedFolderPaths = UserDefaults.standard.stringArray(forKey: Self.pinnedKey) ?? []
        if UserDefaults.standard.object(forKey: Self.autoSortKey) != nil {
            self.autoSortByType = UserDefaults.standard.bool(forKey: Self.autoSortKey)
        } else {
            self.autoSortByType = true
        }
        self.recent = UserDefaults.standard.stringArray(forKey: Self.recentKey) ?? []
        self.subfolderOverrides = (UserDefaults.standard.dictionary(forKey: Self.overridesKey) as? [String: [String: String]]) ?? [:]
        self.projectBlueprints = (UserDefaults.standard.dictionary(forKey: Self.projectBlueprintsKey) as? [String: String]) ?? [:]
        let storedFormat = UserDefaults.standard.string(forKey: Self.dateFormatKey) ?? DateFormatOption.isoDash.rawValue
        self.dateFormat = DateFormatOption(rawValue: storedFormat) ?? .isoDash
        self.history = Self.loadJSON(forKey: Self.dropHistoryKey) ?? []
        self.createdHistory = Self.loadJSON(forKey: Self.createdHistoryKey) ?? []

        // Load blueprints from SortItOut App Support, or migrate once from legacy BaseIt
        let loadedData: BlueprintData
        if let saved = try? Data(contentsOf: Self.blueprintsFile),
           let decoded = try? JSONDecoder().decode(BlueprintData.self, from: saved) {
            loadedData = decoded
        } else if let migrated = Scaffolder.migrateLegacyBaseItIfNeeded(blueprintsFile: Self.blueprintsFile) {
            loadedData = migrated
        } else {
            loadedData = BlueprintData()
        }

        var normalized = loadedData
        if normalized.blueprints.isEmpty {
            normalized.blueprints = [Blueprint()]
        }
        if let savedRoot {
            normalized.defaultRoot = savedRoot.path
        }
        self.blueprintData = normalized
        self.createDestination = savedRoot ?? URL(fileURLWithPath: normalized.defaultRoot, isDirectory: true)
        self.launchAtLogin = SMAppService.mainApp.status == .enabled

        // Ensure migrated blueprints are persisted to SortItOut's location
        if !files.fileExists(atPath: Self.blueprintsFile.path) {
            saveBlueprintsNow()
        }
    }

    // MARK: - Persistence (Blueprints)

    private func scheduleBlueprintSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.saveBlueprintsNow()
            }
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    func saveBlueprintsNow() {
        saveWork?.cancel()
        saveWork = nil
        do {
            try files.createDirectory(at: Scaffolder.appSupportDir, withIntermediateDirectories: true)
            let encoded = try JSONEncoder().encode(blueprintData)
            try encoded.write(to: Self.blueprintsFile, options: .atomic)
            if !saveError.isEmpty { saveError = "" }
        } catch {
            saveError = "Could not save blueprints: \(error.localizedDescription)"
        }
    }

    // MARK: - Root Folder & Navigation

    func chooseRoot() {
        let panel = NSOpenPanel()
        panel.title = "Choose Main Projects Folder"
        panel.prompt = "Choose"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let selected = panel.url {
            root = selected
            createDestination = selected
            message = "Projects folder set to \(selected.lastPathComponent)"
            isErrorMessage = false
        }
    }

    func openRootInFinder() {
        guard let root else { return }
        NSWorkspace.shared.open(root)
    }

    func folders(in url: URL) -> [URL] {
        FileRouter.folders(in: url, fileManager: files)
    }

    var activeFolder: URL? {
        currentFolder ?? root
    }

    var pinnedFolders: [URL] {
        pinnedFolderPaths
            .map { URL(fileURLWithPath: $0, isDirectory: true) }
            .filter { files.fileExists(atPath: $0.path) }
    }

    func isPinned(_ folder: URL) -> Bool {
        pinnedFolderPaths.contains(folder.standardizedFileURL.path)
    }

    func togglePin(_ folder: URL) {
        let path = folder.standardizedFileURL.path
        if let index = pinnedFolderPaths.firstIndex(of: path) {
            pinnedFolderPaths.remove(at: index)
        } else {
            pinnedFolderPaths.append(path)
        }
    }

    func navigate(to folder: URL) {
        currentFolder = folder
    }

    var breadcrumbItems: [URL] {
        guard let current = activeFolder else { return [] }
        guard let root else { return [current] }

        let rootPath = root.standardizedFileURL.path
        let currentPath = current.standardizedFileURL.path
        guard currentPath.hasPrefix(rootPath) else { return [current] }
        if currentPath == rootPath { return [root] }

        var items: [URL] = []
        var cursor = current.standardizedFileURL
        while cursor.path != rootPath && cursor.path.count > rootPath.count {
            items.append(cursor)
            cursor = cursor.deletingLastPathComponent()
        }
        items.append(root)
        return items.reversed()
    }

    func displayedFolderEntries(query: String) -> [FolderEntry] {
        guard let base = activeFolder else { return [] }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return FileRouter.folderEntries(in: base, relativeTo: root ?? base, fileManager: files, sortByRecency: true)
        }
        return FileRouter.searchNestedFolders(in: base, query: trimmed, fileManager: files)
    }

    // MARK: - Pending Queue

    func setPending(_ urls: [URL], append: Bool = false) {
        var existing = append ? pendingFiles : []
        for url in urls where url.isFileURL {
            if !existing.contains(where: { $0.url == url }) {
                existing.append(PendingFile(url: url))
            }
        }
        pendingFiles = existing
        pickerContext = nil
        message = ""
        isErrorMessage = false
    }

    func removePending(_ file: PendingFile) {
        pendingFiles.removeAll { $0.url == file.url }
    }

    func setCategoryOverride(_ category: AssetCategory?, for file: PendingFile) {
        guard let index = pendingFiles.firstIndex(where: { $0.url == file.url }) else { return }
        pendingFiles[index].categoryOverride = (category == pendingFiles[index].detectedCategory) ? nil : category
    }

    func clearPending() {
        pendingFiles = []
        pickerContext = nil
        message = ""
        isErrorMessage = false
    }

    var pendingCategories: [(category: AssetCategory, count: Int)] {
        var counts: [AssetCategory: Int] = [:]
        for file in pendingFiles {
            counts[file.effectiveCategory, default: 0] += 1
        }
        return AssetCategory.allCases.compactMap { category in
            guard let count = counts[category], count > 0 else { return nil }
            return (category, count)
        }
    }

    func renamePreviewSample(for projectName: String = "Project") -> String {
        let sample = pendingFiles.first
        let category = sample?.effectiveCategory ?? .footage
        let ext = sample.map { $0.url.pathExtension.isEmpty ? "" : ".\($0.url.pathExtension)" } ?? ".mp4"
        let dateString = NamingEngine.formatDate(Date(), format: dateFormat.rawValue)
        let safeProject = NamingEngine.sanitizeFileComponent(projectName)
        return "\(safeProject)_\(category.rawValue)_\(dateString)_v01\(ext)"
    }

    // MARK: - Subfolder Overrides & Blueprint Routing Bridge

    func rememberedSubfolder(for category: AssetCategory, in project: URL) -> String? {
        subfolderOverrides[project.lastPathComponent]?[category.rawValue]
    }

    func blueprint(for project: URL) -> Blueprint? {
        let path = project.standardizedFileURL.path
        guard let idString = projectBlueprints[path],
              let uuid = UUID(uuidString: idString) else {
            return nil
        }
        return blueprintData.blueprints.first(where: { $0.id == uuid })
    }

    func blueprintRoute(for category: AssetCategory, in project: URL) -> String? {
        blueprint(for: project)?.routedSubfolder(for: category)
    }

    func setRememberedSubfolder(_ folderName: String?, for category: AssetCategory, in project: URL) {
        let projectName = project.lastPathComponent
        var projectMap = subfolderOverrides[projectName] ?? [:]
        let trimmed = folderName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmed.isEmpty {
            projectMap[category.rawValue] = trimmed
        } else {
            projectMap.removeValue(forKey: category.rawValue)
        }
        if projectMap.isEmpty {
            subfolderOverrides.removeValue(forKey: projectName)
        } else {
            subfolderOverrides[projectName] = projectMap
        }
    }

    func removeOverride(projectName: String, categoryRaw: String) {
        var projectMap = subfolderOverrides[projectName] ?? [:]
        projectMap.removeValue(forKey: categoryRaw)
        if projectMap.isEmpty {
            subfolderOverrides.removeValue(forKey: projectName)
        } else {
            subfolderOverrides[projectName] = projectMap
        }
    }

    func clearOverrides(for projectName: String) {
        subfolderOverrides.removeValue(forKey: projectName)
    }

    var flattenedOverrides: [(id: String, project: String, category: String, folder: String)] {
        var result: [(id: String, project: String, category: String, folder: String)] = []
        for project in subfolderOverrides.keys.sorted() {
            let map = subfolderOverrides[project] ?? [:]
            for category in map.keys.sorted() {
                if let folder = map[category] {
                    result.append((id: "\(project)|\(category)", project: project, category: category, folder: folder))
                }
            }
        }
        return result
    }

    func resolution(for category: AssetCategory, in project: URL) -> SubfolderResolution {
        let existing = folders(in: project)
        return FileRouter.resolveSubfolder(
            for: category,
            in: project,
            existingFolders: existing,
            rememberedName: rememberedSubfolder(for: category, in: project),
            blueprintRoute: blueprintRoute(for: category, in: project)
        )
    }

    func handleProjectClick(_ project: URL, rename: Bool) {
        guard !pendingFiles.isEmpty else {
            navigate(to: project)
            return
        }

        if !autoSortByType {
            send(to: project, rename: rename)
            return
        }

        let existing = folders(in: project)
        let categories = pendingCategories.map(\.category)

        let unmatchedCategories = categories.filter { category in
            let res = FileRouter.resolveSubfolder(
                for: category,
                in: project,
                existingFolders: existing,
                rememberedName: rememberedSubfolder(for: category, in: project),
                blueprintRoute: blueprintRoute(for: category, in: project)
            )
            if case .defaultNew = res { return true }
            return false
        }

        if !unmatchedCategories.isEmpty && !existing.isEmpty {
            pickerContext = SubfolderPickerContext(project: project, categories: unmatchedCategories)
            return
        }

        send(to: project, rename: rename)
    }

    func openSubfolderPicker(for project: URL) {
        let categories = pendingFiles.isEmpty ? AssetCategory.allCases : pendingCategories.map(\.category)
        pickerContext = SubfolderPickerContext(project: project, categories: categories)
    }

    func applyPickerAndSend(
        project: URL,
        choices: [AssetCategory: String],
        remember: Bool,
        rename: Bool
    ) {
        if remember {
            for (category, folderName) in choices {
                setRememberedSubfolder(folderName, for: category, in: project)
            }
        }
        pickerContext = nil
        if !pendingFiles.isEmpty {
            send(to: project, rename: rename, oneTimeOverrides: remember ? [:] : choices)
        } else {
            message = "Saved subfolder choices for \(project.lastPathComponent)"
            isErrorMessage = false
        }
    }

    // MARK: - Copy & Undo

    func send(to project: URL, rename: Bool, oneTimeOverrides: [AssetCategory: String] = [:]) {
        guard !pendingFiles.isEmpty else { return }

        lastCopies = []
        var failed: [PendingFile] = []
        var usedFolders: Set<String> = []
        let existingFolders = folders(in: project)
        let now = Date()

        for pendingFile in pendingFiles {
            let category = pendingFile.effectiveCategory
            let folder: URL
            if autoSortByType || !oneTimeOverrides.isEmpty {
                let overrideName = oneTimeOverrides[category] ?? rememberedSubfolder(for: category, in: project)
                let resolved = FileRouter.resolveSubfolder(
                    for: category,
                    in: project,
                    existingFolders: existingFolders,
                    rememberedName: overrideName,
                    blueprintRoute: blueprintRoute(for: category, in: project)
                )
                folder = resolved.url
            } else {
                folder = project
            }

            let target = NamingEngine.uniqueTargetURL(
                for: pendingFile.url,
                in: folder,
                projectName: project.lastPathComponent,
                category: category,
                rename: rename,
                dateFormat: dateFormat.rawValue,
                date: now,
                fileManager: files
            )

            do {
                try files.createDirectory(at: folder, withIntermediateDirectories: true)
                try files.copyItem(at: pendingFile.url, to: target)
                lastCopies.append(target)
                usedFolders.insert(folder.lastPathComponent)
            } catch {
                failed.append(pendingFile)
            }
        }

        pendingFiles = failed
        pickerContext = nil

        let copiedCount = lastCopies.count
        let sortedFolders = usedFolders.sorted()
        let folderSummary = sortedFolders.joined(separator: ", ")

        if failed.isEmpty {
            message = "Copied \(copiedCount) to \(project.lastPathComponent) → \(folderSummary)"
            isErrorMessage = false
        } else {
            message = "Copied \(copiedCount), \(failed.count) failed"
            isErrorMessage = true
        }

        if copiedCount > 0 {
            recent = Array(([project.lastPathComponent] + recent.filter { $0 != project.lastPathComponent }).prefix(5))
            let record = DropRecord(
                id: UUID(),
                projectName: project.lastPathComponent,
                projectPath: project.path,
                copiedPaths: lastCopies.map(\.path),
                folders: sortedFolders,
                timestamp: now
            )
            history = Array(([record] + history).prefix(Self.maxHistoryCount))
        }
    }

    func undo() {
        guard !lastCopies.isEmpty else { return }
        var trashedCount = 0
        var remaining: [URL] = []
        let trashedSet = Set(lastCopies.map(\.path))

        for copy in lastCopies {
            if !files.fileExists(atPath: copy.path) { continue }
            do {
                try files.trashItem(at: copy, resultingItemURL: nil)
                trashedCount += 1
            } catch {
                remaining.append(copy)
            }
        }

        lastCopies = remaining
        if remaining.isEmpty {
            if let first = history.first, Set(first.copiedPaths) == trashedSet {
                history.removeFirst()
            }
            message = trashedCount == 1
                ? "Moved the last copy to Trash"
                : "Moved \(trashedCount) copies to Trash"
            isErrorMessage = false
        } else {
            message = "Moved \(trashedCount) to Trash, \(remaining.count) couldn't be removed"
            isErrorMessage = true
        }
    }

    // MARK: - Project Creation (BaseIt)

    func refreshCreateDestinationFromFinder() {
        let fallback = root ?? URL(fileURLWithPath: blueprintData.defaultRoot, isDirectory: true)
        switch FinderBridge.activeFolder() {
        case .folder(let url):
            createDestination = url
            createDestinationSource = isPinned(url) ? .pinned : .finder
            finderDenied = false
        case .none:
            createDestination = fallback
            createDestinationSource = .root
            finderDenied = false
        case .permissionDenied:
            createDestination = fallback
            createDestinationSource = .root
            finderDenied = true
        }
        createMessage = ""
        existingProjectURL = nil
        selectedBlueprintIndex = max(0, min(selectedBlueprintIndex, max(0, blueprintData.blueprints.count - 1)))
    }

    func setCreateDestination(_ url: URL, source: DestinationSource) {
        createDestination = url
        createDestinationSource = source
        finderDenied = false
    }

    @discardableResult
    func createProject() -> (root: URL, firstStarter: URL?)? {
        guard blueprintData.blueprints.indices.contains(selectedBlueprintIndex) else { return nil }
        let blueprint = blueprintData.blueprints[selectedBlueprintIndex]
        let trimmedName = projectName.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            let (projectRoot, starter) = try Scaffolder.generate(
                blueprint,
                name: trimmedName,
                in: createDestination,
                date: Date(),
                dateFormat: dateFormat.rawValue
            )

            // Record blueprint association so SortItOut routes assets using this blueprint's map!
            projectBlueprints[projectRoot.standardizedFileURL.path] = blueprint.id.uuidString

            let record = CreatedProjectRecord(
                id: UUID(),
                projectName: projectRoot.lastPathComponent,
                projectPath: projectRoot.path,
                blueprintName: blueprint.name,
                starterPath: starter?.path,
                timestamp: Date()
            )
            createdHistory = Array(([record] + createdHistory).prefix(Self.maxHistoryCount))

            createMessage = ""
            existingProjectURL = nil
            projectName = ""

            // Also navigate Sort browser right into the newly created project if it lives under root
            if let root, projectRoot.standardizedFileURL.path.hasPrefix(root.standardizedFileURL.path) {
                currentFolder = projectRoot
            }

            message = "Created \(projectRoot.lastPathComponent)"
            isErrorMessage = false

            if blueprintData.openStarter, let starter {
                NSWorkspace.shared.open(starter)
            } else {
                NSWorkspace.shared.activateFileViewerSelecting([projectRoot])
            }
            return (projectRoot, starter)
        } catch {
            createMessage = error.localizedDescription
            existingProjectURL = (error as? Problem)?.existing
            return nil
        }
    }

    // MARK: - Reveal & History

    func revealLastDrop() {
        guard !lastCopies.isEmpty else { return }
        let existing = lastCopies.filter { files.fileExists(atPath: $0.path) }
        guard !existing.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(existing)
    }

    func reveal(_ record: DropRecord) {
        let existing = record.copiedURLs.filter { files.fileExists(atPath: $0.path) }
        if !existing.isEmpty {
            NSWorkspace.shared.activateFileViewerSelecting(existing)
        } else {
            let projectURL = URL(fileURLWithPath: record.projectPath)
            if files.fileExists(atPath: projectURL.path) {
                NSWorkspace.shared.open(projectURL)
            }
        }
    }

    func reveal(_ record: CreatedProjectRecord) {
        if files.fileExists(atPath: record.projectPath) {
            NSWorkspace.shared.activateFileViewerSelecting([record.projectURL])
        }
    }

    func clearHistory() {
        history = []
        createdHistory = []
    }

    // MARK: - Launch at Login

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        } catch {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
            launchAtLoginError = "Move SortItOut.app to Applications to enable Launch at Login."
        }
    }

    // MARK: - UserDefaults JSON Helpers

    private func persistDropHistory() {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: Self.dropHistoryKey)
        }
    }

    private func persistCreatedHistory() {
        if let data = try? JSONEncoder().encode(createdHistory) {
            UserDefaults.standard.set(data, forKey: Self.createdHistoryKey)
        }
    }

    private static func loadJSON<T: Decodable>(forKey key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
