import XCTest
@testable import SortItOut

final class FileRouterTests: XCTestCase {
    func testCategorization() {
        XCTAssertEqual(AssetCategory.forFile(URL(fileURLWithPath: "/tmp/clip.mp4")), .footage)
        XCTAssertEqual(AssetCategory.forFile(URL(fileURLWithPath: "/tmp/shot.mov")), .footage)
        XCTAssertEqual(AssetCategory.forFile(URL(fileURLWithPath: "/tmp/raw.mxf")), .footage)
        XCTAssertEqual(AssetCategory.forFile(URL(fileURLWithPath: "/tmp/vo.wav")), .audio)
        XCTAssertEqual(AssetCategory.forFile(URL(fileURLWithPath: "/tmp/music.mp3")), .audio)
        XCTAssertEqual(AssetCategory.forFile(URL(fileURLWithPath: "/tmp/logo.png")), .graphics)
        XCTAssertEqual(AssetCategory.forFile(URL(fileURLWithPath: "/tmp/frame.jpg")), .graphics)
        XCTAssertEqual(AssetCategory.forFile(URL(fileURLWithPath: "/tmp/plate.exr")), .graphics)
        XCTAssertEqual(AssetCategory.forFile(URL(fileURLWithPath: "/tmp/brief.pdf")), .references)
        XCTAssertEqual(AssetCategory.forFile(URL(fileURLWithPath: "/tmp/notes")), .references)
    }

    func testSubfolderResolutionPriority() {
        let project = URL(fileURLWithPath: "/tmp/TestProject", isDirectory: true)
        let numbered = project.appendingPathComponent("01_Footage", isDirectory: true)
        let custom = project.appendingPathComponent("RAW_MEDIA", isDirectory: true)
        let existing = [numbered, custom]

        // Token match picks 01_Footage
        XCTAssertEqual(
            FileRouter.resolveSubfolder(for: .footage, in: project, existingFolders: existing, rememberedName: nil),
            .matched(numbered)
        )

        // Remembered override takes precedence
        XCTAssertEqual(
            FileRouter.resolveSubfolder(for: .footage, in: project, existingFolders: existing, rememberedName: "RAW_MEDIA"),
            .remembered(custom)
        )

        // Unmatched category proposes default name
        XCTAssertEqual(
            FileRouter.resolveSubfolder(for: .audio, in: project, existingFolders: existing, rememberedName: nil),
            .defaultNew(project.appendingPathComponent("Audio", isDirectory: true))
        )
    }

    func testUniqueTargetVersioning() throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("SortItOutTests-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        let source = tempDir.appendingPathComponent("clip.mp4")
        try Data("video".utf8).write(to: source)

        let fixedDate = Date(timeIntervalSince1970: 1_766_448_000) // 2025-12-23 UTC
        let dest = tempDir.appendingPathComponent("Footage", isDirectory: true)
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)

        // Without rename, first target keeps original name
        let first = FileRouter.uniqueTargetURL(
            for: source,
            in: dest,
            projectName: "BrandFilm",
            category: .footage,
            rename: false,
            date: fixedDate,
            fileManager: fm
        )
        XCTAssertEqual(first.lastPathComponent, "clip.mp4")
        try Data("existing".utf8).write(to: first)

        // Second target bumps to _v02
        let second = FileRouter.uniqueTargetURL(
            for: source,
            in: dest,
            projectName: "BrandFilm",
            category: .footage,
            rename: false,
            date: fixedDate,
            fileManager: fm
        )
        XCTAssertEqual(second.lastPathComponent, "clip_v02.mp4")

        // With rename, starts at _v01
        let renamed1 = FileRouter.uniqueTargetURL(
            for: source,
            in: dest,
            projectName: "BrandFilm",
            category: .footage,
            rename: true,
            date: fixedDate,
            fileManager: fm
        )
        XCTAssertTrue(renamed1.lastPathComponent.hasPrefix("BrandFilm_Footage_"))
        XCTAssertTrue(renamed1.lastPathComponent.hasSuffix("_v01.mp4"))
        try Data("existing".utf8).write(to: renamed1)

        let renamed2 = FileRouter.uniqueTargetURL(
            for: source,
            in: dest,
            projectName: "BrandFilm",
            category: .footage,
            rename: true,
            date: fixedDate,
            fileManager: fm
        )
        XCTAssertTrue(renamed2.lastPathComponent.hasSuffix("_v02.mp4"))

        // Custom compact date format
        let compact = FileRouter.uniqueTargetURL(
            for: source,
            in: dest,
            projectName: "BrandFilm",
            category: .footage,
            rename: true,
            dateFormat: DateFormatOption.compact.rawValue,
            date: fixedDate,
            fileManager: fm
        )
        XCTAssertTrue(compact.lastPathComponent.contains("_20251223_v01.mp4"))
    }

    func testPendingFileCategoryOverride() {
        var file = PendingFile(url: URL(fileURLWithPath: "/tmp/storyboard.pdf"))
        XCTAssertEqual(file.detectedCategory, .references)
        XCTAssertEqual(file.effectiveCategory, .references)

        file.categoryOverride = .graphics
        XCTAssertEqual(file.effectiveCategory, .graphics)

        file.categoryOverride = nil
        XCTAssertEqual(file.effectiveCategory, .references)
    }

    func testRecencySorting() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("SortItOutRecency-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let oldFolder = root.appendingPathComponent("AlphaOld", isDirectory: true)
        let newFolder = root.appendingPathComponent("ZetaNew", isDirectory: true)
        try fm.createDirectory(at: oldFolder, withIntermediateDirectories: true)
        try fm.createDirectory(at: newFolder, withIntermediateDirectories: true)

        try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_700_000_000)], ofItemAtPath: oldFolder.path)
        try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_800_000_000)], ofItemAtPath: newFolder.path)

        let entries = FileRouter.folderEntries(in: root, fileManager: fm, sortByRecency: true)
        XCTAssertEqual(entries.map(\.name), ["ZetaNew", "AlphaOld"])
    }

    func testNestedFolderSearch() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("SortItOutNested-\(UUID().uuidString)", isDirectory: true)
        let deepMatch = root.appendingPathComponent("ClientA/2026/LaunchReel/02_Footage", isDirectory: true)
        let autoSave = root.appendingPathComponent("ClientA/2026/Adobe After Effects Auto-Save/Footage", isDirectory: true)
        try fm.createDirectory(at: deepMatch, withIntermediateDirectories: true)
        try fm.createDirectory(at: autoSave, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let results = FileRouter.searchNestedFolders(in: root, query: "Footage", maxDepth: 5, fileManager: fm)
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.name, "02_Footage")
        XCTAssertEqual(results.first?.parentBreadcrumb, "ClientA › 2026 › LaunchReel")
    }
}
