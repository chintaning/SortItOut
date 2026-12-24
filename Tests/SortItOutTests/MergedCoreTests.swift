import XCTest
@testable import SortItOut

final class MergedCoreTests: XCTestCase {
    func testNamingEngineTokenSafetyAndValidation() {
        let fixedDate = Date(timeIntervalSince1970: 1_766_534_400) // 2025-12-24 UTC

        // {NAME} replaced last so tokens inside the project name are NOT expanded
        let result = NamingEngine.fill(
            "{YEAR}/{MONTH}/{DATE}_{NAME}",
            name: "Client_{YEAR}",
            date: fixedDate,
            dateFormat: DateFormatOption.isoDash.rawValue
        )
        XCTAssertTrue(result.hasSuffix("_Client_{YEAR}"))
        XCTAssertTrue(result.hasPrefix("2025/12/2025-12-24_"))

        XCTAssertTrue(NamingEngine.isSafeSegment("LaunchReel"))
        XCTAssertFalse(NamingEngine.isSafeSegment(""))
        XCTAssertFalse(NamingEngine.isSafeSegment(".hidden"))
        XCTAssertFalse(NamingEngine.isSafeSegment("a/b"))
        XCTAssertFalse(NamingEngine.isSafeSegment("a:b"))
    }

    func testBlueprintRoutingTakesPriorityOverFuzzyMatch() {
        let project = URL(fileURLWithPath: "/tmp/DemoProject", isDirectory: true)
        let fuzzyFolder = project.appendingPathComponent("99_Old_Footage", isDirectory: true)
        let bpFolder = project.appendingPathComponent("01_Footage", isDirectory: true)
        let existing = [fuzzyFolder]

        // Blueprint route wins over fuzzy match
        XCTAssertEqual(
            FileRouter.resolveSubfolder(
                for: .footage,
                in: project,
                existingFolders: existing,
                rememberedName: nil,
                blueprintRoute: "01_Footage"
            ),
            .blueprint(bpFolder)
        )

        // Remembered override still wins over blueprint route
        XCTAssertEqual(
            FileRouter.resolveSubfolder(
                for: .footage,
                in: project,
                existingFolders: existing,
                rememberedName: "Custom_Raw",
                blueprintRoute: "01_Footage"
            ),
            .remembered(project.appendingPathComponent("Custom_Raw", isDirectory: true))
        )
    }

    func testScaffolderGenerateAndStarterCopy() throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("SortItOutScaffolder-\(UUID().uuidString)", isDirectory: true)
        let parent = tempDir.appendingPathComponent("Projects", isDirectory: true)
        let templateBase = tempDir.appendingPathComponent("AppSupport", isDirectory: true)
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        let starter = Starter(file: "Template.aep", folder: "04_Project", pattern: "{NAME}_Main_v01")
        let starterSrc = Scaffolder.templateURL(for: starter, baseDir: templateBase)
        try fm.createDirectory(at: starterSrc.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("aep-bytes".utf8).write(to: starterSrc)

        let bp = Blueprint(
            name: "AE Motion",
            rootPattern: "{DATE}_{NAME}",
            folders: "01_Footage\n02_Audio\n03_Assets/References\n04_Project",
            starters: [starter]
        )

        let fixedDate = Date(timeIntervalSince1970: 1_766_534_400)
        let (root, firstStarter) = try Scaffolder.generate(
            bp,
            name: "LaunchFilm",
            in: parent,
            date: fixedDate,
            dateFormat: DateFormatOption.isoDash.rawValue,
            templateBaseDir: templateBase,
            fileManager: fm
        )

        XCTAssertTrue(fm.fileExists(atPath: root.appendingPathComponent("01_Footage").path))
        XCTAssertTrue(fm.fileExists(atPath: root.appendingPathComponent("03_Assets/References").path))
        XCTAssertEqual(firstStarter?.lastPathComponent, "LaunchFilm_Main_v01.aep")
        XCTAssertTrue(fm.fileExists(atPath: firstStarter!.path))

        // Duplicate project name fails safely without overwriting
        XCTAssertThrowsError(try Scaffolder.generate(
            bp,
            name: "LaunchFilm",
            in: parent,
            date: fixedDate,
            dateFormat: DateFormatOption.isoDash.rawValue,
            templateBaseDir: templateBase,
            fileManager: fm
        ))
    }

    func testScaffolderRollbackOnMissingStarter() throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("SortItOutRollback-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        let missingStarter = Starter(file: "Missing.aep", folder: "04_Project", pattern: "{NAME}_v01")
        let bp = Blueprint(
            name: "Broken",
            rootPattern: "{NAME}",
            folders: "01_Footage\n04_Project",
            starters: [missingStarter]
        )

        XCTAssertThrowsError(try Scaffolder.generate(
            bp,
            name: "ShouldRollback",
            in: tempDir,
            templateBaseDir: tempDir.appendingPathComponent("EmptyTemplates", isDirectory: true),
            fileManager: fm
        ))
        XCTAssertFalse(fm.fileExists(atPath: tempDir.appendingPathComponent("ShouldRollback").path))
    }
}
