# RFC 0006: The iTunesJson Window and an Archive Query Layer

Status: Draft (2026-11-29), for discussion, revised after a first round of review (see "Review"). Nothing in this RFC is built. [#1009](https://github.com/bolsinga/itunes_json/pull/1009) made `iTunesJson.app` open a "Hello, world!" window when it is launched without arguments, and that is the starting point.

## Summary

Turn the `iTunesJson` app window into a place to look at the archive database (RFC 0005), and to learn how to ask that database good questions from Swift.

- **Step 1.** The window asks where the git repository is and where the database goes, and remembers both. A menu has "Create Archive Database" (which passes `clear`) and "Update Archive Database" (which does not). Once there is a database, the window shows how many artists, songs, albums and plays it has.
- **Step 2.** The window shows the top N artists, songs or albums by play count, for all time or for one year. The list can be copied, and exported as Markdown.
- **Structure.** The non-UI code is cross-platform and lives in the existing package, so it builds on Linux. It speaks in app-level types. The SwiftUI is in a separate target (iOS, macOS and tvOS), so other packages can depend on it, and that target is not part of the package at all on Linux. It has no platform `#if` and never sees SQLite. Choosing locations with file pickers, and running create and update, are macOS-only and live in the macOS app.

The window is also a workbench. The author plans to use it for other reports and for generating SwiftUI and Markdown from the data, so the query layer is designed to grow by adding a type, not by changing a protocol.

## Motivation

`archive` builds a clean database (RFC 0005: 15,849 songs, 936 artists, 1,390 albums and 114,347 play rows, which add up to 193,615 plays, at the time of writing), and the only way to look at it is the `sqlite3` command line. Using it takes SQL that is easy to get subtly wrong. The review of this RFC found three such mistakes in its own first draft of the SQL (see "Querying"): plays counted twice, a year that never matches, and a "plays" figure that counted rows and not plays.

`iTunesJson.app` exists only to have an `Info.plist` so macOS remembers the Music permission (RFC 0001). It is run by a LaunchAgent with arguments. Since #1009 it can also be opened from the Dock, and today that shows a placeholder.

There is also a learning goal. The author wants to work out, with review, how to write SQLite queries from Swift for this data in particular, so the first queries (four counts, then top N) should be small and well tested, and the layer under them should be one that more queries can sit on.

## Goals and non-goals

Goals:

- A window that asks for, remembers and validates the repository and database locations.
- Create and update from the app, with progress and cancellation.
- Counts, then ranked lists, all from app-level value types.
- Markdown export of the lists, as a pure function that is tested without showing a view.
- A library target another package can use to show the same views, on iOS, macOS and tvOS, with no platform `#if` in it.
- The non-UI code builds and tests on Linux (RFC 0001, CI job `linux`). The UI target does not exist there, rather than existing and compiling empty.

Non-goals:

- Replacing the CLI. `tunes archive` stays, and the app calls the same code.
- Writing to the database from the UI other than by running the archive step.
- Backing up from the window. Reading Music (MusicKit, `iTunesLibrary`) stays in `backup`. The window never needs the Music permission.
- File pickers, or creating the database, on iOS or tvOS. A product that uses the UI there already knows where its database is. See "Platforms".

## Detailed design

### Targets and dependency direction

Today everything is in the `iTunes` target: the CLI, `Database` (an `actor`), the archive, the Git code and the Logger shims. Almost all of it is `internal`. The proposal has three library targets, with the arrows pointing down, and the macOS app on top:

```
iTunesJson.app      macOS only: locations, pickers, menu commands, running archive
   |        \
iTunesUI     iTunes      SwiftUI views and models (iOS, macOS, tvOS) | CLI and git (everywhere)
   |           |
iTunesArchive            cross-platform: Database, queries, app types
   |
CSQLite (Linux) / SQLite3 (Apple)
```

- **`iTunesArchive` (new, non-UI).** The `Database` actor, `DatabaseStorage`, the schema, the typed queries, and the app-level types move here. It does not import ArgumentParser, GitLibrary or SwiftUI. A package that only wants to read an archive pulls nothing else in.
- **`iTunes` (existing).** It keeps `backup`, `archive`, the repository and the archive writer, and depends on `iTunesArchive`.
- **`iTunesUI` (new, SwiftUI).** It depends only on `iTunesArchive`. It has the views and the model for browsing an archive, the Markdown formatting of the lists, and takes everything platform-specific as input (see "The window"). It has no `#if` for platforms, `canImport` or otherwise, so it builds for iOS, macOS and tvOS as written.
- **Not on Linux at all.** `Package.swift` declares the `iTunesUI` target, its tests and its library product only when the manifest is built for macOS, iOS or tvOS (`#if os(macOS) || os(iOS) || os(tvOS)` around those entries, an allow-list so other platforms are left out too). On Linux the package has no such target. The condition is in the manifest and not in a source file. Its limit is that a manifest conditional describes the machine that builds the manifest and not the destination, which matters when cross-compiling (see "Risks"). `swift build` and `swift test` on a Mac do build and test it, which is wanted.
- **tvOS in the manifest.** `Package.swift` lists only `.macOS(.v27)` and `.iOS(.v27)`. Without a `.tvOS(.v27)` entry the deployment target for tvOS is old enough that `@Observable` and `#Preview` do not compile. Adding it is part of step 1.

Moving `Database` is bigger than a rename. The review listed what comes along:

- **`package` access.** `ArchiveWriter` is an `extension Database` that uses `Database.PreparedStatement(string:db:)`, `prepare`, `DatabaseError`, `Row`, `Value`, `Database.Context` and `DatabaseStorage`. All must become `package`, and `Row` and `Value` explicitly `Sendable`. The public surface of `iTunesArchive` is only what the UI needs.
- **Tests.** `@testable import iTunes` does not reach `iTunesArchive`'s internals. The tests that use `Database` (`DatabaseJournalTests`, `ArchiveWriterTests`, `ArchiveReaderTests`, `ArchiveDriverTests`, `ArchiveVerifyTests`) need `@testable import iTunesArchive`, or an `iTunesArchiveTests` target. `DatabaseJournalTests` moves with the code.
- **The Logger shim.** `Logger+Linux.swift` and `Logger+Category.swift` are used by `Database` and five other files, so they move to `iTunesArchive`. The shim must exist in one module only or `Logger` becomes ambiguous. It is `package`, not `public`, and it is not re-exported.
- **Dependencies.** `CSQLite` and `swift-log` (Linux) move to `iTunesArchive`, and `iTunes` stops linking them directly.
- **Name.** `iTunesArchive` is easy to confuse with the existing internal `ArchiveReader`, which reads the archive back for `--verify`, so one of them might be renamed.

This is its own PR, with no behavior change, and the macOS and Linux CI jobs and the iOS Simulator build all pass.

### App-level types

The UI works in value types that mean something to the app, and never in `Row`:

```swift
public struct ArchiveCounts: Sendable, Equatable {
  public var artists: Int      // rows of artists, "in the archive"
  public var songs: Int        // rows of songs, "in the archive"
  public var albums: Int       // rows of albums, "in the archive"
  public var plays: Int        // SUM(plays.delta), not the number of rows
}

public enum RankingSubject: String, Sendable, CaseIterable, Codable { case artist, album, song }

public enum PlayPeriod: Sendable, Hashable {
  case allTime
  case year(Int)             // a calendar year in the machine's time zone
}

public enum RankedItemID: Sendable, Hashable {
  case artist(Int), album(Int), song(String)    // the song's itunesid is TEXT end to end
}

public struct RankedItem: Sendable, Hashable, Identifiable {
  public var id: RankedItemID
  public var rank: Int
  public var title: String       // the artist, album or song name
  public var subtitle: String?   // an album or song's artist
  public var plays: Int
}
```

`@SceneStorage` takes an `Int`, a `String` or a `RawRepresentable` of one of them. `RankingSubject` has a `String` raw value. The period is stored as an `Int` (0 for all time, else the year), converted at the edge.

The UI depends on a small protocol, so it can be previewed and tested with fakes, and on the types above:

```swift
public protocol ArchiveReading: Sendable {
  func counts() async throws -> ArchiveCounts
  func top(_ subject: RankingSubject, in period: PlayPeriod, limit: Int) async throws -> [RankedItem]
  func playYears() async throws -> [Int]
}
```

`ArchiveStore` (an `actor` over one read-only connection) implements it. Behind it, each question is a query type:

```swift
package protocol ArchiveQuery: Sendable {
  associatedtype Output: Sendable
  var sql: String { get }
  var arguments: [String: Database.Value] { get }      // by name, see "Querying"
  func decode(_ rows: [Database.Row]) throws -> Output
}

public struct TopPlays: ArchiveQuery { /* subject, period, limit */ }
public struct Counts: ArchiveQuery { /* four statements */ }
public struct PlayYears: ArchiveQuery { /* the years that have plays */ }
```

A new report is a new type with its SQL, its arguments and its decoder, and one method on the store and the protocol. Only the fake needs updating. The query types are `package` because only the store runs them. The conformance to `ArchiveQuery` is not visible to other packages, which is intended, and whether another package may add a report is an open question below.

The UI does not have to be abstracted from the app types themselves. The goal is only that the UI does not import SQLite, build SQL strings or know column names.

### Querying SQLite from Swift

What the review verified against the real database (schema version 6; 114,347 rows in `plays`, 193,615 plays, 91 successors), and what it changes.

**The `Database` API needs these changes first**, because the first draft would have returned wrong answers without an error:

- **Bind by name, and throw on a mismatch.** `execute(query:arguments:)` binds only when the statement's parameter count equals the number of arguments. Otherwise it runs with every parameter unbound, which is NULL, and no error. A mistake in `:year IS NULL OR ...` would then silently return the all-time list for a year. Arguments become `[String: Value]` bound with `sqlite3_bind_parameter_index`, and a name that is missing or extra throws.
- **A read-only mode.** `Database.init` always opens `READWRITE | CREATE` and runs `PRAGMA journal_mode = DELETE` and `synchronous`. It gets a flag that opens `SQLITE_OPEN_READONLY`, skips the pragmas and never runs `prepareArchive()` (its `CREATE` statements fail read-only). Opening a missing file read-only fails, which is wanted.
- **A busy timeout.** There is none anywhere today, on the writer or the reader, although the first draft said the store "sets" one. Both connections set `sqlite3_busy_timeout` (about 5 seconds).
- **`BEGIN DEFERRED` for reads.** `execute(query:)` wraps every query in `BEGIN TRANSACTION`, which is deferred and fine, but spelled out for the read path. It also returns `[[Row]]` and the queries here use one statement, so a `query(sql, arguments) -> [Row]` is added.
- **Typed access to a `Row`.** `Row` is an array of `(column, value)` pairs, and a missing column is a silent `nil`. Throwing accessors (`int`, `string`, `optionalString`, with `Int(exactly:)`) are added, and every `decode` uses them, so a renamed column fails in the test and not on screen. `Value` has only integer, string and null. A report with an average or a duration needs real, and that is added when one does.
- **A path, not a URL string.** `DatabaseStorage.name` is `url.absoluteString`, which relies on `SQLITE_OPEN_URI`. A path with a `?`, a `#` or a space is fragile, so it should use `path` (or percent-encode a `file:` URI on purpose).

**Plays and what they are.**

- **`plays` has one row per play date, with a `delta`.** The number of plays is `SUM(delta)`: 193,615, against 114,347 rows. `SUM(delta)` per song equals the song's final `count` for every song (0 mismatches). Step 1 shows `SUM(delta)` as "plays".
- **Successors are excluded, not remapped.** The first draft joined every play through `finalsuccessors` to credit it to the song that remains. The fold (RFC 0005, #983) already writes the carried play under the successor's own `itunesid`, so the remap counted it twice: "Unwrapped, Ungiven" scored 4 and has 3. The correct ranking is a plain join with the old (successor-pointing) songs left out. In the real data the totals are 193,594 plays without the old rows, and 193,615 with them. The 4 rows (5 plays) of removed songs that are not successors still count, correctly. `finalsuccessors` (66 successors point at another successor) is not needed for plays.
- **A year is a half-open range, in the machine's time zone.** `plays.date` is a UTC string, always 20 characters, so text comparison is safe. The model converts the year to `[lo, hi)` in Swift, using the machine's time zone, fixed when the view is made so daylight saving does not matter, and the UI shows the zone. A UTC year puts a play at 11 pm on December 31 in the next year. Comparing `substr(p.date, 1, 4) = :year` is also a bug in its own right: `substr` returns text with no affinity, so a bound integer never matches (0 rows measured for 2024, against 7,483 rows and 7,552 plays as text). A range avoids it, and the plan and the 6 to 7 ms time are the same.
- **Ties.** `ORDER BY plays DESC` alone is not deterministic. Add a tiebreak (name, then id).

The corrected all-time and year query for artists (the subject chooses the `JOIN` and `GROUP BY`):

```sql
SELECT a.id AS id, a.name AS title, SUM(p.delta) AS plays
FROM plays p
JOIN songs s ON s.itunesid = p.itunesid
JOIN artists a ON a.id = s.artistid
WHERE p.itunesid NOT IN (SELECT itunesid FROM successors)
  AND p.date >= :lo AND p.date < :hi          -- both omitted for all time
GROUP BY a.id
ORDER BY plays DESC, a.name, a.id
LIMIT :limit;
```

**Performance.** Measured on the real database: about 19 ms for artists for a year, about 60 ms all-time, about 82 ms for albums. The plan is a scan of `plays`, a search on the primary key of `songs`, and temporary B-trees for the grouping and ordering. No index and no materialized successor map are needed, and none are added. (The first draft's query took about 87 ms, with a recursive view rebuilt as a co-routine.) Measure again with `EXPLAIN QUERY PLAN` when a report is added.

**Locking.** The archive uses the rollback journal (`journal_mode = DELETE`, so the database is one file). A reader gets `SQLITE_BUSY` only while a writer holds the pending or exclusive lock, at commit, and the writer's commit waits for readers' shared locks. Queries here take well under a second, so a busy timeout on both connections is enough. Rules: never keep a statement or a transaction open across an `await`, finalize or reset a statement right after use, and do not query while an update is running. A read-only connection cannot roll back a hot journal that a crashed update left, so `SQLITE_READONLY` and `SQLITE_CANTOPEN` become a "needs repair" state. WAL is not used: it needs the `-wal` and `-shm` files, and a read-only open needs write access to the directory.

**What the counts and the lists mean.**

- **Counts.** `artists`, `songs` and `albums` are table rows, labeled "in the archive". They include 91 songs that are successors, 96 removed songs and 551 songs with no plays, so 15,849 songs is 15,758 once the successors are left out. The `tracks` view is not a count of songs either: it has one row per play, 114,807 rows for 15,758 distinct songs. A library figure ("in the library now") is a later second number, made with `COUNT(DISTINCT itunesid)`.
- **Top songs.** By `itunesid`, successors excluded. By (artist, name) instead, "(Intro)" by Tom Waits has 99 plays across 6 ids, and 557 (artist, name) pairs have more than one `itunesid`. That is a toggle for later (`GROUP BY s.artistid, s.name`), and the list title says which it is.
- **Top artists and albums.** An artist's plays are their songs' plays, using the song's artist. A compilation album belongs to its album artist (RFC 0005, "Catalog rules"). 980 songs have an album artist that differs from the song artist, so the artist and album rankings can disagree.

**Libraries.** Hand-written SQL with typed decoding, and no library, for now. The reason is to learn the SQL. A library would be a dependency to pin and to build on Linux, and the review could not confirm the Linux and Swift 6 state of any of them (GRDB, SQLite.swift, StructuredQueries and SQLiteData; the last two bring macro and swift-syntax cost). Revisit at roughly 8 to 10 queries, if the repeated `decode` code is what hurts, and then take only a record-decoding layer and keep the SQL text.

**Where SQL lives.** In multi-line string literals next to the query type, one query per type. `.sql` resources would bring `Bundle.module` into the package for no gain.

**One actor, one connection.** `ArchiveStore` is an actor over one read-only `Database`, so queries are serialized. That is enough for this data. `decode` runs on the caller's side, since rows are `Sendable` values.

### Creating and updating (macOS and Linux only)

The archive step needs `git` (GitLibrary's `Subprocess`), which exists on macOS and Linux and not on iOS or tvOS.

- **A library entry point, not argv.** `ArchiveCommand.runArchive` is private and `print`s the summary. It becomes a function in `iTunes`, such as `archive(repository:database:clear:progress:) async throws -> ArchiveSummary`, which `tunes archive` and the app both call. The menu does not launch a subprocess with `--clear`. Passing `clear: true` is the same thing as the flag.
- **Create deletes the file.** `--clear` removes the database file (`FileManager.removeItem`) and replays every snapshot. The window's read-only store must close its connection before Create and reopen after it. A full replay took about 9 minutes on a Mac (40 on the Linux box). Update applies only snapshots after the newest tag. Create asks for confirmation when a database already exists.
- **Cancellation needs code that does not exist.** `archiveSnapshots` has no `Task.checkCancellation()`, and `OrderedReads` starts its prefetch reads with `Task.detached` (`ArchiveDriver.swift`), which a cancelled parent does not cancel. To cancel cleanly, the loop checks between snapshots, the prefetch moves into a task group or a cancellation handler, a `CancellationError` is not turned into the archive's own error, and cancelling ends the running `git` subprocess. A snapshot is applied in one transaction, so a cancelled run leaves a usable archive, and "Update" continues from it.
- **One run at a time, owned by the app.** `WindowGroup` makes a model per window, so "disabled while working" per window would allow two writers on one file, and `@AppStorage` is shared, so a location changed in one window changes live in all of them. An app-level coordinator (held in the `App`) owns the run, serializes runs, and snapshots the locations when a run starts. Closing a window does not cancel the run. Quitting during a run asks first.
- **A long run.** The app holds a `ProcessInfo` activity (no idle sleep, no App Nap) while it runs.
- **Progress without a non-escaping closure.** The run reports `ArchiveProgress(applied, total)` by an `AsyncStream`, or an `@escaping @Sendable` callback, and not a non-escaping closure that the main-actor model cannot keep.
- **Schema versions.** An archive of another schema version is rejected by `archive` unless `--clear` (RFC 0005). The window shows that as "This database needs to be created again", and offers Create.

### The window (step 1)

The window is split by who can know what.

**`iTunesUI` (every Apple platform, no `#if`).** It owns what to show once there is a database, and what each state looks like:

- **The views are a function of `(state, actions)`.** `ArchiveWindowView(state:, actions:)` holds no logic, so a `#Preview` per state needs no fake store: a ready state with fixtures, a failed state, a long list.
- **The model.** An `@Observable @MainActor final class` takes a database location (or an `ArchiveReading`) and an optional updater, and holds one `enum` state:

  ```swift
  public enum ArchiveWindowState {
    case noDatabase                     // nothing at the stored location yet
    case needsRecreate                  // another schema version, or needs repair
    case ready(ArchiveCounts)           // database opens, show counts
    case working(ArchiveProgress, last: ArchiveCounts?)   // create or update running
    case cancelling
    case failed(message: String)        // a message, so states compare for equality in tests
  }

  public struct ArchiveUpdater: Sendable {          // optional, given by the host
    public var run: @Sendable (_ clear: Bool) -> AsyncThrowingStream<ArchiveProgress, any Error>
  }
  ```

  A host that has no updater (every iOS and tvOS product) gets a model that can only open and show. A host that has one gets create and update as actions.
- **Follow the location.** `@State var model = Model(url:)` does not follow a changing `@AppStorage` value, so a small wrapper view builds the model with `.task(id: url)` (or `.id(url)`).
- **Progress.** A `ProgressView(value: applied, total: total)` with a Cancel button, the last counts still shown under it, no ETA (the cost of a snapshot varies), and a `.cancelling` state while the run stops.
- **Opening an existing database.** On a cold launch the model opens the given location and goes straight to `.ready` if a previous session made one.
- **No file pickers.** The model is handed a location. It never asks the user for one.
- **Step 2 controls** use only what tvOS has. N is a `Picker` over fixed values (10, 25, 50, 100), and not a `Stepper`, which tvOS does not have. Rows are focusable so a list scrolls with the remote.

**The macOS app (`iTunesJson/`).** It owns what only macOS has: where the repository and database are, the archive step, and the menu.

- **Stored locations.** `@AppStorage` for the repository location, the database directory and the database name (default `itunes`, like `--file-name`). These belong to the whole app, so they are not `@SceneStorage`, which restores per scene and can be discarded by the system. `@SceneStorage` is for per-window UI state, such as the subject, period and N in step 2, and it lives in the views, not the model.
- **Locations as `URL`, or as bookmarks.** The app is not sandboxed today (the entitlements file is empty), so a plain `URL` works. A sandboxed app loses access across launches unless the choice is kept as a security-scoped bookmark (`Data`) and used between `startAccessingSecurityScopedResource` calls. Storing the bookmark now is cheap if it sits behind one accessor, and cannot be tested unsandboxed. See the questions.
- **Picking.** `fileImporter` with `.folder` for the repository and for the database directory. The window asks for the repository first, then for the database location, and only then builds the `iTunesUI` model.
- **Validation.** A repository is valid if it is a git directory with snapshot tags. The window says which check failed ("Not a git repository", "No snapshots found"). A database is valid if it opens read-only and has the expected schema version (`archivestate`). The restored year is checked against `playYears()`.
- **Menu commands.** `CommandMenu("Archive")` with "Create Archive Database…" and "Update Archive Database". They reach the front window through `focusedSceneValue` (not `focusedValue`, which is lost when focus moves between subviews) and `@FocusedValue`. The value is a small `ArchiveActions { create: (() -> Void)?, update: (() -> Void)? }`, and `nil` means disabled, which is also what no focused window gives. Reading `@Observable` state through `@FocusedValue` can be slow to update the menu, so the "disabled while working" change needs to be checked on a real build. A button in the window does the same.
- **Running it.** Create runs the app's coordinator with `clear: true`, after confirming when a database exists, and Update with `clear: false`.

Everything platform-specific is in the app target or passed in, so nothing in `iTunesUI` needs a platform `#if`.

### Top N lists and Markdown (step 2, the next PR)

- **Controls.** A picker for subject (artists, songs, albums), a picker for period (all time, or a year from `playYears()`), and a picker for N. All three are `@SceneStorage`, with the period stored as an `Int` and the subject as its `String` raw value.
- **The list.** A `List` of `RankedItem`, with rank, title, subtitle and plays.
- **Markdown.** `iTunesUI` has a pure function from a ranked list to Markdown, such as `RankedItem.markdown(_ items: [RankedItem], title: String) -> String`. It needs no SwiftUI and is tested in the `iTunesUI` tests without a view. It lives here, and not in `iTunesArchive`, because formatting is presentation and not data access. The cost is that it is not available on Linux or to `tunes`. When a second formatter or a command line use appears, it moves to its own cross-platform target that depends on the app types in `iTunesArchive`. It is a numbered list with the period in the title. A table is optional (its rows need leading and trailing pipes, the repo's style). No "made on" date by default.
- **Copy and export are injected.** There is no SwiftUI call that puts text on the pasteboard on iOS, macOS and tvOS without UIKit or AppKit, which would need a platform conditional in `iTunesUI`. `iTunesUI` therefore declares an environment value (an `@Entry`, such as `exportMarkdown: ((String) -> Void)?`) and shows its buttons only when it is set. The macOS app sets it with `NSPasteboard` and a save panel (or `fileExporter`), and an iOS host can set it with `UIPasteboard` or a `ShareLink`. tvOS leaves it `nil`, so the buttons are hidden. A `Transferable` Markdown type is still worth adding for hosts that want it. (`copyable(_:)` is macOS-only. `ShareLink` and `draggable` are believed to be unavailable on tvOS, which the review could not confirm.)
- **Generating SwiftUI.** The author also wants to produce SwiftUI from the data. The same layering applies: the data to app types in the core, the views in `iTunesUI`. Nothing in step 2 depends on it.

### Platforms

| Platform | `iTunesArchive` | `iTunesUI` | Create or update | Locations |
|---|---|---|---|---|
| macOS | Yes | Yes | Yes, in the app | The app asks (file pickers) and remembers them. |
| iOS / iPadOS | Yes | Yes | No | The product that uses `iTunesUI` knows where its database is and passes it in. |
| tvOS | Yes | Yes | No | Same. |
| Linux | Yes | The target does not exist | `tunes archive` | The command line options. |

iOS and tvOS have no `git` subprocess and no file pickers in this design. The views must build for them, and the model is given a database. How a product on those platforms gets its database file (bundled, downloaded, from iCloud) is its own business.

CI. The `linux` job builds and tests everything that exists on Linux, which does not include `iTunesUI`. The iOS Simulator build in `main.yml` builds scheme `iTunes` today. It should also build `iTunesUI` for iOS (`-scheme iTunesUI`) and for tvOS (`-destination 'generic/platform=tvOS Simulator'`), since the author wants the UI to build for tvOS and nothing in CI compiles for it yet. Whether the runner image has the tvOS SDK is checked when that step is added. A tvOS simulator runtime may need a download.

### Testing

- **Core:** Swift Testing against an in-memory database made with the real schema and filled by the existing `ArchiveWriter` (or inserts). For the ranking: a carried successor (`carried = 1`), a copy (`carried = 0`) and a chain of successors, which fail on the first draft's query. Also a tie, a year boundary in a non-UTC zone, and an empty archive. An argument-count mismatch throws.
- **Every query prepares against the real schema.** A table-driven test prepares each query's SQL, so a schema change that renames a column fails there and not in the UI. Each query also has a test of `decode` on its real output, on a populated and an empty archive.
- **Plans.** An `EXPLAIN QUERY PLAN` check for the top query, so a scan that turns into something worse shows up.
- **Markdown:** string comparison, in the `iTunesUI` tests.
- **UI:** previews for each `ArchiveWindowState`. The model takes the database and the optional updater as inputs, so its transitions are tested without a window, in an `iTunesUI` test target that runs on macOS (inside the same manifest conditional).
- **The macOS app glue:** small, and checked by hand (a build and a run), since the app has no test target. Keep logic out of it. An app test target is an open question.
- **Linux:** the core runs in the existing `linux` job.

## Plan

1. This RFC.
2. Split `iTunesArchive` out of `iTunes` (see "Targets and dependency direction" for what comes along), with no behavior change and every current test passing. Add `.tvOS(.v27)`.
3. `Database` changes for reading: read-only open, a busy timeout, named binding that throws on a mismatch, typed `Row` accessors, `query`. With tests.
4. Make the archive step cancellable and have it report progress, and add the library `archive(...)` entry point that `tunes archive` calls. With tests.
5. Step 1: `ArchiveStore` with `counts()`, the `iTunesUI` target (conditional in the manifest) with the model and views, and in the macOS app the coordinator, the stored locations, the pickers and the menu commands. Add the `iTunesUI` iOS and tvOS builds to CI.
6. Step 2: `TopPlays`, `playYears()`, the lists, Markdown and the injected copy and export.
7. Later: more reports as new `ArchiveQuery` types, and a decision on iOS and tvOS sources.

## Alternatives considered

- **Keep everything in `iTunes`, and add a SwiftUI target that depends on it.** Smallest change. Anything depending on the UI would then also build ArgumentParser, GitLibrary and `Subprocess`, which it cannot use on iOS and tvOS (the package does build there, since CI builds the iOS Simulator). Rejected for the library goal, though step 5 of the plan could be done first if the split is too large.
- **A separate package for the UI.** It would keep Linux out of the manifest, and make the dependency direction explicit. It splits the repo, the RFCs and the CI, and the UI could not be changed with the query layer in one PR. It is the fallback if the manifest conditional causes trouble (see "Risks").
- **A UI target that compiles empty on Linux (`#if canImport(SwiftUI)` around every file).** It keeps one manifest, but puts a platform `#if` in every UI file. The author does not want that, and a target that exists to be empty is a smell.
- **Pickers and the setup flow inside `iTunesUI`, behind `#if os(macOS)`.** It would let another package reuse the setup flow. Rejected for now: that flow exists to run git, which only the macOS app can do, and it keeps `#if` out of `iTunesUI`.
- **A cross-platform copy inside `iTunesUI`.** Needs UIKit and AppKit, so a platform `#if`. Replaced by the injected action.
- **A database library (GRDB, SQLite.swift, a query builder).** Real benefits (type-safe columns, observation, migrations). It is a dependency to pin and to build on Linux, and it hides the SQL the author wants to learn. Revisit later.
- **Shelling out to `tunes archive` with `--clear`.** Easy, but the app would parse text and could not report progress or cancel. Calling the function is the same code the flag runs.
- **The UI depends on `Database` directly.** No new types, but SQL and `Row` would leak into views and every query would be tested through the UI.
- **A protocol with a method per report.** Each new report changes the protocol and every fake. The query-type design avoids that for the queries. The UI-facing `ArchiveReading` does grow by one method per report, and only the fake pays for it.
- **Remapping plays through `finalsuccessors`.** The first draft did this, and it counted carried plays twice.

## Risks

- **The move of `Database`.** It is used everywhere in `iTunes`, its types are used by extensions and tests, and `package` access is new to this code base. It is mechanical but large, and goes in its own PR.
- **The update and the window use one file.** With the rollback journal a reader and a writer block each other. Mitigated by a busy timeout, short queries and not querying during an update. A bug here shows up as `SQLITE_BUSY`. WAL would fix it, and it was avoided so the database stays one file (RFC 0005).
- **Cancelling an archive run.** The step has no cancellation today, and a prefetch uses detached tasks. Cancellation that does not stop `git` or leaves a half-written snapshot would be worse than no cancel.
- **Two windows.** Two models could write one file. The app-owned coordinator is the answer, and needs checking with two windows open.
- **Menu commands and focus.** `focusedSceneValue` has pitfalls when no window is focused, and the "disabled while working" update can lag.
- **The manifest conditional describes the host.** `#if os(...)` in `Package.swift` is evaluated on the machine that builds the manifest. Cross-compiling to Linux from a Mac (with a Swift SDK) would still include `iTunesUI` and fail unless only the `tunes` product or the other targets are built. A native Linux build, which is what CI does, is correct. If the cross build matters, the separate package is the answer.
- **The setup flow is not reusable.** Another package that wants "ask for a repository and create the archive" has to write it. They can reuse the model and views and give them locations.
- **Sandboxing later.** Plain paths stop working if the app is sandboxed. Storing bookmarks from the start avoids a migration of the stored values.
- **Ranking definitions.** "Top songs" depends on definitions that can disagree with how the author thinks of the data (successors, compilation albums, time zone). Showing the definition in the UI helps, and the tests keep the numbers stable.
- **A long full create.** Nine minutes on one machine and forty on another. Progress and cancel are required, not nice to have.
- **tvOS.** Several controls do not exist there, and nothing in CI builds for it yet.

## Review

The first draft was reviewed on 2026-11-29 from four lenses: Swift and packaging, SwiftUI, SQLite, and Swift to SQL. These were four read-only review agents (AI reviewers) who read the RFC and the code. The SQLite reviewer also ran read-only queries on a real archive database. They are not the human experts the author may still want to ask. The author and the drafter checked these claims against the database and the code: the play totals, the successor count, the year comparison, the `Database` argument handling, the `--clear` behavior and the missing tvOS platform. The cancellation claims and the SwiftUI availability claims come from the reviewers and are not verified here. The SwiftUI reviewer could not look up API availability, so each of those is from memory.

What changed in the RFC because of it: the ranking SQL and the plays definition (the biggest correction), the year as a range in the machine's time zone, the list of `Database` changes, the size of the `Database` move, `.tvOS(.v27)`, the cancellation work, one app-owned run, the injected copy and export, the stateless views, the tvOS-safe controls, `ArchiveReading` and the typed ids, and the tests.

## Reviewers and what each is asked next

Questions for the next round, and for human reviewers if the author wants them. These lists are the drafter's.

- **Swift (packages).** Is the manifest allow-list right, and is a separate package better if cross-compiling matters? Is a `package protocol` with an associated type on a public `ArchiveStore` the right shape for other packages adding reports? How should the archive step be made cancellable (task group, cancellation handler, ending the subprocess)?
- **SwiftUI.** Does `focusedSceneValue` with an optional-closure struct update the menu reliably during `.working`? Is an environment `@Entry` the right way to inject copy and export? Which controls and modifiers are really unavailable on tvOS?
- **SQLite.** Is a busy timeout enough while the archive uses the rollback journal, or should the update write to a temporary file and rename it in place, so the reader never sees a half-finished update? Is a hot journal on a read-only open a real case for a daily update?
- **Swift to SQL.** Named binding by `sqlite3_bind_parameter_index`, throwing row accessors and a `decode` per query: right? Where should a report that a different package adds live? Should `ArchiveReading` stay one protocol or be split per screen?

## Open questions

1. **Is the `ArchiveQuery` design right, with `ArchiveReading` for the UI?** Review: yes. A query type per report, behind one store, with the UI on a small protocol.
2. **Target names and the split.** `iTunesArchive` and `iTunesUI` are working names. Review: split before step 1, as its own PR.
3. **Calendar for a year.** Review: the machine's time zone, converted in Swift to a half-open UTC range, with the zone shown. Not UTC.
4. **What "songs", "artists", "albums" and "plays" count.** Review: table rows for the first three, labeled "in the archive", `SUM(delta)` for plays. A library figure later.
5. **Top songs: by `itunesid` or by (artist, name)?** Review: `itunesid`, successors excluded, and a toggle later.
6. **Sandbox and bookmarks.** Plain `URL` until the app is sandboxed, or bookmarks now? Review: bookmarks behind one accessor, since a plain `URL` is lost silently under a sandbox. Not testable unsandboxed.
7. **How does `iTunesUI` start create and update without depending on Git?** An optional `ArchiveUpdater` the host passes in, returning a progress stream, which the macOS app builds from the `iTunes` `archive(...)` function.
8. **The manifest conditional.** Is `#if os(macOS) || os(iOS) || os(tvOS)` around the `iTunesUI` target, its tests and its product acceptable, given it describes the host and not the destination? Review: yes, with the separate package as the fallback.
9. **Where the setup flow lives.** Pickers, stored locations, the coordinator and menu commands are in the macOS app target and are not reusable by another package. Is that right, and should the app get a test target? Review: yes to both.
10. **tvOS in CI.** Add the `iTunesUI` iOS and tvOS builds. Does the runner image have the tvOS SDK and a simulator runtime?
11. **Can a package other than this one add a report?** `ArchiveQuery` is `package`, so another package cannot conform to it. Is that wanted, or should the protocol and `ArchiveStore.run(_:)` be public?
12. **Does the update write to a temporary file and move it into place?** It would remove the reader and writer lock conflict, and leave the old database in place if a run is cancelled or crashes. It changes how `archive` works.
13. **WAL.** Review: no. The window waits.
14. **Markdown shape.** Review: a numbered list with the period in the title, a table optional, no date by default.
15. **Where the formatter lives.** In `iTunesUI` for now (the author's choice), and moved to its own cross-platform target when a second formatter or a Linux or `tunes` use needs it.
