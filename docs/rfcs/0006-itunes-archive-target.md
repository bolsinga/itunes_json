# RFC 0006: The iTunesArchive Target

Status: Implemented (2026-12-01). RFC 0007 builds on it.

## Summary

Move the archive database code out of the `iTunes` target into a new cross-platform target, `iTunesArchive`, and give it one API with app-level types:

- **Reading.** `ArchiveStore` opens an archive read-only and answers questions in value types: counts, and the top artists, albums and songs by play count or by play time, for all time or a year.
- **Writing.** An API creates or updates an archive from a sequence of snapshots, with progress and cancellation. It does not know where the snapshots come from.
- **The commands use it.** `tunes archive` (create, update, `--verify`, `--id-changes`) creates and updates through it, and `tunes counts` and `tunes top` read through it. No command uses `Database` directly.

`iTunesArchive` has no git, no ArgumentParser, no Music frameworks and no SwiftUI. It builds on every platform the package builds on, including Linux.

## Motivation

`archive` builds a clean database (RFC 0005), and the only way to look at it is the `sqlite3` command line. The SQL is easy to get subtly wrong. The code that read and wrote the database was `internal` to `iTunes`, mixed with the CLI, so nothing else could use it. A SwiftUI target (RFC 0007), an iOS or tvOS product that ships a database, and the CLI should all go through one API.

The author also wants to learn how to write good SQLite queries from Swift for this data, and to add many more reports later. The layer should grow by adding a type, not by changing a protocol.

## Targets

```
iTunes              CLI: commands, git (Repository), the Music sources (iTunesLibrary, MusicKit)
   |
iTunesArchive       Database, schema, the fold, Track, the API below. Cross-platform.
   |
CSQLite (Linux) / SQLite3 (Apple)
```

- **`iTunesArchive` (new).** `Database` (the `actor`), `DatabaseStorage`, the schema, the archive fold (`ArchiveState`, `ArchiveWriter`, `PlayFold`, the findings), `ArchiveReport`, and `Track` with its pure extensions (reduce, prune, precomposed names, catalog, music). The Logger shim (`Logger+Linux.swift`, `Logger+Category.swift`) moves with it, and so do `CSQLite` and `swift-log` (Linux).
- **`iTunes` (existing).** The commands, `Repository` and the git code (`GitLibrary`), `Backup`, and the two Music sources, which are extensions of `Track` that need `iTunesLibrary` and `MusicKit`. It depends on `iTunesArchive`.
- **Access.** As little as possible is `public` (issue #1113). The only `public` types are `ArchiveMaintaining` and `ArchiveProgress`, which the macOS app hands to the window. The reading API below, `ArchiveStore` and the analyses of `ListeningHistory` are `package`, since only `iTunes` and `iTunesUI` use them. `Database`, the fold and the queries are internal, and their tests use `@testable import iTunesArchive`.
- **Platforms.** `Package.swift` adds `.tvOS(.v27)` to the `.macOS(.v27)` and `.iOS(.v27)` it declares today. CI builds the `iTunes` scheme for iOS and tvOS, which builds `iTunesArchive` because `iTunes` depends on it.
- **Tests.** Tests of `Database` and the fold use `@testable import iTunesArchive`. `DatabaseJournalTests` moves with the code. Tests of the commands stay in `iTunes`.

The split was its own change, with no behavior change.

## The API

The API works in value types that mean something to a person:

```swift
package struct ArchiveCounts: Sendable, Hashable {
  package var artists: Int
  package var songs: Int
  package var albums: Int
  package var plays: Int        // how often songs were played: SUM(plays.delta)
  package var version: ArchiveVersion?   // the file that was counted, from ArchiveStore.counts()
}

// Which file was read (its device and inode, which a create changes) and when it was last written
// (its modification time and size, which an update changes). Opaque outside the target.
package struct ArchiveVersion: Sendable, Hashable { … }

package enum RankingSubject: String, Sendable, CaseIterable, Codable { case artist, album, song }
package enum RankingMeasure: String, Sendable, CaseIterable, Codable { case plays, playTime = "time" }

package enum PlayPeriod: Sendable, Hashable {
  case allTime
  case year(Int)             // a calendar year in the machine's time zone
  case month(year: Int, month: Int)  // a month, 1 to 12, of a calendar year, for `tunes report`
}

package struct RankedItem: Sendable, Hashable, Identifiable {
  package var id: Int             // identity for a list, not shown
  package var rank: Int
  package var title: String       // the artist, album or song name
  package var artist: String?     // for an album (not a compilation) or a song
  package var album: String?      // for a song
  package var plays: Int
}

package protocol ArchiveReading: Sendable {
  func counts() async throws -> ArchiveCounts
  /// With `released`, only the plays of the songs whose year (`songs.year`) is that one count.
  func top(_ subject: RankingSubject, by measure: RankingMeasure, in period: PlayPeriod, released: Int?, limit: Int) async throws -> [RankedItem]
  func playYears() async throws -> [Int]
  func playsPerYear() async throws -> [YearPlays]
  /// The plays and play time of a year, or of one month of it.
  func plays(in year: Int, month: Int?) async throws -> PeriodPlays
  /// The plays, play time and artists of all time, a year or a month.
  func totals(in period: PlayPeriod) async throws -> PeriodTotals
  func listeningHistory(policy: ListeningPolicy) async throws -> ListeningHistory
  func additionsHistory(timeZone: TimeZone) async throws -> ListeningHistory
}
```

Nobody sees an `itunesid`. A song in a list is its name, artist and album.

**Counts.** They are what a person sees: how many songs, artists and albums, and how often songs were played. Songs that are only another copy of a song under a new persistent ID (the `successors` table, RFC 0005) are not counted as songs. Songs, artists and albums that Music no longer has are counted, because the archive keeps everything the history has seen. Plays are the derived total (`SUM(delta)`, RFC 0005), which keeps the plays that Music lost when it reset a count, and not Music's own `playCount`.

**`ArchiveStore`.** An `actor` over one read-only connection that implements `ArchiveReading`. It opens with `SQLITE_OPEN_READONLY`, so a bug in a query cannot change the archive. It reopens the file when the file has been replaced, so a reader sees a new database after a create (see "Creating and updating").

**Built.** `ArchiveStore` keeps one connection and compares the file's device and inode with the ones it opened, so a file that a create renamed over is reopened before the next question. `close()` closes the connection. `rank` is the position in the list. `playYears()` returns every year from the first play to the last in the machine's time zone, so a year with no plays between them is included. Songs are identified by their `rowid` in `songs`. A hot journal is `ArchiveReadError.interruptedUpdate` (see "Creating and updating"). `tunes counts` and `tunes top` read through the store. No other command reads the database: `--verify` and `--id-changes` already go through the engine and the repository, and `backup --report` reads the library, not the database.

**Query types.** Each question is a type behind the store:

```swift
protocol ArchiveQuery: Sendable {
  associatedtype Output: Sendable
  var sql: String { get }
  var arguments: [String: Database.Value] { get }
  func decode(_ rows: [Database.Row]) throws -> Output
}

struct TopPlays: ArchiveQuery { /* subject, period, released, limit */ }
struct Counts: ArchiveQuery { }
struct PlayYears: ArchiveQuery { }
struct PlaysPerYear: ArchiveQuery { /* years, time zone */ }
struct PlaysInPeriod: ArchiveQuery { /* year, month, time zone */ }
struct TotalsInPeriod: ArchiveQuery { /* period, time zone */ }
struct SnapshotsPerYear: ArchiveQuery { }
```

`Counts`, `TopPlays`, `PlayYears`, `PlaysPerYear`, `PlaysInPeriod`, `TotalsInPeriod` and `SnapshotsPerYear` are built. `TotalsInPeriod` gives a `PeriodTotals`: the plays, play time and artists (of the songs, as a ranking of artists counts them) of all time, a year or a month. `ListeningSummary` reads it with the most played artists, and ranks the albums by the times they were played through in order, of all of them and of the songs from the year of the period (`PlayedThroughWindow`, which `top album --by through` and the Top report share), and writes them as Markdown in one layout, with the words of a `ListeningSummaryWording`: English for `tunes report`, and the locale's for the window's Summary report. A reader that has no plays gets zeros from a default. `MarkdownTable` is in this target too, so the window's reports and `tunes report` make the same tables. A new report is a new type with its SQL, its arguments and its decoder, and one method on `ArchiveStore` and `ArchiveReading`. The query types are internal: the other targets get reports from the store and do not add their own. `listeningHistory(policy:)` (RFC 0008) is the exception to one statement for a question: it reads five in one transaction (`Database.queries`) and makes columns from the rows, and a reader that has no plays gets an empty history from a default. `additionsHistory(timeZone:)` (RFC 0008, Step 7) is the same: `AdditionsHistoryQuery` reads four statements in one transaction and makes a history of the songs added, and a reader that has none gets an empty one.

**Maintaining.** The write side does not know where snapshots come from:

```swift
public protocol ArchiveMaintaining: Sendable {
  func create() -> AsyncThrowingStream<ArchiveProgress, any Error>
  func update() -> AsyncThrowingStream<ArchiveProgress, any Error>
}

public struct ArchiveProgress: Sendable, Equatable {
  public var applied: Int
  public var total: Int
}
```

`iTunesArchive` has the engine: given a database file and a sequence of snapshots (an `ArchiveSnapshotSource`, see "In the code") it applies them in tag order, and reports `ArchiveProgress`. `iTunes` has the type that conforms to `ArchiveMaintaining`: it reads the snapshots from a git `Repository` and passes them to the engine. `tunes archive` and the macOS app (RFC 0007) both use it. Verify (`--verify`) and the persistent ID report (`--id-changes`) are operations on the same type.

## Creating and updating

- **Create** builds into `<name>.db.tmp` in the same directory, deleting a stale one first. When every snapshot is applied it checks the result (`PRAGMA integrity_check`), closes the connection, and renames the file over the real one. A cancelled or failed create leaves the previous database untouched. `--clear` is a create, so a cancelled rebuild leaves the old archive. A reader that has the old file open keeps a consistent view of it, and `ArchiveStore` reopens on the next query.
- **Update** applies the snapshots after the newest tag to the file in place, one transaction each. A crash leaves a hot journal that the next open rolls back to the last committed snapshot, so at most one snapshot is lost, and the next update continues from there.
- **Journal mode stays `DELETE`**, so the database is one file with nothing in sidecars. WAL is not used: it creates `-wal` and `-shm` files and copying only `itunes.db` can drop recent commits, a read-only open of a read-only directory fails, and it does not work on network file systems. A database shipped inside an app is in `DELETE` mode (a `VACUUM INTO` copy makes a compact single file) and is opened read-only.
- **Busy timeout.** Readers and the writer set `sqlite3_busy_timeout` (about 5 seconds). A reader gets `SQLITE_BUSY` only while a writer holds the pending or exclusive lock at commit, and a writer's commit waits for a reader's shared lock. Queries take under 0.1 s, so the timeout is enough. No statement or transaction is kept open across an `await`.
- **Hot journals.** A read-only connection cannot roll back a hot journal that a crashed update left. SQLite reports it as `SQLITE_READONLY_ROLLBACK` (extended code 776), and only that code, so `Database` throws `DatabaseError.hotJournal` for it and `ArchiveStore` throws `ArchiveReadError.interruptedUpdate`. It is at the first `prepare` of a connection, and at the `step` of a connection that has read the schema before, so both are mapped. The store stays read-only, so a question cannot change the archive. Running `tunes archive` (an update) rolls the journal back, and the same store works again with no reopen. `SQLITE_CANTOPEN` and `SQLITE_BUSY` are not mapped: a missing file or no permission is not a repair, and a busy file is a writer in its commit. A journal file that is there is not enough to say a repair is needed, because SQLite does not treat an empty one, one with a zeroed header or one of a live writer as hot, so the code is what decides and the file is not looked at.
- **One writer at a time.** Two `tunes archive` runs on the same file would corrupt each other's view. Create and update take an exclusive `flock` on `<name>.db.lock` next to the database, and a second run fails at once with "Another create or update ... is running". The lock is on the open file, so it ends with the process however it ends. The file stays after a run, and a file that is left over locks nothing.
- **A journal of the old file** that a crashed update left is deleted before a create moves the new file over it, so it is not applied to the new one.

### Cancellation

Cancellation uses Swift concurrency and nothing of its own:

- The operations are `async`. Cancelling the `Task` that runs one cancels the run.
- The loop calls `try Task.checkCancellation()` between snapshots.
- The prefetch of snapshots (`OrderedReads`) starts its reads with `Task.detached`, which are not children of the task that reads. The iterator waits for a read inside `withTaskCancellationHandler`, which cancels every read it has started. (A task group cannot stay open across the calls to `next()`.) A read that fails because it was cancelled is a `CancellationError`.
- The `git` subprocess ends when its task is cancelled: `swift-subprocess` runs its teardown on cancellation, and the teardown always ends with a kill. From GitLibrary 3.0.2 a cancelled call throws `CancellationError`, so `git.status()` and `git.tags()` cancel the run as they are. `OrderedReads` still checks `Task.isCancelled`, because it wraps every other read error in `ArchiveRunError.cannotRead`.
- A `CancellationError` is thrown as is, and is not wrapped in the archive's own error.
- The progress stream's `onTermination` cancels the work when the consumer goes away.

A snapshot is applied in one transaction, so a cancelled update leaves a usable archive and the next update continues from it.

### In the code

- **`ArchiveEngine`** (`iTunesArchive`, `package`) has `create`, `update` and `verify`, which take an `ArchiveSnapshotSource`: `snapshots(after:through:)` gives an `ArchivePlan` of the snapshots in tag order and how many there are, for the progress. `Repository` is a source.
- **`GitArchive`** (`iTunes`) is the `ArchiveMaintaining` of a file and a `Repository`. `ArchiveProgress.stream` makes the progress stream, and ending it cancels the run.
- **Verify** uses the same build as create, into a temporary file, and compares it with the archive.

## Changes to `Database`

`Database` is shared by the writer and the reader, and needs these:

- **Bind by name, and throw on a mismatch.** `execute(query:arguments:)` binds only when the statement's parameter count equals the number of arguments, and otherwise runs with every parameter unbound (NULL) and no error. A mistake in `:year IS NULL OR ...` would silently return the all-time list for a year. Arguments are `[String: Value]` bound with `sqlite3_bind_parameter_index`, and a name that is missing or extra throws. `Value.null` binds NULL explicitly.
- **A read-only mode.** `Database.init` always opens `READWRITE | CREATE` and runs `PRAGMA journal_mode = DELETE` and `synchronous`. A flag opens `SQLITE_OPEN_READONLY`, skips the pragmas and never runs `prepareArchive()`. Opening a missing file read-only fails.
- **A busy timeout**, which nothing set before.
- **`BEGIN DEFERRED` for reads**, and a `query(sql, arguments) -> [Row]` for the single-statement case. `execute(query:)` returns `[[Row]]`.
- **Typed access to a `Row`.** `Row` is an array of `(column, value)` pairs, and a missing column is a silent `nil`. Throwing accessors (`int`, `string`, `optionalString`, using `Int(exactly:)`) are added and every `decode` uses them, so a renamed column fails in a test. `Value` has integer, string and null. Real is added when a report needs it.
- **`Row` and `Value` are explicitly `Sendable`.**

## Queries

Checked against a real archive (schema version 6).

**Plays.** `plays` has one row per play date with a `delta`. The number of plays is `SUM(delta)`, and `SUM(delta)` per song equals the song's final `count` for every song. A ranking is a plain join, leaving out the old songs that a successor replaced. The fold (RFC 0005, #983) already writes a carried play under the successor's own `itunesid`, so counting the old song's rows too would count it twice:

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

The subject chooses the `JOIN` and `GROUP BY`. An artist's plays are their songs' plays, using the song's artist. An album is reported with its artist when any of its songs has one, and a compilation album is reported as the album, with no artist. Songs are ranked by `itunesid` with successors left out, and shown by name, artist and album. A song on a compilation is by its own artist, so it is shown with that artist and the compilation's name as its album, and its plays count for that artist.

**A year** is a half-open range in the machine's time zone. `plays.date` is a UTC string, always 20 characters, so comparing text is safe. The caller turns a year into `[lo, hi)` in Swift, with the zone fixed when the query is made so daylight saving does not matter. `substr(date, 1, 4) = :year` is not used: `substr` returns text with no affinity, so a bound integer never matches (a query for 2024 with the year bound as an integer returns no rows). A UTC year would also put a play at 11 pm on December 31 into the next year.

**Play time.** The time of a song is `SUM(p.delta * s.duration)`, with `duration` in milliseconds (Music's "Total Time", never null and always more than 0). The query always selects both `SUM(p.delta) AS plays` and that `SUM(...) AS playtime`, and `RankingMeasure` only chooses the `ORDER BY`, from a fixed string (never bound), so the joins, the filter and the grouping are the same. The `songs` row has one duration, the latest the archive saw, so an item's time is its plays times the current durations, and it is an approximation if a song was re-encoded or trimmed. A play carried to a successor counts with the successor's duration. A 64-bit sum cannot overflow with a real library. The plan is the same for both orders (checked with `EXPLAIN QUERY PLAN` for each subject), so there is no index and no schema change.

**Plays per year.** The same sums, grouped by year in the machine's time zone, for every year from `playYears()`. `GROUP BY substr(date, 1, 4)` would be the UTC year, so each year is a `[lo, hi)` pair made in Swift and passed in a `VALUES` table (`:y0, :l0, :u0, ...`), and `CROSS JOIN years y ON p.date >= y.lower AND p.date < y.upper` matches each play to its year. `CROSS JOIN` fixes the order of the loops, so `plays` is scanned once and the small table of years is the inner loop, and each play is looked up in `songs` by its primary key. A year with no plays has no row, and the decoder adds it with 0. The sum of the plays of all years is the total of `counts()`.

**Snapshots per year.** `SELECT CAST(substr(date, 1, 4) AS INTEGER), COUNT(*) FROM snapshots WHERE date != '' GROUP BY 1`, over a row for each snapshot. The date is the day in the snapshot's tag, so there is no time zone. `ArchiveStore.playsPerYear()` runs it first, and its years are every year from the earliest of the first play and the first snapshot to the latest of the last play and the last snapshot, so a play dated before the first snapshot is in a year that has no snapshots, which shows how the plays are read. The count is `YearPlays.snapshots`.

**Ties.** `ORDER BY plays DESC` alone is not deterministic. Every ranking breaks ties by the other measure, then name, then id.

**Performance.** Each ranking takes well under a tenth of a second on a real archive. The plan is a scan of `plays`, a search on the primary key of `songs`, and temporary B-trees for the grouping and ordering. No index is added. `EXPLAIN QUERY PLAN` is checked again when a report is added.

**SQL lives** in multi-line string literals next to the query type, one query per type.

**No database library.** The SQL is hand-written with typed decoding. Revisit around 8 to 10 queries, if the repeated `decode` code is what hurts.

## The commands use the API

- `tunes archive` creates and updates through `ArchiveMaintaining`, prints the summary it returns instead of `print`ing inside the step, and `--clear` is `create`.
- `--verify` rebuilds into a temporary file and compares, through the same engine.
- `--id-changes` reads the history through the `Repository`. `backup --report` reads the library, not the database. Neither uses `Database`.
- `tunes counts` and `tunes top` are the commands that read the archive, through `ArchiveStore`.
- `ArchiveCommand` keeps its options and its output.

## Testing

- **Queries** use Swift Testing against a file archive made by the real fold. They cover a tie, a compilation, a limit, a year, a year boundary in a non-UTC zone, a successor and an empty archive. A missing or extra argument throws (`DatabaseReadTests`).
- **Every query prepares against the real schema.** A test prepares each query's SQL, so a schema change that renames a column fails there.
- **Plans.** An `EXPLAIN QUERY PLAN` check that the top query looks up `plays` by index.
- **Create and cancel.** A cancelled create leaves the previous file, and `ArchiveStore` reads the new file after a replace.
- **Successors.** A song that a successor replaced, a chain of successors and a copy (`carried = 0`) are each counted once through the queries.
- **Hot journals.** A journal made from bytes, with a valid header, is reported as an interrupted update before the first query and after one, and the same store works after a read-write open rolls it back. An empty journal and one with a zeroed header are not a problem.
- **The fold and the commands** keep their tests, which run on Linux in the existing `linux` job.

## Plan

1. This RFC.
2. Split `iTunesArchive` out of `iTunes`, with no behavior change and every current test passing. Add the platforms.
3. `Database` changes: read-only open, busy timeout, named binding, typed `Row` accessors, `query`. With tests.
4. The maintaining API, cancellation, progress, create by rename and the lock file. `tunes archive` uses it.
5. `ArchiveStore`, `counts()`, then `TopPlays` and `playYears()`, and the commands `counts` and `top`.

Steps 1 to 5 are built.
