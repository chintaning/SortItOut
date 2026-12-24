import Foundation
import UniformTypeIdentifiers

enum AssetCategory: String, CaseIterable, Identifiable, Codable {
    case footage = "Footage"
    case audio = "Audio"
    case graphics = "Graphics"
    case references = "References"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .footage: return "film"
        case .audio: return "waveform"
        case .graphics: return "photo"
        case .references: return "doc"
        }
    }

    private static let videoExtensions: Set<String> = [
        "mp4", "mov", "m4v", "mkv", "avi", "wmv", "webm", "flv",
        "mxf", "braw", "r3d", "ari", "mts", "m2ts", "mpg", "mpeg", "prores", "gifv"
    ]

    private static let audioExtensions: Set<String> = [
        "wav", "mp3", "m4a", "aac", "aiff", "aif", "flac", "ogg", "opus", "wma", "caf"
    ]

    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "webp", "heic", "heif", "tif", "tiff",
        "bmp", "gif", "svg", "psd", "psb", "ai", "eps", "exr", "hdr", "tga", "dng", "cr2", "cr3", "nef", "arw"
    ]

    static func forFile(_ url: URL) -> AssetCategory {
        let ext = url.pathExtension.lowercased()
        if let type = UTType(filenameExtension: ext) {
            if type.conforms(to: .movie) || type.conforms(to: .video) {
                return .footage
            }
            if type.conforms(to: .audio) {
                return .audio
            }
            if type.conforms(to: .image) {
                return .graphics
            }
        }
        if videoExtensions.contains(ext) { return .footage }
        if audioExtensions.contains(ext) { return .audio }
        if imageExtensions.contains(ext) { return .graphics }
        return .references
    }
}

enum DateFormatOption: String, CaseIterable, Identifiable, Codable {
    case isoDash = "yyyy-MM-dd"
    case compact = "yyyyMMdd"
    case dayFirst = "dd-MM-yyyy"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .isoDash: return "2026-12-24"
        case .compact: return "20261224"
        case .dayFirst: return "24-12-2026"
        }
    }
}

struct PendingFile: Identifiable, Equatable {
    let url: URL
    let detectedCategory: AssetCategory
    var categoryOverride: AssetCategory?

    var id: URL { url }
    var filename: String { url.lastPathComponent }
    var effectiveCategory: AssetCategory { categoryOverride ?? detectedCategory }

    var formattedSize: String {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        guard let bytes = values?.fileSize, bytes > 0 else { return "" }
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    init(url: URL, categoryOverride: AssetCategory? = nil) {
        self.url = url
        self.detectedCategory = AssetCategory.forFile(url)
        self.categoryOverride = categoryOverride
    }
}

struct FolderEntry: Identifiable, Equatable {
    let url: URL
    let name: String
    let modifiedDate: Date
    let relativePath: String

    var id: URL { url }

    var parentBreadcrumb: String {
        let components = relativePath.split(separator: "/").dropLast()
        return components.joined(separator: " › ")
    }
}

enum SubfolderResolution: Equatable {
    case remembered(URL)
    case blueprint(URL)
    case matched(URL)
    case defaultNew(URL)

    var url: URL {
        switch self {
        case .remembered(let url), .blueprint(let url), .matched(let url), .defaultNew(let url):
            return url
        }
    }

    var folderName: String {
        url.lastPathComponent
    }

    var isExisting: Bool {
        switch self {
        case .remembered, .blueprint, .matched: return true
        case .defaultNew: return false
        }
    }
}

struct DropRecord: Identifiable, Codable, Equatable {
    let id: UUID
    let projectName: String
    let projectPath: String
    let copiedPaths: [String]
    let folders: [String]
    let timestamp: Date

    var copiedURLs: [URL] {
        copiedPaths.map { URL(fileURLWithPath: $0) }
    }

    var summaryText: String {
        let countLabel = copiedPaths.count == 1 ? "1 file" : "\(copiedPaths.count) files"
        let folderLabel = folders.joined(separator: ", ")
        return folderLabel.isEmpty ? countLabel : "\(countLabel) → \(folderLabel)"
    }
}

struct CreatedProjectRecord: Identifiable, Codable, Equatable {
    let id: UUID
    let projectName: String
    let projectPath: String
    let blueprintName: String
    let starterPath: String?
    let timestamp: Date

    var projectURL: URL {
        URL(fileURLWithPath: projectPath, isDirectory: true)
    }

    var starterURL: URL? {
        starterPath.map { URL(fileURLWithPath: $0) }
    }
}
