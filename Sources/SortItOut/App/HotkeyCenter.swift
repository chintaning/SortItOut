import Carbon
import Foundation

/// Global hotkey via Carbon Event Manager (works without Accessibility permission).
enum HotkeyCenter {
    private static var ref: EventHotKeyRef?
    private static var installed = false
    static var action: () -> Void = {}

    static func register(_ key: Hotkey) -> Bool {
        if !installed {
            var type = EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard),
                eventKind: UInt32(kEventHotKeyPressed)
            )
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                HotkeyCenter.action()
                return noErr
            }, 1, &type, nil, nil)
            installed = true
        }
        unregister()
        let id = EventHotKeyID(signature: 0x5349_4F54, id: 1) // "SIOT"
        return RegisterEventHotKey(key.code, key.mods, id, GetApplicationEventTarget(), 0, &ref) == noErr
    }

    static func unregister() {
        if let existing = ref {
            UnregisterEventHotKey(existing)
        }
        ref = nil
    }
}
