import Foundation

enum FinderResult {
    case folder(URL)
    case none
    case permissionDenied
}

enum FinderBridge {
    /// Asks Finder for the POSIX path of the frontmost Finder window.
    static func activeFolder() -> FinderResult {
        let source = """
        tell application "Finder"
            if (count of Finder windows) is 0 then return ""
            return POSIX path of (target of front Finder window as alias)
        end tell
        """
        var error: NSDictionary?
        let path = NSAppleScript(source: source)?.executeAndReturnError(&error).stringValue ?? ""
        if let code = error?[NSAppleScript.errorNumber] as? Int, code == -1743 {
            return .permissionDenied
        }
        return path.isEmpty ? .none : .folder(URL(fileURLWithPath: path, isDirectory: true))
    }
}
