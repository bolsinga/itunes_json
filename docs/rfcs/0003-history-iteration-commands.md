# RFC 0003: Reading the History and the Repository Layer

Status: Documented. `batch`, `query` and `transformTracks` were removed once `archive` (RFC 0005) built a good database, and this describes what is left. The code before that PR has them.

## Summary

`archive` reads the JSON backup (`itunes.json`) from every tag of a git repository, decodes each one into `[Track]` and applies it. The mechanism it uses is the `Repository` struct and its extensions. This RFC covers that layer, how the tags are walked, the `archive` command's use of it, and the concurrency, logging and localization conventions, and the tests. It also records why the README's "Future" goal is not met yet.

## Motivation

`backup` writes one snapshot per run, committed and tagged in git. Music only reports the last play date of a song, so the history is the only record of earlier plays. `archive` folds all snapshots into one database. Contributors need to know how the layer is structured before changing it.

## Detailed design

### Repository layer

`Repository` (`Sources/iTunes/Repository.swift`) holds a directory URL and a `git: any Git` from the `GitLibrary` package. It is created with `Implementation.subProcess(directory:suppressStandardErr: true)`, so it shells out to `git`. `backupFile` is the JSON file name inside the directory (`URL+BackupFile.swift`).

`RepositoryArguments` (`RepositoryArguments.swift`) is a shared `ParsableArguments` group. Every command adds it with `@OptionGroup`. Its `--repository` option takes a path. The transform creates the directory if it is missing, then builds the `Repository`.

### Walking git tags

`Repository.snapshots(after:through:window:)` (`Archive/ArchiveDriver.swift`) returns the snapshots in tag order, oldest first. It calls `git.status()`, which throws if the path is not a usable repository, takes `git.tags()` and orders them with `stampOrderedMatching(after:through:)` (`Archive/TagOrder.swift`). A few snapshots are read from git and decoded at once, and one is applied at a time. The JSON is read by hand (`TrackJSONReader`, through `Track.snapshot(from:)`), because `JSONDecoder` looking up the fields of each track by name was most of the processor time of the whole run. The reader takes only the regular JSON that `JSONEncoder` writes, and gives up on anything else (a number with a fraction, a field of another type, a duplicate key, a string that is not UTF-8, a track with no name or ID, and so on), which is then read by `JSONDecoder`, so the tracks and the errors are the ones it gives.

`stampOrderedMatching` (`Array+TagFilter.swift`) first parses each tag name with `TagParser` into a `StructuredTag` (`root`, `version`, `stamp`, for example `iTunes-V12-2025-01-01`). Names that do not parse are dropped. Tags are grouped by `stamp` (the date part). For each date only the highest `StructuredTag` is kept. That is the highest root, then version, then stamp, as defined by `StructuredTag.<`. The result is sorted. So if a `V13` has been added for a date that also has `V12`, only `V13` is read. This is how `repair` rewrites history without duplicating snapshots.

`Tag<Item: Sendable>` (`Tag.swift`) pairs a tag name with a payload. It conforms to `Tagged` (`Tagged.swift`).

### `archive`

`Archive/ArchiveCommand.swift`. Options are `--clear`, `--verify`, `--output-directory`, `--file-name` (default `itunes`) and the repository. RFC 0005 describes what it does and why. It replaced SQL that folded flat per-snapshot databases into the archive, which did not finish on the full history, and which this RFC described before.

1. If `--clear` is given, it deletes `<dir>/<file-name>.db`.
2. It opens the database file and creates the archive schema, or refuses one of another schema version (`prepareArchive`).
3. It reads the snapshots after the newest one the archive has (`Repository.snapshots(after:)`), in tag order, a few at a time.
4. For each one, it reduces the snapshot to valid tracks and findings (`CatalogReduction`), folds the plays (`PlayFold`), updates the in-memory state (`ArchiveState.apply`), and writes the changes in one transaction (`ArchiveWriter`). A rebuild and an update use the same step.

`--verify` rebuilds the history into a temporary database and compares it with the archive. The hidden `--id-changes` lists the tracks whose persistent ID may have changed.

### The "Future" goal

The README's Future goal: back up into a single existing database instead of many snapshots. `archive` is the one-time transformation of the git history into the SQLite database, and it can be run again to add the snapshots since. It is not wired into `backup`, so the nightly backup does not add its snapshot to the archive.

### Concurrency model

- Swift 6 language mode (`swift-tools-version:6.4`, `Package.swift`). Values crossing tasks are `Sendable`: `Track`, `Tag<Item: Sendable>`, row structs and `TableBuilder`.
- `Database` is an `actor` (`Database.swift`). It wraps SQLite3. All calls to it are `await`ed except where noted.
- `Repository` is a plain struct. The `git` property is `any Git` from `GitLibrary`.
- Streams are produced with `AsyncThrowingStream.makeStream()` and filled by `Task.detached`. Generic callbacks are `@escaping @Sendable`.
- `archive` reads a few snapshots ahead, works out the changes of one snapshot at a time, and writes one transaction at a time, so memory does not grow with the length of the history. The changes of the next snapshot are worked out while the transaction of the one before is written, outside the `Database` actor, so two threads are busy. Working them out is three steps (`ArchiveState.prepare`, `fold` and `finish`, which `apply` runs one after the other). Most of `prepare` does not read the state: the music filter, the reduction of the duplicates and of the invalid tracks, and the five album findings, which are functions of the reduced tracks alone, put together in the order they are written. That is done a few snapshots ahead, on other threads (`StagedSnapshot`, `StagedSnapshots`), so the thread that applies the snapshots is left with the part that reads the state. The rows that a snapshot sets in the catalog (`CatalogRows`: the artists and albums in the order they are written, and a row for each song, with the sort names their tracks have) are staged the same way, since they are a function of the tracks alone. The write, which has to be one transaction at a time, is then left with finding the id of each row, comparing it with the mirror of the catalog and writing what changed. What is left of a snapshot once it is applied, which is the strings of every track, is freed on another thread (`SnapshotReleaser`), because freeing them took more than the rest of the work of that thread. The state fills in a number that is invalid in a snapshot and was valid before, and only for a track that lacks one. When it does fill one in, the snapshot is reduced again with it, and when it does not, which is nearly always, the staged reduction is used as it is. They are not worked out one track at a time: the tracks are grouped into albums once (`AlbumIndex`, a row of `albums` is `AlbumIdentity`), and each finding reads the albums, which are many times fewer than the tracks, and goes back to the tracks of the few that have a finding. The two that read the name of every album (the disc names and the title variants) are worked out at the same time as the other three. What they work out of a name, the name without its disc marker and without its suffixes, is kept for the whole run (`AlbumNameCache`, by the bytes of the name), since the albums of a library hardly change from one snapshot to the next and the regular expressions were the longest part of the findings. The music filter works out the part of `isMusic` that depends on the kind once for each kind. At most one transaction is in flight, so the transactions are in tag order. What it holds across snapshots is the state of the fold (`ArchiveState`).
- Commands conform to `AsyncParsableCommand`. `run()` is `async throws`.

### Logging

`Logger+Category.swift` adds `Logger(category:)`, which uses the fixed subsystem `itunes-json.iTunes.resources`. Each file declares its own `fileprivate static let` logger, such as `.archiveDriver` and `.archiveWriter`. `Logger+Token.swift` is an alternative initializer that puts a token in the subsystem. Contexts carry a `loggingToken`, which `append(tag:)` extends for per-tag logs. Messages are `info` level. Where there is no `os` module (Linux), `Logger+Linux.swift` supplies a `Logger` with the same call sites, including `privacy:` in interpolations, that writes with swift-log.

### Localization

Nothing is localized. The package has no resources, and the command name and every abstract and help string are plain Swift literals.

### Support extensions

- `Array+Codable.swift`: `jsonData()` encodes with `.prettyPrinted` and `.sortedKeys`. The output is stable so it works in git.
- `Decodable+Array.swift`: `Self.array(from:)` for a URL (memory-mapped), `Data` or `String`.

### Tests

`Tests/iTunes` uses Swift Testing (`@Test`) against target `iTunesTests`. The suite covers `Tag`, `StructuredTag`, `TagListExtraction` (the tag filter), git name and string helpers (`StringGitName`, `StringPruning`), `GitBackupName` and the journal mode of `Database`. The archive has its own tests: the catalog reduction, the play fold, the state, the writer, the reader, the driver, the report and the comparison with a rebuild. Run them with `swift test`.

Not covered:

- `Repository` and its reading of git. It needs a real git repository.
- `ArchiveCommand`.

## Open questions

1. `archive` can add the snapshots since its last run. Should the nightly backup add its own snapshot to the archive after committing it? The README's Future goal says it should.
2. Should the `Repository` layer be made testable by taking a `Git` stub? The archive's rules are tested on `[Track]` values, and its reading of a repository is not.
