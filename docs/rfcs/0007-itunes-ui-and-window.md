# RFC 0007: iTunesUI and the iTunesJson Window

Status: Draft (2026-11-30). Step 1 is built (2026-12-02): the `iTunesUI` target, the model, the views, and the app's coordinator, stored locations, pickers and menu. Step 2 is built (2026-12-02): the top lists, the Markdown `FormatStyle`, and the injected copy and export. Step 3 is built (2026-12-02): plays per year. It depends on RFC 0006, the `iTunesArchive` target and its API.

## Summary

Turn the `iTunesJson` app window into a place to look at the archive database, and give other packages the same views.

- **`iTunesUI`** is a new SwiftUI target in the package. It shows an archive: its counts, then ranked lists of the top artists, albums and songs, with Markdown export. It works only in the types of `iTunesArchive` (RFC 0006) and never sees SQLite. It builds for macOS, iOS and tvOS, and it is not part of the package on Linux.
- **The app** is macOS. It asks where the git repository and the database are, remembers both, and has menu commands to create and update the archive database.
- **Step 1.** The window asks for the two locations, the menu creates and updates the database ("Create" clears, "Update" does not), and once there is a database the window shows the number of artists, songs, albums and plays. After a cold launch it finds a database made in an earlier session.
- **Step 2.** The window shows the top N artists, songs or albums by play count, for all time or for one year. The list can be copied and exported as Markdown.
- **Step 3.** The window also shows the plays and the play time of each year, from the first play or snapshot to the last, as a bar chart and a list. A second chart under it shows the snapshots of each year, so the plays can be compared with how often they were read. A year with none is shown as 0. It can be copied and exported as Markdown.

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
- **macOS, iOS and tvOS.** `iTunesUI` builds for all three. Its views use only controls that exist on all of them.
- **The app is macOS.** File pickers, the stored locations, the archive step and the menu are in the app target, so `iTunesUI` needs none of them.
- **Not on Linux.** `iTunesUI` does not build on Linux. `Package.swift` declares its target, tests and product only when built on macOS (`#if os(macOS)`).
- **CI.** The iOS Simulator build in `main.yml` also builds `iTunesUI`, and so does a build for tvOS (`-destination 'generic/platform=tvOS Simulator'`). The tvOS SDK and simulator runtime are on GitHub's macOS runners, and a runtime may need a download step.

## The window

### `iTunesUI`

- **The views are a function of `(state, actions)`.** `ArchiveWindowView(state:, actions:)` holds no logic, so a `#Preview` per state needs no fake store: a ready state with fixtures, a failed state, a long list. A host makes it with `ArchiveWindowView(model:actions:)`, so the state and the archive it reads stay inside the package (issue #1113).
- **The model** is an `@Observable @MainActor final class`. It takes an `ArchiveReading` or a database location, and an optional `ArchiveMaintaining` (RFC 0006), and holds one `enum` state:

  ```swift
  enum ArchiveWindowState: Equatable {
    case noDatabase                     // nothing at the stored location yet
    case needsRecreate                  // another schema version
    case interruptedUpdate              // an update stopped in the middle (RFC 0006, "Hot journals")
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
- **Changes from another process** (issue #1106). While `ArchiveWindowView` shows a model, it runs the model's `watch()`, which listens to the entries of the folder of the archive (`FolderChanges`, a `DispatchSource` on the folder). A create by `tunes archive` renames a new file over the old one, and an update makes and removes the journal of SQLite beside it, so either one changes the entries. Each change starts a quiet second again, and then the model reads the counts again. The counts have the `ArchiveVersion` of the file (RFC 0008), so the reports read again only when the file is another one, even if its counts are the same. A change during the window's own run is not read, since the run reads the archive when it ends. Another process that is still writing can fail a read or leave its journal, so only `.ready`, `.noDatabase` or `.needsRecreate` replaces what is shown, and the change that ends the write reads again.
- **No file pickers.** The model is handed a location and never asks for one.

### The macOS app

- **Stored locations.** `@AppStorage` for the repository location, the database directory and the database name (`itunes` by default, like `--file-name`). They belong to the whole app, so they are not `@SceneStorage`, which restores per scene and can be discarded by the system. `@SceneStorage` is for per-window state: the subject, period and N in step 2. It lives in the views and not the model, and the period is stored as an `Int` (0 for all time, else the year) and the subject as its `String` raw value.
- **Locations are plain `URL`s.** `@AppStorage` supports `URL`. The app is not sandboxed (its entitlements file is empty), so a path chosen in one launch works in the next. A sandboxed app would instead need to store a security-scoped bookmark.
- **Picking.** `fileImporter` with `.folder` for the repository and for the database directory. The window asks for the repository, then the database location, and then builds the `iTunesUI` model.
- **Validation.** A repository is valid if it is a git directory with snapshot tags, and the window says which check failed ("Not a git repository", "No snapshots found"). A database is valid if it opens read-only and has the expected schema version (`archivestate`). A restored year is checked against `playYears()`.
- **An interrupted update.** `ArchiveStore` throws `ArchiveReadError.interruptedUpdate` when a crashed update left a hot journal, which a read-only connection cannot roll back (RFC 0006, "Hot journals"). The model maps it to `.interruptedUpdate` and not to `.needsRecreate`, because the two are fixed differently. Another schema version needs a create. An interrupted update needs an update, which rolls the journal back and keeps every snapshot that was applied. The window shows the message of the error and an Update action. A host with no `ArchiveMaintaining` has no action, and shows only the message. The error can come from any question, not only the first one the model asks, so a model that is `.ready` can move to `.interruptedUpdate` when a later question fails. After the update, the same store works again with no reopen.
- **One run at a time, owned by the app.** An app-level coordinator, held in the `App` and given to each window's model, owns the run and serializes runs. `WindowGroup` makes a model per window, and `@AppStorage` is shared, so per-window state would allow two writers on one file and a location that changes under a run. The coordinator copies the locations when a run starts, and closing a window does not cancel the run. Quitting during a run asks first. The app holds a `ProcessInfo` activity (no idle sleep, no App Nap) while a run lasts.
- **Menu commands.** `CommandMenu("Archive")` has "Create Archive Database…" (which passes `clear`, after confirming if a database exists) and "Update Archive Database". They reach the front window with `focusedSceneValue` (not `focusedValue`, which is lost when focus moves between subviews) and `@FocusedValue`. The value is a small `ArchiveActions { create: (() -> Void)?, update: (() -> Void)? }`, and `nil` means disabled, which is also what no focused window gives. The menu is disabled while a run is working. A button in the window does the same.
- **The maintainer.** The app builds the `ArchiveMaintaining` from `iTunes`, with the repository and the database file.

## Step 2: top lists and Markdown

- **Controls.** A picker for the subject (artists, songs, albums), a picker for what to rank by (`TopMeasure`: plays, play time, the sum of the durations of the plays, or for albums only, the times they were played through), a picker for the period (all time, or a year from `playYears()`), a toggle to count only the songs from that year, their Year in Music, so the list is the year's music by its plays that year, and a picker for N. All of them are `@SceneStorage`. The toggle is on its own line, and is off for all time and for the albums played through, which the listening history counts without the songs' years. With it, the title ends "only songs from that year". A stored measure that the subject cannot be ranked by shows as plays, and is kept for when it can again.
- **The list.** A `List` of `RankedItem`: rank, title, and for an album its artist, and for a song its artist and album, and the plays.
- **Played through.** The times an album was played through in order come from the listening history (RFC 0008, Step 6, `AlbumOrder.mostPlayedThrough`), not from the archive's plays. The history is the one that `ReportsView` shares, from the start in the settings, and the runs are found once for it, so a change of the year or of N does not find them again. A line over the list gives the days it covers, those whose plays have times, of the year when there is one (`PlayedThroughDays`), or says that too few plays, or none of the year, have times. The list shows the times, with a shared rank for albums played through the same times and every album tied with the last place, so it can be longer than N, and the Markdown has the line under the title and `1. Title, Artist (played through 3 times)`.
- **Markdown** is a `FormatStyle` in `iTunesUI`, a standard Foundation formatter, so it reads `items.formatted(.markdown(title: "Top 25 artists of 2024"))` and also works with `Text`. It needs no SwiftUI. It makes a numbered list with the period in the title, for example `1. Title, Artist, Album (12 plays, 1h 2m)`, and has no date. A ranking by time says so in the title ("Top 25 artists by play time of 2024"). The time is in hours and minutes, with the seconds left off. It is tested in the `iTunesUI` tests without a view.
- **Copy and export are injected.** No SwiftUI call puts text on the pasteboard on every platform without UIKit or AppKit, which would need a platform conditional. `iTunesUI` declares an environment value (an `@Entry`, such as `exportMarkdown: ((String) -> Void)?`) and shows the buttons only when it is set. The macOS app sets it with `NSPasteboard` and a save panel, an iOS host can set it with `UIPasteboard` or a `ShareLink`, and a host that sets nothing shows no buttons.
- **Generating SwiftUI.** The same layering applies: the data is app types from `iTunesArchive`, and the views and generators are in `iTunesUI`.

## Step 3: plays per year

- **The query** is `PlaysPerYear` in `iTunesArchive`, behind `ArchiveReading.playsPerYear() -> [YearPlays]` (year, plays, play time in milliseconds). It is the same count as a ranking, with the same exclusion of replaced songs, grouped by year instead of by subject (RFC 0006, "Queries").
- **A year is in the machine's time zone**, like the period of a ranking, so it cannot be a `GROUP BY` of the date text, which is UTC. The store reads `playYears()` first, turns each year of the range into a `[lower, upper)` pair of UTC strings in Swift, and passes them as a `VALUES` table that each play is matched to. A year with no plays has no row, and the decoder adds it with 0, so the years are always unbroken. The two reads are not one transaction, so a play added between them is left out until the next question.
- **Reports.** The ready window has a picker for the report ("Top", "Summary", "By Year", "By Month", "On This Date", "Over Time", "Grid", "To Date", "Calendar", "Changes", "Drift", "New or Old" or "Added", `@SceneStorage`, segmented when it fits the width and a menu when it does not; the counts and the picker stay at the top of the window and the Update buttons at the bottom, so a shorter or taller report does not move them) and shows `TopListView`, `SummaryView`, `PlaysPerYearView`, `PlaysByMonthView`, `OnThisDateView`, `OverTimeView`, `MonthGridView`, `YearToDateView`, `YearCalendarView`, `ChangesView`, `LongRunView`, `NewOrOldView` or `AddedView` (RFC 0008). The reports that use the listening history (RFC 0008) share one `ListeningHistoryStore` that `ReportsView` makes for the archive, so the history is read once for the start of the history and the archive that was asked for last, and a report that opens after another does not read it again. It keeps the last two, since By Year with the estimate reads all of the history and the others read it from a year, and beside them the history of the songs added, which Added reads. The charts say what is under the pointer: a bar of By Year, By Month and To Date is outlined and a tooltip has its year or month and its plays, the dots of Over Time have a ring and a tooltip, and a cell of the grid has a help tag. The tooltip is one view that is placed above the point, on its left near the right of the chart, and inside the chart. The app has a settings window (`Settings`, Command-comma) with `ListeningSettingsView`, for the start of the history that the last eight share, for whether By Year shows the snapshots, and for whether it estimates the plays that have no time (RFC 0008, Step 2, off to begin with): then it reads all of the history, shows the estimate stacked on the plays that have a date, in stripes, and the list, the tooltip and the Markdown have both numbers. The latter has a picker for plays or play time, a `Chart` of bars (time in hours), a second `Chart` of the snapshots of each year, which with the number of snapshots in each row of the list and the column of them in the Markdown is shown only when the settings of the app turn it on (off to begin with, since the snapshots are how the plays were found and not something about the music), with its years and the width of its axis labels the same as the first, so they line up, and a list, newest year first. The bars change with an animation when the picker changes.
- **Summary.** `SummaryView` has pickers for all time or a year, the whole year or a month of it, and how many each table has (`@SceneStorage`). `SummaryModel` reads a `ListeningSummary` (RFC 0006): the plays, the play time, the artists played and the albums played through in order, then the albums played through the most times, the most played artists by plays and, for a year or a month, the albums of the songs from that year played through the most. The albums played through come from the runs of the listening history, which `AlbumOrders` finds once for the Top and Summary reports, and the rows are the Top report's `RankedItemRow`. Copy and Export give the Markdown of `tunes report` in the words of the locale (`SummaryWording`). Its play times are in days, hours and minutes (`PlayTimeFormatStyle`, "33 days, 8 hr, 9 min"), since a year's plays run to hundreds of hours, where `tunes report` and the Top report keep hours and minutes.
- **Every play of a month.** The chart of By Month has only the plays that have a time, and no play time. Under it, `MonthTotalsModel` reads the year and each of its months from the archive (`ArchiveReading.plays(in:month:)`, as `tunes years --year --month` prints them) and `PlaysByMonthContent` shows the year's plays and play time, then each month's. Copy and Export add them as a second table. A note says that a month counts every play on its date, so where snapshots were far apart a month can have plays of the months before it, since Music kept the time of only the last play.
- **Markdown** is a second `FormatStyle`, `years.formatted(.markdown(title: "Plays per year"))`, and makes a table with a column each for the year, the plays, the play time and the snapshots. It uses the injected copy and export of step 2.
- **CLI.** `tunes years` prints a line for each year.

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
4. Step 3: plays per year, the report picker, and `tunes years`.
5. Later: more reports as new queries in `iTunesArchive`, and the formatters moving to their own target when a second one needs it.
