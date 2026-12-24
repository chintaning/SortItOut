import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum PopoverMode: Equatable {
    case sort
    case create
    case history
}

struct PanelView: View {
    @ObservedObject var store: Store
    @Binding var mode: PopoverMode
    var openManager: () -> Void

    @State private var search = ""
    @State private var showQueueDetails = false
    @State private var isDropTargeted = false
    @FocusState private var searchFocused: Bool
    @AppStorage("rename") private var rename = false

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter
    }()

    private var displayedEntries: [FolderEntry] {
        store.displayedFolderEntries(query: search)
    }

    private var isSearching: Bool {
        !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let context = store.pickerContext {
                SubfolderPickerView(
                    store: store,
                    context: context,
                    rename: rename
                )
            } else {
                topBar

                switch mode {
                case .sort:
                    sortTab
                case .create:
                    CreateTabView(store: store, openManager: openManager)
                case .history:
                    HistoryTabView(store: store)
                }

                Divider()

                footerBar
                    .padding(.top, 1)
                    .padding(.bottom, 2)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: 404)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isDropTargeted ? Color.accentColor : Color.clear, lineWidth: 2)
                .padding(4)
        )
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
        .onChange(of: store.pendingFiles.count) { _, newCount in
            if newCount > 0 {
                mode = .sort
                searchFocused = true
            } else {
                showQueueDetails = false
            }
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: 8) {
            if mode == .history {
                Button {
                    mode = .sort
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.caption.weight(.semibold))
                        Text("Recent Activity")
                            .font(.system(size: 13.5, weight: .semibold))
                    }
                }
                .buttonStyle(.plain)
            } else {
                // Compact Sort | Create switcher
                HStack(spacing: 2) {
                    modePill(title: "Sort", icon: "tray.and.arrow.down", target: .sort)
                    modePill(title: "Create", icon: "folder.badge.plus", target: .create)
                }
                .padding(2)
                .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
            }

            Spacer()

            HStack(spacing: 4) {
                headerIconButton(
                    systemName: "clock.arrow.circlepath",
                    tooltip: "Recent activity",
                    isActive: mode == .history
                ) {
                    mode = (mode == .history) ? .sort : .history
                }
                headerIconButton(
                    systemName: "gearshape",
                    tooltip: "Blueprints & Settings (\(store.blueprintData.hotkey.label))",
                    isActive: false
                ) {
                    openManager()
                }
            }
        }
    }

    @ViewBuilder
    private func modePill(title: String, icon: String, target: PopoverMode) -> some View {
        let active = mode == target
        Button {
            mode = target
        } label: {
            Label(title, systemImage: icon)
                .font(.caption.weight(active ? .semibold : .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .foregroundStyle(active ? Color.primary : Color.secondary)
                .background(
                    active ? Color.accentColor.opacity(0.24) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 5)
                )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func headerIconButton(
        systemName: String,
        tooltip: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                .frame(width: 24, height: 22)
                .background(
                    isActive ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 6)
                )
        }
        .buttonStyle(.plain)
        .help(tooltip)
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        HStack(spacing: 10) {
            if mode == .sort {
                Toggle("Sort by type", isOn: $store.autoSortByType)
                    .toggleStyle(.checkbox)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help("Route into Footage, Audio, Graphics, or References subfolders")

                Toggle("Rename (_v01)", isOn: $rename)
                    .toggleStyle(.checkbox)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help("Rename as Project_Type_Date_v01")
            } else {
                Button("Blueprints & Settings…", action: openManager)
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Quit") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    // MARK: - Sort Tab

    @ViewBuilder
    private var sortTab: some View {
        if !store.pendingFiles.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(store.pendingCategories, id: \.category) { item in
                        Label("\(item.count) \(item.category.rawValue)", systemImage: item.category.symbolName)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.accentColor.opacity(0.14), in: Capsule())
                    }
                    Spacer()
                    Button(showQueueDetails ? "Hide" : "Inspect") {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showQueueDetails.toggle()
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.accentColor)

                    Button {
                        store.clearPending()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 18, height: 18)
                            .background(Color.secondary.opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Clear queued files")
                }

                if showQueueDetails {
                    Divider().opacity(0.5)
                    if store.pendingFiles.count <= 3 {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(store.pendingFiles) { file in
                                pendingFileRow(file)
                            }
                        }
                    } else {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 4) {
                                ForEach(store.pendingFiles) { file in
                                    pendingFileRow(file)
                                }
                            }
                        }
                        .frame(height: 112)
                    }
                }

                if rename {
                    let sampleProject = displayedEntries.first?.name ?? store.activeFolder?.lastPathComponent ?? "Project"
                    Text("→ \(store.renamePreviewSample(for: sampleProject))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .padding(8)
            .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.accentColor.opacity(0.22), lineWidth: 1)
            )
        } else if store.root != nil {
            Text("Drag files onto the menu bar icon or press \(store.blueprintData.hotkey.label) to create.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        if store.root == nil {
            VStack(alignment: .leading, spacing: 10) {
                Text("Choose your main projects folder once. SortItOut puts newest folders on top and shares it with Create.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Choose Projects Folder…") {
                    store.chooseRoot()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
        } else {
            // Pinned client quick-jump chips
            if !store.pinnedFolders.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        if let root = store.root {
                            quickJumpChip(label: "All", folder: root, icon: "house")
                        }
                        ForEach(store.pinnedFolders, id: \.self) { folder in
                            quickJumpChip(label: folder.lastPathComponent, folder: folder, icon: "star.fill")
                        }
                    }
                }
            }

            // Breadcrumb bar + blueprint pill + pin current folder + primary Drop here button
            HStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 3) {
                        ForEach(Array(store.breadcrumbItems.enumerated()), id: \.element) { index, crumb in
                            if index > 0 {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(.tertiary)
                            }
                            let isCurrent = index == store.breadcrumbItems.count - 1
                            Button(crumb.lastPathComponent) {
                                store.navigate(to: crumb)
                                search = ""
                            }
                            .buttonStyle(.plain)
                            .font(.caption.weight(isCurrent ? .semibold : .regular))
                            .foregroundStyle(isCurrent ? .primary : .secondary)
                        }
                    }
                }

                Spacer(minLength: 4)

                if let active = store.activeFolder {
                    if let bp = store.blueprint(for: active) {
                        Text(bp.name)
                            .font(.system(size: 9.5, weight: .semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.16), in: Capsule())
                            .foregroundStyle(Color.accentColor)
                            .lineLimit(1)
                            .help("Asset routing active from blueprint \(bp.name)")
                    }

                    let isActivePinned = store.isPinned(active)
                    Button {
                        store.togglePin(active)
                    } label: {
                        Image(systemName: isActivePinned ? "star.fill" : "star")
                            .font(.system(size: 10))
                            .foregroundStyle(isActivePinned ? Color.yellow : .secondary)
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.plain)
                    .help(isActivePinned ? "Unpin current folder" : "Pin current folder")

                    if !store.pendingFiles.isEmpty {
                        Button {
                            store.handleProjectClick(active, rename: rename)
                        } label: {
                            Label("Drop here", systemImage: "arrow.down.to.line")
                                .font(.caption.weight(.semibold))
                        }
                        .controlSize(.small)
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))

            // Nested search bar
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                TextField("Search nested folders…", text: $search)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                    .focused($searchFocused)
                    .onSubmit {
                        if !store.pendingFiles.isEmpty, let first = displayedEntries.first {
                            store.handleProjectClick(first.url, rename: rename)
                        } else if let first = displayedEntries.first {
                            store.navigate(to: first.url)
                            search = ""
                        }
                    }
                if isSearching {
                    Button {
                        search = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )

            // Folder list
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if displayedEntries.isEmpty {
                        Text(isSearching
                             ? "No nested folders match \"\(search)\"."
                             : "No subfolders here. Click \"Drop here\" to copy directly into this folder.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 16)
                            .frame(maxWidth: .infinity, alignment: .center)
                    } else {
                        ForEach(displayedEntries) { entry in
                            FolderRowView(
                                entry: entry,
                                isSearching: isSearching,
                                isPinned: store.isPinned(entry.url),
                                hasOverrides: store.subfolderOverrides[entry.name] != nil,
                                hasPendingFiles: !store.pendingFiles.isEmpty,
                                autoSortByType: store.autoSortByType,
                                modifiedLabel: Self.relativeFormatter.localizedString(for: entry.modifiedDate, relativeTo: Date()),
                                onNavigate: {
                                    store.navigate(to: entry.url)
                                    search = ""
                                },
                                onDrop: {
                                    store.handleProjectClick(entry.url, rename: rename)
                                },
                                onTogglePin: {
                                    store.togglePin(entry.url)
                                },
                                onConfigureSubfolders: {
                                    store.openSubfolderPicker(for: entry.url)
                                }
                            )
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: showQueueDetails ? 156 : 204)
        }

        if !store.message.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: store.isErrorMessage ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(store.isErrorMessage ? Color.red : Color.green)
                Text(store.message)
                    .font(.caption)
                    .foregroundStyle(store.isErrorMessage ? .red : .primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                if !store.lastCopies.isEmpty {
                    Button("Reveal") {
                        store.revealLastDrop()
                    }
                    .controlSize(.mini)
                    .buttonStyle(.bordered)
                    Button("Undo") {
                        store.undo()
                    }
                    .controlSize(.mini)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                (store.isErrorMessage ? Color.red : Color.green).opacity(0.10),
                in: RoundedRectangle(cornerRadius: 7)
            )
        }
    }

    @ViewBuilder
    private func quickJumpChip(label: String, folder: URL, icon: String) -> some View {
        let isActive = store.activeFolder?.standardizedFileURL.path == folder.standardizedFileURL.path
        Button {
            store.navigate(to: folder)
            search = ""
        } label: {
            Label(label, systemImage: icon)
                .font(.caption2.weight(isActive ? .semibold : .medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    isActive ? Color.accentColor.opacity(0.20) : Color.secondary.opacity(0.10),
                    in: Capsule()
                )
                .foregroundStyle(isActive ? Color.accentColor : .primary)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func pendingFileRow(_ file: PendingFile) -> some View {
        HStack(spacing: 6) {
            Image(systemName: file.effectiveCategory.symbolName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 14)

            VStack(alignment: .leading, spacing: 0) {
                Text(file.filename)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if !file.formattedSize.isEmpty {
                    Text(file.formattedSize)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer()

            Menu {
                ForEach(AssetCategory.allCases) { category in
                    Button {
                        store.setCategoryOverride(category, for: file)
                    } label: {
                        if file.effectiveCategory == category {
                            Label(category.rawValue, systemImage: "checkmark")
                        } else {
                            Text(category.rawValue)
                        }
                    }
                }
            } label: {
                Text(file.effectiveCategory.rawValue)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(file.categoryOverride == nil ? Color.secondary : Color.accentColor)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Button {
                store.removePending(file)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 18, height: 18)
            }
            .buttonStyle(.plain)
            .help("Remove from queue")
        }
        .padding(.vertical, 2)
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let group = DispatchGroup()
        let lock = NSLock()
        var urls: [URL] = []

        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                group.enter()
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    defer { group.leave() }
                    let resolvedURL: URL?
                    if let data = item as? Data {
                        resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let url = item as? URL {
                        resolvedURL = url
                    } else {
                        resolvedURL = nil
                    }
                    if let resolvedURL, resolvedURL.isFileURL {
                        lock.lock()
                        urls.append(resolvedURL)
                        lock.unlock()
                    }
                }
            }
        }

        group.notify(queue: .main) {
            if !urls.isEmpty {
                store.setPending(urls, append: false)
                mode = .sort
            }
        }
        return true
    }
}

// MARK: - Folder Row

private struct FolderRowView: View {
    let entry: FolderEntry
    let isSearching: Bool
    let isPinned: Bool
    let hasOverrides: Bool
    let hasPendingFiles: Bool
    let autoSortByType: Bool
    let modifiedLabel: String
    let onNavigate: () -> Void
    let onDrop: () -> Void
    let onTogglePin: () -> Void
    let onConfigureSubfolders: () -> Void

    @State private var isHovered = false

    private var isRecentToday: Bool {
        Date().timeIntervalSince(entry.modifiedDate) < 86_400
    }

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onNavigate) {
                HStack(spacing: 8) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(isPinned ? Color.yellow : (isRecentToday ? Color.accentColor : Color.secondary))

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text(entry.name)
                                .font(.system(size: 12.5, weight: isRecentToday ? .medium : .regular))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            if hasOverrides {
                                Image(systemName: "bookmark.fill")
                                    .font(.system(size: 8))
                                    .foregroundStyle(.tertiary)
                                    .help("Has remembered subfolder choices")
                            }
                        }

                        HStack(spacing: 4) {
                            if isRecentToday && !isSearching {
                                Circle()
                                    .fill(Color.green)
                                    .frame(width: 5, height: 5)
                            }
                            let subtitle = isSearching && !entry.parentBreadcrumb.isEmpty
                                ? entry.parentBreadcrumb
                                : modifiedLabel
                            Text(subtitle)
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                                .truncationMode(.head)
                        }
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onTogglePin) {
                Image(systemName: isPinned ? "star.fill" : "star")
                    .font(.system(size: 10))
                    .foregroundStyle(isPinned ? Color.yellow : Color.secondary.opacity(isHovered ? 0.9 : 0.45))
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .help(isPinned ? "Unpin folder" : "Pin folder for quick access")

            if autoSortByType {
                Button(action: onConfigureSubfolders) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.secondary.opacity(isHovered ? 0.9 : 0.45))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .help("Choose subfolders for \(entry.name)")
            }

            if hasPendingFiles {
                if isHovered {
                    Button("Drop", action: onDrop)
                        .controlSize(.mini)
                        .buttonStyle(.borderedProminent)
                        .help("Copy pending files to \(entry.name)")
                } else {
                    Button("Drop", action: onDrop)
                        .controlSize(.mini)
                        .buttonStyle(.bordered)
                        .tint(.accentColor)
                        .help("Copy pending files to \(entry.name)")
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            isHovered ? Color.primary.opacity(0.08) : Color.secondary.opacity(0.05),
            in: RoundedRectangle(cornerRadius: 7)
        )
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

// MARK: - Subfolder Picker

private struct SubfolderPickerView: View {
    @ObservedObject var store: Store
    let context: SubfolderPickerContext
    let rename: Bool

    @State private var selections: [AssetCategory: String] = [:]
    @State private var customNames: [AssetCategory: String] = [:]
    @State private var useCustom: [AssetCategory: Bool] = [:]
    @State private var remember = true

    private var existingNames: [String] {
        store.folders(in: context.project).map(\.lastPathComponent)
    }

    private var hasExistingOverrides: Bool {
        store.subfolderOverrides[context.project.lastPathComponent] != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Subfolders for \(context.project.lastPathComponent)")
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("Back") {
                    store.pickerContext = nil
                }
                .controlSize(.small)
            }

            Text("Pick where each file type should be copied.")
                .font(.caption)
                .foregroundStyle(.secondary)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(context.categories) { category in
                        VStack(alignment: .leading, spacing: 4) {
                            Label(category.rawValue, systemImage: category.symbolName)
                                .font(.subheadline.weight(.medium))

                            Picker("", selection: modeBinding(for: category)) {
                                ForEach(optionsFor(category), id: \.self) { name in
                                    let suffix = existingNames.contains(name) ? "" : " (create)"
                                    Text(name + suffix).tag(name)
                                }
                                Divider()
                                Text("Custom folder name…").tag(Self.customSentinel)
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)

                            if useCustom[category] == true {
                                TextField("e.g. Client_Assets", text: customNameBinding(for: category))
                                    .textFieldStyle(.roundedBorder)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 220)

            Toggle("Remember for this project", isOn: $remember)
                .font(.subheadline)

            HStack {
                if hasExistingOverrides {
                    Button("Reset saved") {
                        store.clearOverrides(for: context.project.lastPathComponent)
                        loadInitialSelections()
                    }
                    .controlSize(.small)
                } else {
                    Button("Cancel") {
                        store.pickerContext = nil
                    }
                }
                Spacer()
                Button(store.pendingFiles.isEmpty ? "Save" : "Copy Files") {
                    store.applyPickerAndSend(
                        project: context.project,
                        choices: resolvedChoices(),
                        remember: remember,
                        rename: rename
                    )
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.top, 4)
        }
        .onAppear(perform: loadInitialSelections)
    }

    private static let customSentinel = "__SORTITOUT_CUSTOM__"

    private func loadInitialSelections() {
        for category in context.categories {
            let res = store.resolution(for: category, in: context.project)
            selections[category] = res.folderName
            useCustom[category] = false
            customNames[category] = ""
        }
    }

    private func resolvedChoices() -> [AssetCategory: String] {
        var result: [AssetCategory: String] = [:]
        for category in context.categories {
            if useCustom[category] == true {
                let trimmed = (customNames[category] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                result[category] = trimmed.isEmpty ? category.rawValue : trimmed
            } else {
                result[category] = selections[category] ?? category.rawValue
            }
        }
        return result
    }

    private func optionsFor(_ category: AssetCategory) -> [String] {
        var names = existingNames
        if !names.contains(category.rawValue) {
            names.insert(category.rawValue, at: 0)
        }
        if let current = selections[category], !names.contains(current) {
            names.insert(current, at: 0)
        }
        return names
    }

    private func modeBinding(for category: AssetCategory) -> Binding<String> {
        Binding(
            get: {
                if useCustom[category] == true { return Self.customSentinel }
                return selections[category] ?? category.rawValue
            },
            set: { newValue in
                if newValue == Self.customSentinel {
                    useCustom[category] = true
                } else {
                    useCustom[category] = false
                    selections[category] = newValue
                }
            }
        )
    }

    private func customNameBinding(for category: AssetCategory) -> Binding<String> {
        Binding(
            get: { customNames[category] ?? "" },
            set: { customNames[category] = $0 }
        )
    }
}

// MARK: - Unified History Tab

private struct HistoryTabView: View {
    @ObservedObject var store: Store

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter
    }()

    private enum ActivityItem: Identifiable {
        case drop(DropRecord)
        case created(CreatedProjectRecord)

        var id: String {
            switch self {
            case .drop(let r): return "drop-\(r.id)"
            case .created(let r): return "create-\(r.id)"
            }
        }

        var timestamp: Date {
            switch self {
            case .drop(let r): return r.timestamp
            case .created(let r): return r.timestamp
            }
        }
    }

    private var combinedItems: [ActivityItem] {
        let items = store.history.map { ActivityItem.drop($0) }
            + store.createdHistory.map { ActivityItem.created($0) }
        return items.sorted { $0.timestamp > $1.timestamp }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !combinedItems.isEmpty {
                HStack {
                    Text("\(combinedItems.count) recent")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Clear all") {
                        store.clearHistory()
                    }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            if combinedItems.isEmpty {
                Text("No activity yet. Created projects and sorted drops will appear here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 32)
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 5) {
                        ForEach(combinedItems) { item in
                            switch item {
                            case .drop(let record):
                                HStack(spacing: 8) {
                                    Image(systemName: "tray.and.arrow.down")
                                        .font(.caption)
                                        .foregroundStyle(Color.accentColor)
                                        .frame(width: 16)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(record.projectName)
                                            .font(.subheadline.weight(.medium))
                                            .lineLimit(1)
                                        Text("\(record.summaryText) · \(Self.relativeFormatter.localizedString(for: record.timestamp, relativeTo: Date()))")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Button("Reveal") {
                                        store.reveal(record)
                                    }
                                    .controlSize(.mini)
                                    .buttonStyle(.bordered)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))

                            case .created(let record):
                                HStack(spacing: 8) {
                                    Image(systemName: "folder.badge.plus")
                                        .font(.caption)
                                        .foregroundStyle(Color.green)
                                        .frame(width: 16)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(record.projectName)
                                            .font(.subheadline.weight(.medium))
                                            .lineLimit(1)
                                        Text("Created · \(record.blueprintName) · \(Self.relativeFormatter.localizedString(for: record.timestamp, relativeTo: Date()))")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Button("Reveal") {
                                        store.reveal(record)
                                    }
                                    .controlSize(.mini)
                                    .buttonStyle(.bordered)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                            }
                        }
                    }
                }
                .frame(height: 244)
            }
        }
    }
}
