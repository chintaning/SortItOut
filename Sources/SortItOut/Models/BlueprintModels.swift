import Carbon
import Foundation

struct Starter: Codable, Identifiable, Equatable {
    var id = UUID()
    var file: String
    var folder = ""
    var pattern = "{NAME}_v01"
}

struct Blueprint: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = "AE Motion"
    var rootPattern = "{DATE}_{NAME}"
    var folders = "01_Footage\n02_Audio\n03_Assets\n03_Assets/References\n04_Project\n05_Exports"
    var starters: [Starter] = []
    /// Optional explicit routing from AssetCategory.rawValue -> relative subfolder path inside the project.
    var routing: [String: String] = Blueprint.defaultRouting

    static let defaultRouting: [String: String] = [
        AssetCategory.footage.rawValue: "01_Footage",
        AssetCategory.audio.rawValue: "02_Audio",
        AssetCategory.graphics.rawValue: "03_Assets",
        AssetCategory.references.rawValue: "03_Assets/References"
    ]

    enum CodingKeys: String, CodingKey {
        case id, name, rootPattern, folders, starters, routing
    }

    init(
        id: UUID = UUID(),
        name: String = "AE Motion",
        rootPattern: String = "{DATE}_{NAME}",
        folders: String = "01_Footage\n02_Audio\n03_Assets\n03_Assets/References\n04_Project\n05_Exports",
        starters: [Starter] = [],
        routing: [String: String] = Blueprint.defaultRouting
    ) {
        self.id = id
        self.name = name
        self.rootPattern = rootPattern
        self.folders = folders
        self.starters = starters
        self.routing = routing
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Untitled"
        self.rootPattern = try container.decodeIfPresent(String.self, forKey: .rootPattern) ?? "{DATE}_{NAME}"
        self.folders = try container.decodeIfPresent(String.self, forKey: .folders) ?? ""
        self.starters = try container.decodeIfPresent([Starter].self, forKey: .starters) ?? []
        self.routing = try container.decodeIfPresent([String: String].self, forKey: .routing) ?? [:]
    }

    var folderLines: [String] {
        folders
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    func routedSubfolder(for category: AssetCategory) -> String? {
        let value = routing[category.rawValue]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }
}

struct Hotkey: Codable, Equatable {
    var code = UInt32(kVK_ANSI_N)
    var mods = UInt32(controlKey | optionKey)
    var label = "⌃⌥N"
}

struct BlueprintData: Codable {
    var blueprints: [Blueprint] = [Blueprint()]
    var hotkey = Hotkey()
    var defaultRoot = NSHomeDirectory() + "/Movies/Projects"
    var openStarter = false
}

struct Problem: LocalizedError {
    var errorDescription: String?
    var existing: URL? = nil
}
