import AppKit
import Carbon
import SwiftUI

func pickPath(folders: Bool) -> URL? {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = folders
    panel.canChooseFiles = !folders
    panel.allowsMultipleSelection = false
    NSApp.activate(ignoringOtherApps: true)
    return panel.runModal() == .OK ? panel.url : nil
}

func keyName(for event: NSEvent) -> String {
    switch Int(event.keyCode) {
    case kVK_Space: return "Space"
    case kVK_Return: return "↩"
    case kVK_Tab: return "⇥"
    case kVK_Delete: return "⌫"
    case kVK_ForwardDelete: return "⌦"
    case kVK_LeftArrow: return "←"
    case kVK_RightArrow: return "→"
    case kVK_UpArrow: return "↑"
    case kVK_DownArrow: return "↓"
    case kVK_Home: return "Home"
    case kVK_End: return "End"
    case kVK_PageUp: return "PgUp"
    case kVK_PageDown: return "PgDn"
    case kVK_F1: return "F1"
    case kVK_F2: return "F2"
    case kVK_F3: return "F3"
    case kVK_F4: return "F4"
    case kVK_F5: return "F5"
    case kVK_F6: return "F6"
    case kVK_F7: return "F7"
    case kVK_F8: return "F8"
    case kVK_F9: return "F9"
    case kVK_F10: return "F10"
    case kVK_F11: return "F11"
    case kVK_F12: return "F12"
    default: return (event.charactersIgnoringModifiers ?? "?").uppercased()
    }
}

struct HotkeyRecorder: View {
    @ObservedObject var store: Store
    @State private var monitor: Any?
    @State private var observers: [NSObjectProtocol] = []

    var body: some View {
        Button(monitor == nil ? store.blueprintData.hotkey.label : "Press keys… (Esc cancels)") {
            guard monitor == nil else { return }
            HotkeyCenter.unregister()
            let nc = NotificationCenter.default
            observers = [
                nc.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { _ in
                    Task { @MainActor in stop() }
                },
                nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in
                    Task { @MainActor in stop() }
                }
            ]
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                let flags = event.modifierFlags
                if event.keyCode != 53 { // Esc
                    guard !flags.intersection([.command, .control, .option]).isEmpty else { return nil }
                    var mods = 0
                    var label = ""
                    if flags.contains(.control) { mods |= controlKey; label += "⌃" }
                    if flags.contains(.option) { mods |= optionKey; label += "⌥" }
                    if flags.contains(.shift) { mods |= shiftKey; label += "⇧" }
                    if flags.contains(.command) { mods |= cmdKey; label += "⌘" }
                    let updated = Hotkey(
                        code: UInt32(event.keyCode),
                        mods: UInt32(mods),
                        label: label + keyName(for: event)
                    )
                    if HotkeyCenter.register(updated) {
                        store.blueprintData.hotkey = updated
                        store.hotkeyError = ""
                        stop(restore: false)
                        return nil
                    } else {
                        store.hotkeyError = "Could not register \(updated.label) (may be used by another app)."
                    }
                }
                stop()
                return nil
            }
        }
        .onDisappear { stop() }
    }

    private func stop(restore: Bool = true) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        if restore { _ = HotkeyCenter.register(store.blueprintData.hotkey) }
    }
}
