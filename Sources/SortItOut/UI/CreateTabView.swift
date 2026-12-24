import AppKit
import SwiftUI

struct CreateTabView: View {
    @ObservedObject var store: Store
    var openManager: () -> Void
    @FocusState private var nameFocused: Bool

    private var selectedBlueprint: Blueprint? {
        guard store.blueprintData.blueprints.indices.contains(store.selectedBlueprintIndex) else { return nil }
        return store.blueprintData.blueprints[store.selectedBlueprintIndex]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Project name input
            VStack(alignment: .leading, spacing: 4) {
                TextField("New project name…", text: $store.projectName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                    )
                    .focused($nameFocused)
                    .onSubmit { _ = store.createProject() }

                if let bp = selectedBlueprint {
                    let displayName = store.projectName.trimmingCharacters(in: .whitespaces).isEmpty ? "ProjectName" : store.projectName.trimmingCharacters(in: .whitespaces)
                    let preview = NamingEngine.fill(bp.rootPattern, name: displayName, dateFormat: store.dateFormat.rawValue)
                    Text("→ \(preview)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            // Blueprint list
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Blueprint")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Manage…", action: openManager)
                        .buttonStyle(.plain)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                }

                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(Array(store.blueprintData.blueprints.enumerated()), id: \.element.id) { index, bp in
                            let isSelected = index == store.selectedBlueprintIndex
                            Button {
                                store.selectedBlueprintIndex = index
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: isSelected ? "folder.fill.badge.plus" : "folder")
                                        .font(.caption)
                                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(bp.name)
                                            .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                            .lineLimit(1)
                                        Text("\(bp.folderLines.count) folders" + (bp.starters.isEmpty ? "" : " · \(bp.starters.count) starter"))
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                    Spacer()
                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.caption)
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .contentShape(Rectangle())
                                .background(
                                    isSelected ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.06),
                                    in: RoundedRectangle(cornerRadius: 7)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 148)
            }

            // Shared pinned client chips
            if !store.pinnedFolders.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Pinned clients")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(store.pinnedFolders, id: \.self) { folder in
                                let active = store.createDestination.standardizedFileURL.path == folder.standardizedFileURL.path
                                Button {
                                    store.setCreateDestination(folder, source: .pinned)
                                } label: {
                                    Label(folder.lastPathComponent, systemImage: "star.fill")
                                        .font(.caption2.weight(active ? .semibold : .medium))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(
                                            active ? Color.accentColor.opacity(0.20) : Color.secondary.opacity(0.10),
                                            in: Capsule()
                                        )
                                        .foregroundStyle(active ? Color.accentColor : .primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }

            // Destination picker with source badge (Finder / Pinned / Root / Custom)
            HStack(spacing: 6) {
                Text(store.createDestinationSource.rawValue)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.16), in: Capsule())
                    .foregroundStyle(Color.accentColor)
                Text(store.createDestination.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.head)
                Spacer()
                Button("Change…") {
                    if let url = pickPath(folders: true) {
                        store.setCreateDestination(url, source: .custom)
                    }
                }
                .controlSize(.mini)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))

            if store.finderDenied {
                HStack {
                    Text("Finder access denied — using fallback.")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                    Spacer()
                    Button("Open Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .controlSize(.mini)
                }
            }

            if !store.createMessage.isEmpty {
                HStack(spacing: 6) {
                    Text(store.createMessage)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                    Spacer()
                    if let existing = store.existingProjectURL {
                        Button("Reveal") {
                            NSWorkspace.shared.activateFileViewerSelecting([existing])
                        }
                        .controlSize(.mini)
                    }
                }
            }

            HStack {
                Text("Hotkey: \(store.blueprintData.hotkey.label)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button {
                    _ = store.createProject()
                } label: {
                    Label("Create Project", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(store.projectName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .onAppear {
            nameFocused = true
            store.refreshCreateDestinationFromFinder()
        }
    }
}
