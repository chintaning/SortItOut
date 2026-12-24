// SortItOut (merged with BaseIt) — macOS menu bar utility for creating projects and filing assets.
import AppKit
import SwiftUI

final class QuickCreatePanel: NSPanel {
    var store: Store!
    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            let count = store.blueprintData.blueprints.count
            switch event.keyCode {
            case 53: // Esc
                orderOut(nil)
                return
            case 125 where count > 0: // ↓
                store.selectedBlueprintIndex = (store.selectedBlueprintIndex + 1) % count
                return
            case 126 where count > 0: // ↑
                store.selectedBlueprintIndex = (store.selectedBlueprintIndex + count - 1) % count
                return
            default:
                break
            }
        }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command),
           let num = Int(event.charactersIgnoringModifiers ?? ""),
           num >= 1, num <= store.blueprintData.blueprints.count {
            store.selectedBlueprintIndex = num - 1
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class PopoverState: ObservableObject {
    @Published var mode: PopoverMode = .sort
}

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = Store()
    let popoverState = PopoverState()
    var item: NSStatusItem!
    let popover = NSPopover()
    var hudPanel: QuickCreatePanel?
    var managerWindow: NSWindow?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        addEditMenu()

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = item.button else { return }
        button.image = NSImage(systemSymbolName: "folder.badge.plus", accessibilityDescription: "SortItOut")
        button.toolTip = "SortItOut — Drag files to sort, click to open, \(store.blueprintData.hotkey.label) to create"
        button.target = self
        button.action = #selector(toggle)

        // Invisible drop overlay on the status bar button
        let drop = DropView(frame: button.bounds)
        drop.autoresizingMask = [.width, .height]
        drop.onDragStateChange = { [weak button] active in
            button?.highlight(active)
        }
        drop.onDrop = { [weak self] files in
            guard let self else { return }
            self.store.setPending(files)
            self.popoverState.mode = .sort
            self.showPopover()
        }
        button.addSubview(drop)

        let rootView = PopoverRootView(
            store: store,
            popoverState: popoverState,
            openManager: { [weak self] in self?.showManager() }
        )
        popover.contentViewController = NSHostingController(rootView: rootView)
        popover.behavior = .transient

        // Global hotkey (⌃⌥N by default) opens Quick Create HUD directly
        HotkeyCenter.action = { [weak self] in
            Task { @MainActor in self?.showQuickCreateHUD() }
        }
        if !HotkeyCenter.register(store.blueprintData.hotkey) {
            store.hotkeyError = "Could not register \(store.blueprintData.hotkey.label) (may be used by another app)."
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.saveBlueprintsNow()
    }

    // Enables ⌘C / ⌘V / ⌘X / ⌘A in text fields of menu-bar-only apps
    private func addEditMenu() {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let menuItem = NSMenuItem()
        menuItem.submenu = edit
        NSApp.mainMenu = NSMenu()
        NSApp.mainMenu?.addItem(menuItem)
    }

    @objc func toggle() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            // Default popover tab on normal click is always Sort
            popoverState.mode = .sort
            showPopover()
        }
    }

    func showPopover() {
        guard let button = item.button else { return }
        NSApp.activate(ignoringOtherApps: true)
        if !popover.isShown {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    func showQuickCreateHUD() {
        guard !store.blueprintData.blueprints.isEmpty else {
            showManager()
            return
        }
        store.refreshCreateDestinationFromFinder()
        store.projectName = ""

        if hudPanel == nil {
            let panel = QuickCreatePanel(
                contentRect: .zero,
                styleMask: [.titled, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.store = store
            panel.title = "SortItOut — New Project"
            panel.level = .floating
            panel.isReleasedWhenClosed = false
            panel.contentViewController = NSHostingController(
                rootView: QuickCreateHUD(store: store) { [weak self] in
                    guard let self else { return }
                    if self.store.createProject() != nil {
                        self.hudPanel?.orderOut(nil)
                    }
                }
            )
            hudPanel = panel
        }

        store.hudOpenCount += 1
        hudPanel?.center()
        hudPanel?.makeKeyAndOrderFront(nil)
    }

    func showManager() {
        popover.performClose(nil)
        if managerWindow == nil {
            let window = NSWindow(
                contentViewController: NSHostingController(rootView: BlueprintManagerView(store: store))
            )
            window.title = "SortItOut — Blueprints & Settings"
            window.setContentSize(NSSize(width: 780, height: 590))
            window.contentMinSize = NSSize(width: 720, height: 520)
            window.center()
            window.isReleasedWhenClosed = false
            managerWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        managerWindow?.makeKeyAndOrderFront(nil)
    }
}

private struct PopoverRootView: View {
    @ObservedObject var store: Store
    @ObservedObject var popoverState: PopoverState
    var openManager: () -> Void

    var body: some View {
        PanelView(store: store, mode: $popoverState.mode, openManager: openManager)
    }
}

final class DropView: NSView {
    var onDrop: (([URL]) -> Void)?
    var onDragStateChange: ((Bool) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        fatalError("Not used")
    }

    override func mouseDown(with event: NSEvent) {
        superview?.mouseDown(with: event)
    }

    private func fileURLs(from draggingInfo: NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true
        ]
        return draggingInfo.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let files = fileURLs(from: sender)
        guard !files.isEmpty else { return [] }
        onDragStateChange?(true)
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        onDragStateChange?(false)
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        onDragStateChange?(false)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        onDragStateChange?(false)
        let files = fileURLs(from: sender)
        guard !files.isEmpty else { return false }
        onDrop?(files)
        return true
    }
}
