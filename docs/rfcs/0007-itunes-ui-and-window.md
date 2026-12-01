# RFC 0007: iTunesUI and the iTunesJson Window

Status: Draft (2026-11-30). Nothing in this RFC is built. It depends on RFC 0006, the `iTunesArchive` target and its API. [#1009](https://github.com/bolsinga/itunes_json/pull/1009) made `iTunesJson.app` open a "Hello, world!" window when it is launched without arguments, and that is the starting point.

## Summary

Turn the `iTunesJson` app window into a place to look at the archive database, and give other packages the same views.

- **`iTunesUI`** is a new SwiftUI target in the package. It shows an archive: its counts, then ranked lists of the top artists, albums and songs, with Markdown export. It works only in the types of `iTunesArchive` (RFC 0006) and never sees SQLite. It builds for every platform that has SwiftUI, and it is not part of the package on Linux.
- **The app** is macOS. It asks where the git repository and the database are, remembers both, and has menu commands to create and update the archive database.
- **Step 1.** The window asks for the two locations, the menu creates and updates the database ("Create" clears, "Update" does not), and once there is a database the window shows the number of artists, songs, albums and plays. After a cold launch it finds a database made in an earlier session.
- **Step 2.** The window shows the top N artists, songs or albums by play count, for all time or for one year. The list can be copied and exported as Markdown.

The window is also a workbench: the author will add other reports, and generate SwiftUI and Markdown from the data.

## Targets

```
iTunesJson.app      macOS: locations, file pickers, menu commands, the coordinator
   |        \
iTunesUI     iTunes            SwiftUI views and models | commands, git (Repository)
   |           |
iTunesArchive                  ArchiveReading, ArchiveMaintaining, app types (RFC 0006)
```

- **`iTunesUI`** depends only on `iTunesArchive`. It has no `#if` for platforms, `canImport` or otherwise. Everything platform-specific is passed in by the host.
- **Every SwiftUI platform.** There is no reason to leave one out, so `iTunesUI` builds for macOS, iOS, tvOS, watchOS and visionOS. Its views use only controls that exist on all of them. (`Stepper`, for example, is not on tvOS, so N is chosen with a `Picker` over fixed values.)
- **The app is macOS.** File pickers, the stored locations, the archive step and the menu are in the app target, so `iTunesUI` needs none of them.
- **Not on Linux at all.** `Package.swift` declares the `iTunesUI` target, its tests and its library product only when the package is built on macOS (`#if os(macOS)` in the manifest), and macOS builds for every Apple destination. On Linux the package has no such target. The condition is in the manifest and not in a source file. It describes the machine that builds the manifest and not the destination, so cross-compiling to Linux from a Mac would still include `iTunesUI`, unless only the other targets or products are built. `swift build` and `swift test` on a Mac build and test it.
- **CI.** The iOS Simulator build in `main.yml` also builds `iTunesUI`, and so do builds for tvOS (`-destination 'generic/platform=tvOS Simulator'`), watchOS and visionOS. The tvOS SDK and simulator runtime are on GitHub's macOS runners, and a runtime may need a download step.

## The window

### `iTunesUI`

- **The views are a function of `(state, actions)`.** `ArchiveWindowView(state:, actions:)` holds no logic, so a `#Preview` per state needs no fake store: a ready state with fixtures, a failed state, a long list.
- **The model** is an `@Observable @MainActor final class`. It takes an `ArchiveReading` or a database location, and an optional `ArchiveMaintaining` (RFC 0006), and holds one `enum` state:

  ```swift
  public enum ArchiveWindowState: Equatable {
    case noDatabase                     // nothing at the stored location yet
    case needsRecreate                  // another schema version, or needs repair
    case ready(ArchiveCounts)           // the database opens, show counts
    case working(ArchiveProgress, last: ArchiveCounts?)   // create or update running
    case cancelling
    case failed(message: String)
  }
  ```

  A host with no `ArchiveMaintaining` (an iOS or tvOS product that ships its own database) gets a model that can only open and show. A host that has one gets create and update as actions.
- **Follow the location.** A small wrapper view builds the model with `.task(id: url)`, so a changed location makes a new model.
- **Progress.** A `ProgressView(value: applied, total: total)` and a Cancel button, the last counts still shown, no estimate of the time left (a snapshot's cost varies), and a `.cancelling` state while the run stops. Cancel cancels the `Task` that runs the stream (RFC 0006, "Cancellation").
- **A cold launch** opens the given location and goes to `.ready` if a previous session made a database.
- **No file pickers.** The model is handed a location and never asks for one.

### The macOS app

- **Stored locations.** `@AppStorage` for the repository location, the database directory and the database name (`itunes` by default, like `--file-name`). They belong to the whole app, so they are not `@SceneStorage`, which restores per scene and can be discarded by the system. `@SceneStorage` is for per-window state: the subject, period and N in step 2. It lives in the views and not the model, and the period is stored as an `Int` (0 for all time, else the year) and the subject as its `String` raw value.
- **Locations are plain `URL`s.** `@AppStorage` supports `URL`. The app is not sandboxed (its entitlements file is empty), so a path chosen in one launch works in the next. A sandboxed app would instead need to store a security-scoped bookmark.
- **Picking.** `fileImporter` with `.folder` for the repository and for the database directory. The window asks for the repository, then the database location, and then builds the `iTunesUI` model.
- **Validation.** A repository is valid if it is a git directory with snapshot tags, and the window says which check failed ("Not a git repository", "No snapshots found"). A database is valid if it opens read-only and has the expected schema version (`archivestate`). A restored year is checked against `playYears()`.
- **One run at a time, owned by the app.** An app-level coordinator, held in the `App` and given to each window's model, owns the run and serializes runs. `WindowGroup` makes a model per window, and `@AppStorage` is shared, so per-window state would allow two writers on one file and a location that changes under a run. The coordinator copies the locations when a run starts, and closing a window does not cancel the run. Quitting during a run asks first. The app holds a `ProcessInfo` activity (no idle sleep, no App Nap) while a run lasts.
- **Menu commands.** `CommandMenu("Archive")` has "Create Archive Database…" (which passes `clear`, after confirming if a database exists) and "Update Archive Database". They reach the front window with `focusedSceneValue` (not `focusedValue`, which is lost when focus moves between subviews) and `@FocusedValue`. The value is a small `ArchiveActions { create: (() -> Void)?, update: (() -> Void)? }`, and `nil` means disabled, which is also what no focused window gives. The menu is disabled while a run is working. A button in the window does the same.
- **The maintainer.** The app builds the `ArchiveMaintaining` from `iTunes`, with the repository and the database file.

## Step 2: top lists and Markdown

- **Controls.** A picker for the subject (artists, songs, albums), a picker for the period (all time, or a year from `playYears()`), and a picker for N. All three are `@SceneStorage`.
- **The list.** A `List` of `RankedItem`: rank, title, and for an album its artist, and for a song its artist and album, and the plays. Rows are focusable so the list scrolls with a remote.
- **Markdown** is a `FormatStyle` in `iTunesUI`, a standard Foundation formatter, so it reads `items.formatted(.markdown(title: "Top 25 artists of 2024"))` and also works with `Text`. It needs no SwiftUI. It makes a numbered list with the period in the title, for example `1. Title, Artist, Album (12 plays)`, and has no date. It is tested in the `iTunesUI` tests without a view.
- **Copy and export are injected.** No SwiftUI call puts text on the pasteboard on every platform without UIKit or AppKit, which would need a platform conditional. `iTunesUI` declares an environment value (an `@Entry`, such as `exportMarkdown: ((String) -> Void)?`) and shows the buttons only when it is set. The macOS app sets it with `NSPasteboard` and a save panel, an iOS host can set it with `UIPasteboard` or a `ShareLink`, and a host that sets nothing shows no buttons.
- **Generating SwiftUI.** The same layering applies: the data is app types from `iTunesArchive`, and the views and generators are in `iTunesUI`.

## Testing

- **Core logic** is in `iTunesArchive` (RFC 0006).
- **The model** takes an `ArchiveReading` and an optional `ArchiveMaintaining`, so its transitions are tested without a window, in an `iTunesUI` test target that runs on macOS inside the same manifest condition.
- **Markdown** is a string comparison.
- **Previews** for each `ArchiveWindowState`.
- **The macOS app** has a test target for its glue (the coordinator, validation, the stored locations). Anything with logic is kept out of the views.

## Plan

1. RFC 0006 first: the split, the `Database` changes, the API, and the commands using it.
2. Step 1: the `iTunesUI` target (conditional in the manifest) with the model and views, and in the macOS app the coordinator, stored locations, pickers and menu. Add the `iTunesUI` builds for each platform to CI.
3. Step 2: the lists, the Markdown `FormatStyle`, and the injected copy and export.
4. Later: more reports as new queries in `iTunesArchive`, and the formatters moving to their own target when a second one needs it.
