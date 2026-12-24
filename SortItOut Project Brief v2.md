# SortItOut: Project Brief (v2)

Updated 24 December 2026

## The idea

A lightweight, native macOS menu bar app that files assets into deep, real-world project folder trees without opening Finder. Drag files onto the menu bar icon, jump straight to today's project, and drop them safely into place.

## The problem

Client assets arrive in Downloads, chats, and email. Motion designers and video editors work with **the same clients but new projects almost every day**, often buried several folders deep (`Projects / Client / Year / Project / 01_Assets / 02_Footage`). Navigating Finder every time is slow, repetitive, and easy to misfile.

## Who it’s for

Motion designers, video editors, and creative freelancers on macOS with nested, constantly evolving project folders.

## How it works

1. Choose your main projects folder once.
2. Optionally pin recurring **Client** folders as one-click quick-jump chips.
3. Drag one or more files onto the menu bar icon (or directly into the popover).
4. **SortItOut puts the newest folders first** (by disk modification date), lets you drill into any depth with breadcrumbs, or search nested folders up to 5 levels deep.
5. Click **Drop here** or **Drop** on any folder row. Files are safely copied in.

## Current features

- **Recency-first folder browser:** Newest/recently modified folders automatically float to the top (with a green dot indicator for folders modified in the last 24 hours).
- **Any-depth drill-down & breadcrumbs:** Navigate deeply nested folders without rigid folder-structure assumptions; click breadcrumbs to jump back up.
- **Pinned client shortcuts:** Star recurring client/parent folders for instant one-click access without re-pinning daily projects.
- **Recursive nested search:** Search up to 5 levels deep (skipping hidden, cache, and auto-save folders) with parent breadcrumb subtitles.
- **Optional `Sort by type`:**
  - ON: Routes video → `Footage`, audio → `Audio`, images → `Graphics`, everything else → `References` (matching existing folders like `01_Footage`, remembering custom subfolder choices per project).
  - OFF: Copies directly into the exact folder you picked.
- **Inspectable drop queue:** Preview queued files (name, size, category), remove individual files, or override a file's category before dropping.
- **Optional renaming with live preview:** `Project_Type_Date_v01` with selectable date formats (`yyyy-MM-dd`, `yyyyMMdd`, `dd-MM-yyyy`).
- **Safety & recovery:**
  - Originals are always **copied**, never moved or deleted.
  - Existing files are never overwritten; version numbers increment (`_v02`, `_v03`, …).
  - **Reveal in Finder** and **Undo** (moves last copied files to Trash) right inside the inline status banner.
  - Local-only **Recent Drops** history (last 10 drops).
  - Everything stays 100% local on your Mac.
- **Native menu bar app:** Pure AppKit `@main` entry point with `NSStatusItem` drag destination + SwiftUI popover (no Dock icon, no blank settings window), plus Launch at Login support.

## Visual & icon direction

- Clean, calm dark-slate macOS utility aesthetic.
- High-contrast accent blue for primary actions (**Drop here**, **Drop**, armed pending-file card) and quiet secondary controls.
- Icon concept direction: layered frosted studio folder sleeves on a dark slate-navy macOS squircle with a crisp **horizontal bright blue asset card** tilting forward into the slot — symbolizing fast, tactile sorting of creative media into deep folders.

## Not in scope (for now)

File conversion, cloud sync, multiple main folders, and Touch Bar support.

## Tech stack

- Swift 5.10 / macOS 14+ (Swift Package + `scripts/build-app.sh` → `SortItOut.app`)
- AppKit (`NSStatusItem`, `DropView`, `NSPopover`) + SwiftUI (`PanelView`)
- Unit tests via `XCTest` (`swift test`)
