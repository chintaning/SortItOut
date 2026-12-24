# SortItOut

A lightweight, 100% local macOS 14+ menu bar utility that unites **project folder scaffolding** (Create) and **recency-first asset filing** (Sort) into one calm workflow.

## What it does

- **Sort (Drag & drop to menu bar icon):**
  - Puts newest/recently modified folders first (with a green dot for folders modified in the last 24 hours).
  - Drill into deeply nested project trees with breadcrumbs, or search up to 5 levels deep.
  - Pin recurring client folders for one-click access across both **Sort** and **Create**.
  - Optional `Sort by type`: routes video → `Footage`, audio → `Audio`, images → `Graphics`, other → `References` (honors remembered overrides and blueprint routing maps).
  - Inspect queued files, override categories per file, remove items before dropping.
  - Optional renaming (`Project_Type_Date_v01`) with selectable date formats and live preview.
  - Safe by default: always copies originals, never overwrites (`_v02+`), includes inline **Reveal in Finder** and **Undo**.

- **Create (`⌃⌥N` Quick Create HUD or popover tab):**
  - Press `⌃⌥N` from anywhere to open the floating, keyboard-first HUD (`↑`/`↓`, `⌘1–9`, `↩`, `Esc`).
  - Detects the active Finder window automatically (with fallback to your Projects root or pinned clients).
  - Supports reusable **Blueprints** with `{NAME}`, `{DATE}`, `{YEAR}`, `{MONTH}` tokens, nested folder trees, starter template files (copied & renamed), and drag-folder-to-capture.
  - **Blueprint ↔ Asset Routing:** projects created from a blueprint automatically remember their category-to-subfolder mapping when sorting assets later.

## Build & Run

Requires **macOS 14+** and **Xcode / Swift 5.10+**.

```bash
# Run unit tests
swift test

# Build and package build/SortItOut.app
./scripts/build-app.sh

# Launch
open build/SortItOut.app
```

To install permanently (and enable **Launch at login**):

```bash
cp -R build/SortItOut.app /Applications/
open /Applications/SortItOut.app
```

You can also open `Package.swift` directly in Xcode.
