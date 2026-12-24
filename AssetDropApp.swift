// Asset Drop, version 1. A menu bar app that copies files into project folders.
import SwiftUI
import AppKit
import Combine
import UniformTypeIdentifiers

// The app's starting point
@main
struct AssetDropApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene { Settings { EmptyView() } }  // no main window
}

// Creates the menu bar icon and the small popup under it
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = Store()
    var item: NSStatusItem!
    let popover = NSPopover()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)  // hide from the Dock
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let button = item.button!
        button.image = NSImage(systemSymbolName: "tray.and.arrow.down", accessibilityDescription: "Asset Drop")
        button.target = self
        button.action = #selector(toggle)

        // An invisible layer on the icon that accepts dragged files
        let drop = DropView(frame: button.bounds)
        drop.autoresizingMask = [.width, .height]
        drop.onDrop = { [weak self] files in
            self?.store.pending = files
            self?.store.message = ""
            self?.show()
        }
        button.addSubview(drop)

        popover.contentViewController = NSHostingController(rootView: PanelView(store: store))
        popover.behavior = .transient  // closes when you click elsewhere
    }

    @objc func toggle() { popover.isShown ? popover.performClose(nil) : show() }

    func show() {
        guard let button = item.button else { return }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }
}

final class DropView: NSView {
    var onDrop: (([URL]) -> Void)?
    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { fatalError("Not used") }
    override func mouseDown(with event: NSEvent) { superview?.mouseDown(with: event) }  // pass clicks on
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let files = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL] ?? []
        onDrop?(files)
        return !files.isEmpty
    }
}

// The app's data and file handling
final class Store: ObservableObject {
    @Published var root = UserDefaults.standard.url(forKey: "root")  // main projects folder
    @Published var recent = UserDefaults.standard.stringArray(forKey: "recent") ?? []
    @Published var pending: [URL] = []  // dropped, waiting for a project
    @Published var message = ""
    @Published var lastCopies: [URL] = []  // used by Undo
    let files = FileManager.default

    func chooseRoot() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK {
            root = panel.url
            UserDefaults.standard.set(root, forKey: "root")
        }
    }

    // Folders directly inside a folder
    func folders(in url: URL) -> [URL] {
        let all = (try? files.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)) ?? []
        return all.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    }

    // Projects, with recently used ones first
    var projects: [URL] {
        guard let root else { return [] }
        return folders(in: root).sorted {
            let a = recent.firstIndex(of: $0.lastPathComponent) ?? Int.max
            let b = recent.firstIndex(of: $1.lastPathComponent) ?? Int.max
            return a != b ? a < b : $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
        }
    }

    // Which subfolder a file belongs in
    func category(for file: URL) -> String {
        guard let type = UTType(filenameExtension: file.pathExtension) else { return "References" }
        if type.conforms(to: .movie) { return "Footage" }
        if type.conforms(to: .audio) { return "Audio" }
        if type.conforms(to: .image) { return "Graphics" }
        return "References"
    }

    func send(to project: URL, rename: Bool) {
        lastCopies = []
        var failed: [URL] = []
        let date = DateFormatter()
        date.locale = Locale(identifier: "en_US_POSIX")
        date.dateFormat = "yyyy-MM-dd"

        for file in pending {
            let kind = category(for: file)
            // Reuse a folder like "01_Footage" if there is one, else make "Footage"
            let folder = folders(in: project).first { $0.lastPathComponent.localizedCaseInsensitiveContains(kind) }
                ?? project.appendingPathComponent(kind)
            let original = file.deletingPathExtension().lastPathComponent
            let base = rename ? "\(project.lastPathComponent)_\(kind)_\(date.string(from: Date()))" : original
            let ext = file.pathExtension.isEmpty ? "" : "." + file.pathExtension

            // Never overwrite: raise the version number until the name is free
            var version = 1
            var target = folder.appendingPathComponent(rename ? base + "_v01" + ext : base + ext)
            while files.fileExists(atPath: target.path) {
                version += 1
                target = folder.appendingPathComponent(base + String(format: "_v%02d", version) + ext)
            }
            do {
                try files.createDirectory(at: folder, withIntermediateDirectories: true)
                try files.copyItem(at: file, to: target)  // the original stays put
                lastCopies.append(target)
            } catch {
                failed.append(file)
            }
        }
        pending = failed
        message = "Copied \(lastCopies.count) to \(project.lastPathComponent)" + (failed.isEmpty ? "" : ", \(failed.count) failed")
        recent = Array(([project.lastPathComponent] + recent.filter { $0 != project.lastPathComponent }).prefix(5))
        UserDefaults.standard.set(recent, forKey: "recent")
    }

    func undo() {
        for copy in lastCopies { try? files.trashItem(at: copy, resultingItemURL: nil) }
        lastCopies = []
        message = "Moved the last copies to Trash"
    }
}

// What you see in the popup
struct PanelView: View {
    @ObservedObject var store: Store
    @State private var search = ""
    @AppStorage("rename") private var rename = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.pending.isEmpty ? "Drag files onto the menu bar icon" : "\(store.pending.count) file(s): pick a project")
                .font(.headline)
            TextField("Search projects", text: $search)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(store.projects.filter { search.isEmpty || $0.lastPathComponent.localizedCaseInsensitiveContains(search) }, id: \.self) { project in
                        Button(project.lastPathComponent) { store.send(to: project, rename: rename) }
                            .disabled(store.pending.isEmpty)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 180)
            Toggle("Rename as Project_Type_Date_v01", isOn: $rename)
            if !store.message.isEmpty { Text(store.message).font(.caption) }
            HStack {
                Button("Projects folder…") { store.chooseRoot() }
                Button("Undo") { store.undo() }.disabled(store.lastCopies.isEmpty)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding()
        .frame(width: 330)
    }
}
