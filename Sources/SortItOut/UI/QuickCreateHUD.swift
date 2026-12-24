import AppKit
import SwiftUI

struct QuickCreateHUD: View {
    @ObservedObject var store: Store
    var onCreate: () -> Void
    @FocusState private var nameFocused: Bool

    private var selectedBlueprint: Blueprint? {
        guard store.blueprintData.blueprints.indices.contains(store.selectedBlueprintIndex) else { return nil }
        return store.blueprintData.blueprints[store.selectedBlueprintIndex]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Project name", text: $store.projectName)
                .font(.title2)
                .textFieldStyle(.plain)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                .focused($nameFocused)
                .onSubmit(onCreate)

            if let bp = selectedBlueprint {
                let rawName = store.projectName.trimmingCharacters(in: .whitespaces)
                let folderCount = bp.folderLines.count
                let starterCount = bp.starters.count
                let counts = "\(folderCount) \(folderCount == 1 ? "folder" : "folders")"
                    + (starterCount == 0 ? "" : " · \(starterCount) \(starterCount == 1 ? "starter" : "starters")")
                let previewText = rawName.isEmpty
                    ? counts
                    : "\(counts)  →  \(NamingEngine.fill(bp.rootPattern, name: rawName, dateFormat: store.dateFormat.rawValue))"
                Text(previewText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            // Blueprint selector
            VStack(spacing: 4) {
                ForEach(Array(store.blueprintData.blueprints.enumerated()), id: \.element.id) { index, bp in
                    let isSelected = index == store.selectedBlueprintIndex
                    HStack {
                        Image(systemName: isSelected ? "folder.fill.badge.plus" : "folder")
                            .font(.caption)
                            .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                        Text(bp.name)
                            .font(.subheadline.weight(isSelected ? .semibold : .regular))
                        Spacer()
                        if index < 9 {
                            Text("⌘\(index + 1)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                    .background(
                        isSelected ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 6)
                    )
                    .onTapGesture {
                        store.selectedBlueprintIndex = index
                    }
                }
            }

            // Shared pinned client chips
            if !store.pinnedFolders.isEmpty {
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
                                        active ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.10),
                                        in: Capsule()
                                    )
                                    .foregroundStyle(active ? Color.accentColor : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                Text(store.createDestinationSource.rawValue)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.16), in: Capsule())
                    .foregroundStyle(Color.accentColor)
                Text(store.createDestination.path)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Change…") {
                    if let url = pickPath(folders: true) {
                        store.setCreateDestination(url, source: .custom)
                    }
                }
                .controlSize(.small)
            }

            if store.finderDenied {
                HStack {
                    Text("Finder access denied — using fallback folder.")
                        .font(.caption)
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
                    Spacer()
                    if let existing = store.existingProjectURL {
                        Button("Reveal existing") {
                            NSWorkspace.shared.activateFileViewerSelecting([existing])
                        }
                        .controlSize(.mini)
                    }
                }
            }

            HStack {
                Text("↑/↓ select  ·  ↩ create  ·  Esc close")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("Create Project", action: onCreate)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(store.projectName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(16)
        .frame(width: 460)
        .onAppear { nameFocused = true }
        .onChange(of: store.hudOpenCount) { _, _ in nameFocused = true }
    }
}
