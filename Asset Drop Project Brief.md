# Asset Drop: Project Brief

Chintan Gajjar · 23 December 2026 · Draft v1

## The idea

A Mac menu bar app that files assets into your existing project folders. Drag a file onto the icon, click a project, done.

## The problem

Client files arrive in Downloads, chats and email. Opening each project folder and subfolder to file them is slow and easy to get wrong.

## Who it’s for

Motion designers and video editors who keep a separate folder for each project. You are the first user.

## How it works

1. Choose your main projects folder once.
2. Drag one or more files onto the menu bar icon.
3. Pick a project from the list.
4. The app copies each file into the matching subfolder.

## Version 1 features

- Project list read from your main folder, with search and recent projects first
- Sorting by file type: video to Footage, audio to Audio, images to Graphics, everything else to References
- A choice of subfolder when a project uses different names, remembered for next time
- Optional renaming as Project\_Type\_Date\_v01
- Undo for the last drop

## Safety rules

- Originals are copied, never moved or deleted.
- Existing files are never overwritten; the version number goes up instead.
- Everything stays on your Mac.

## Not in version 1

File conversion, cloud sync, pinned active project, multiple main folders and Touch Bar support.

## Build approach

SwiftUI for the screens, with a little AppKit (Apple’s older Mac toolkit) so the menu bar icon accepts dragged files. Proposed minimum system: macOS 14.

## Build order

1. Menu bar icon that accepts a dropped file
2. Project list from your main folder
3. Copy into the right subfolder
4. Renaming and undo

## Done when

You can file a client asset into the correct project in under five seconds, without opening Finder, and nothing is ever lost or overwritten.
