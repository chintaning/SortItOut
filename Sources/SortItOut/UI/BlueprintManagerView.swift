import AppKit
import SwiftUI

struct BlueprintManagerView: View {
    @ObservedObject var store: Store
    @State private var current: UUID?
    @State private var isDropTargeted = false

    var body: some View {
        HStack(spacing: 0) {
            // Left sidebar: Blueprint list
            VStack(spacing: 0) {
                HStack {
                    Text("BLUEPRINTS")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.top, 12)
                .padding(.bottom, 6)

                List(store.blueprintData.blueprints, selection: $current) { bp in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(bp.name.isEmpty ? "Untitled" : bp.name)
                            .lineLimit(1)
                        Text(folderCountLabel(bp))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                    .tag(bp.id)
                }
                .listStyle(.sidebar)

                Divider()

                HStack(spacing: 6) {
                    Button {
                        add(Blueprint(name: "Untitled", routing: [:]))
                    } label: {
                        Image(systemName: "plus")
                    }
                    .help("New Blueprint")

                    Button {
                        duplicateSelected()
                    } label: {
                        Image(systemName: "plus.square.on.square")
                    }
                    .help("Duplicate Blueprint")
                    .disabled(selectedIndex == nil)

                    Button {
                        deleteSelected()
                    } label: {
                        Image(systemName: "trash")
                    }
                    .help("Delete Blueprint")
                    .disabled(selectedIndex == nil || store.blueprintData.blueprints.count <= 1)

                    Spacer()
                }
                .buttonStyle(.borderless)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
            .frame(width: 220)
            .frame(maxHeight: .infinity)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            // Right pane: Blueprint editor + unified settings footer
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if let i = selectedIndex {
                            editor(binding(for: store.blueprintData.blueprints[i]))
                        } else {
                            VStack(spacing: 8) {
                                Image(systemName: "folder.badge.plus")
                                    .font(.largeTitle)
                                    .foregroundStyle(.secondary)
                                Text("Select a blueprint or drop a project folder here to capture its tree.")
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 260)
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider()

                settingsFooter
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 720, minHeight: 520)
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6]))
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
        .onAppear {
            if current == nil { current = store.blueprintData.blueprints.first?.id }
        }
        .dropDestination(for: URL.self) { urls, _ in
            let folders = urls.filter(\.hasDirectoryPath)
            for folder in folders {
                if let captured = Scaffolder.captureFolderTree(from: folder) {
                    add(captured)
                }
            }
            return !folders.isEmpty
        } isTargeted: { targeted in
            isDropTargeted = targeted
        }
    }

    private var selectedIndex: Int? {
        store.blueprintData.blueprints.firstIndex { $0.id == current }
    }

    private func folderCountLabel(_ bp: Blueprint) -> String {
        let count = bp.folderLines.count
        return count == 1 ? "1 folder" : "\(count) folders"
    }

    private func add(_ bp: Blueprint) {
        store.blueprintData.blueprints.append(bp)
        current = bp.id
    }

    private func duplicateSelected() {
        guard let i = selectedIndex else { return }
        var copy = store.blueprintData.blueprints[i]
        copy.id = UUID()
        copy.name += " copy"
        copy.starters = copy.starters.map { old in
            var cloned = old
            cloned.id = UUID()
            let src = Scaffolder.templateURL(for: old)
            let dst = Scaffolder.templateURL(for: cloned)
            if FileManager.default.fileExists(atPath: src.path) {
                do {
                    try FileManager.default.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try FileManager.default.copyItem(at: src, to: dst)
                } catch {
                    NSAlert(error: error).runModal()
                }
            }
            return cloned
        }
        add(copy)
    }

    private func deleteSelected() {
        guard let i = selectedIndex, store.blueprintData.blueprints.count > 1 else { return }
        store.blueprintData.blueprints[i].starters.forEach { Scaffolder.removeTemplate($0) }
        store.blueprintData.blueprints.remove(at: i)
        store.selectedBlueprintIndex = min(store.selectedBlueprintIndex, max(0, store.blueprintData.blueprints.count - 1))
        current = store.blueprintData.blueprints[min(i, store.blueprintData.blueprints.count - 1)].id
    }

    private func binding(for bp: Blueprint) -> Binding<Blueprint> {
        Binding(
            get: { store.blueprintData.blueprints.first { $0.id == bp.id } ?? bp },
            set: { updated in
                if let i = store.blueprintData.blueprints.firstIndex(where: { $0.id == bp.id }) {
                    store.blueprintData.blueprints[i] = updated
                }
            }
        )
    }

    @ViewBuilder
    private func editor(_ bp: Binding<Blueprint>) -> some View {
        // Basic details
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
            GridRow {
                Text("Name")
                    .foregroundStyle(.secondary)
                    .gridColumnAlignment(.trailing)
                TextField("e.g. AE Motion", text: bp.name)
                    .textFieldStyle(.roundedBorder)
            }
            GridRow {
                Text("Root folder")
                    .foregroundStyle(.secondary)
                TextField("e.g. {DATE}_{NAME}", text: bp.rootPattern)
                    .textFieldStyle(.roundedBorder)
            }
            GridRow {
                Color.clear.frame(height: 1)
                Text("Tokens: {NAME}  •  {DATE}  •  {YEAR}  •  {MONTH}")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }

        // Folder structure
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Folders")
                    .font(.headline)
                Spacer()
                Text("One per line • use / to nest • drop a folder here to capture")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            TextEditor(text: bp.folders)
                .font(.body.monospaced())
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Color(nsColor: .textBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .frame(minHeight: 130, maxHeight: 200)
        }

        // Asset Sorting Route Map (BaseIt <-> SortItOut bridge!)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Asset Routing", systemImage: "arrow.triangle.branch")
                    .font(.headline)
                Spacer()
                Text("Used automatically when sorting into projects created from this blueprint")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            let folderOptions = bp.wrappedValue.folderLines
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                ForEach(AssetCategory.allCases) { category in
                    GridRow {
                        Label(category.rawValue, systemImage: category.symbolName)
                            .frame(width: 110, alignment: .leading)
                        TextField(
                            "Auto-match",
                            text: Binding(
                                get: { bp.wrappedValue.routing[category.rawValue] ?? "" },
                                set: { newValue in
                                    var map = bp.wrappedValue.routing
                                    let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                                    if trimmed.isEmpty {
                                        map.removeValue(forKey: category.rawValue)
                                    } else {
                                        map[category.rawValue] = trimmed
                                    }
                                    bp.wrappedValue.routing = map
                                }
                            )
                        )
                        .textFieldStyle(.roundedBorder)

                        if !folderOptions.isEmpty {
                            Menu {
                                Button("Auto-match") {
                                    bp.wrappedValue.routing.removeValue(forKey: category.rawValue)
                                }
                                Divider()
                                ForEach(folderOptions, id: \.self) { option in
                                    Button(option) {
                                        bp.wrappedValue.routing[category.rawValue] = option
                                    }
                                }
                            } label: {
                                Image(systemName: "chevron.down.circle")
                            }
                            .menuStyle(.borderlessButton)
                            .fixedSize()
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Color.accentColor.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.accentColor.opacity(0.18), lineWidth: 1)
        )

        // Starter files
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Starter Files")
                    .font(.headline)
                Spacer()
                Button("Add Starter File…") {
                    guard let src = pickPath(folders: false) else { return }
                    let lines = bp.wrappedValue.folderLines
                    let defaultFolder = lines.first { $0.localizedCaseInsensitiveContains("project") } ?? lines.first ?? ""
                    let starter = Starter(file: src.lastPathComponent, folder: defaultFolder)
                    do {
                        try FileManager.default.createDirectory(
                            at: Scaffolder.templateURL(for: starter).deletingLastPathComponent(),
                            withIntermediateDirectories: true
                        )
                        try FileManager.default.copyItem(at: src, to: Scaffolder.templateURL(for: starter))
                        bp.wrappedValue.starters.append(starter)
                    } catch {
                        NSAlert(error: error).runModal()
                    }
                }
            }

            if bp.wrappedValue.starters.isEmpty {
                Text("No starter files attached. Attach a template like .aep, .prproj, or .blend.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            } else {
                HStack(spacing: 8) {
                    Text("Source")
                        .frame(width: 130, alignment: .leading)
                    Text("Subfolder")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("Rename pattern")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Color.clear.frame(width: 22)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

                ForEach(bp.starters) { $starter in
                    HStack(spacing: 8) {
                        Text(starter.file)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(width: 130, alignment: .leading)
                        TextField("04_Project", text: $starter.folder)
                            .textFieldStyle(.roundedBorder)
                        TextField("{NAME}_v01", text: $starter.pattern)
                            .textFieldStyle(.roundedBorder)
                        Button {
                            Scaffolder.removeTemplate(starter)
                            bp.wrappedValue.starters.removeAll { $0.id == starter.id }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Remove starter file")
                    }
                }
            }
        }
    }

    private var settingsFooter: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SHARED SETTINGS")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Projects root")
                        .foregroundStyle(.secondary)
                        .gridColumnAlignment(.trailing)
                    HStack(spacing: 8) {
                        Text(store.root?.path ?? store.blueprintData.defaultRoot)
                            .font(.callout)
                            .lineLimit(1)
                            .truncationMode(.head)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Change…") { store.chooseRoot() }
                        Button("Open") { store.openRootInFinder() }
                            .disabled(store.root == nil)
                    }
                }
                GridRow {
                    Text("Quick Create")
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        HotkeyRecorder(store: store)
                        if !store.hotkeyError.isEmpty {
                            Text(store.hotkeyError)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                        Spacer()
                        Toggle("Open starter file after creating", isOn: $store.blueprintData.openStarter)
                    }
                }
                GridRow {
                    Text("Date format")
                        .foregroundStyle(.secondary)
                    HStack(spacing: 12) {
                        Picker("", selection: $store.dateFormat) {
                            ForEach(DateFormatOption.allCases) { option in
                                Text(option.label).tag(option)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 280)

                        Spacer()

                        Toggle("Launch at login", isOn: Binding(
                            get: { store.launchAtLogin },
                            set: { store.setLaunchAtLogin($0) }
                        ))
                    }
                }
            }

            if let loginError = store.launchAtLoginError {
                Text(loginError)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !store.saveError.isEmpty {
                Text(store.saveError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6))
    }
}
