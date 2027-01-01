# itunes_json

Swift package that snapshots the Music library to JSON, commits each snapshot to a git repository tagged by date, and mines that history into SQLite databases. The CLI is `tunes`. See `README.md` for usage and `docs/rfcs/` for design detail.

## Layout

- `Sources/iTunesArchive/` is the cross-platform library for the archive database: `Track`, `Database`, the schema and the fold (`Archive/`). It has no git, ArgumentParser or Music frameworks, and builds on Linux. See RFC 0006.
- `Sources/iTunes/` is the library for the commands, git and the Music sources, and it depends on `iTunesArchive`. `Sources/iTunes/Program.swift` is the real root command (`backup` is the default subcommand). Subcommands live in `Backup*` and `Archive/`.
- `Sources/tunes/Program.swift` is only an `@main` shim.
- `Tests/iTunes/` and `Tests/iTunesArchive/` use Swift Testing (`@Test`).
- `iTunesJson/` is the Xcode app that wraps the package so macOS remembers the Music Library permission. Its project uses the package at the repo root as a local package (`relativePath = ..`), and `iTunesJson/iTunesJson/main.swift` chooses what to run. With `tunes` arguments it calls `iTunes.Program.main()`. Launched from the Dock or Finder, with none, it opens the SwiftUI app (`ITunesJsonApp`).

## Build and test

- `swift build`. It also builds on Linux, where `iTunesLibrary` and `MusicKit` are left out by `canImport`, `Logger` comes from `Logger+Linux.swift` and SQLite from the `CSQLite` target (needs `libsqlite3-dev`).
- The app: `xcodebuild -skipPackagePluginValidation -project iTunesJson/iTunesJson.xcodeproj -scheme iTunesJson -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO`. CI builds it in the `build` job, after the package tests.
- Warnings are errors. Every Swift target of the package has `.treatAllWarnings(as: .error)`, and the app's project has `SWIFT_TREAT_WARNINGS_AS_ERRORS` and `GCC_TREAT_WARNINGS_AS_ERRORS`. A warning the compiler downgrades, such as a concurrency warning inside `#expect`, stays a warning, so CI's `build-without-warnings` action fails on any `warning:` in the build of the package and its tests, and then runs `swift test -v`. The app scheme in Xcode does not build the package's tests, so run them to see theirs.
- Before pushing, run `swift format format --in-place --recursive Sources Tests Package.swift iTunesJson` and `swift format lint --strict --recursive Sources Tests Package.swift iTunesJson`. CI fails on a change or a finding. Mark a deliberate lint finding with `// swift-format-ignore: <Rule>`.
- The CI jobs, the shared actions and the `iTunesLibrary` guard for the iOS and tvOS builds are in RFC 0001.
- `swift-tools-version:6.4`, macOS 27 / iOS 27 / tvOS 27. All dependencies are pinned with `exact:`.

## Conventions

- As little as possible is `public` (issue #1113). Give each declaration the narrowest access that works, and check who uses it rather than copying the access of the code next to it.
  - `public` is only for what something outside the package uses, which today is the macOS app. A member of a `public` or `package` type is internal unless it says otherwise, so each member that others use says `public` or `package` itself.
  - `package` is for what another target of the package uses, such as a result type of `iTunesArchive` that `iTunesUI` shows.
  - Internal is for what only its own target uses. `private` or `fileprivate` is for a detail of one file. The tests reach internal code with `@testable import`.
  - A Swift file has at most one top-level `public` or `package` type, and the file is named after it. A `package` type gets its own file, just as a `public` one does. The file may also hold the internal, `private` or `fileprivate` declarations that its type needs, such as a view's `…Content`.
  - An internal type that more than one file uses gets its own file too, named after it, such as `ByMonthPicker.swift`. An internal type stays in another type's file only if that file alone uses it, or that type's own extension files (`EstimateBuckets` in `ListeningHistory+Estimate.swift`, which only `ListeningHistory+` files use), or it shares `fileprivate` members with the rest of its file, so that moving it would widen their access (`AlbumNameCache` in `DiscNames.swift`). A file named for a family of small related types may keep them together, such as `ChangeFormatStyles.swift` and `SnapshotRows.swift`.
  - An extension file such as `ListeningHistory+Fading.swift` adds `public` or `package` members to a type, and the types that it returns go in their own files.
  - Test files are not covered: one may keep several suites and their support types.
- Strict Swift 6 concurrency. Anything crossing tasks is `Sendable`. `Database` is an `actor`. Streams use `AsyncThrowingStream.makeStream()` fed from `Task.detached`. No Combine.
- Logging: each file declares `fileprivate static let x = Logger(category:)`. Contexts carry a `loggingToken`.
- The command line tools are not localized. In `tunes`, `iTunes` and `iTunesArchive`, command names, help strings and output are plain English strings.
- The window is localized (issue #1086). `iTunesUI` has `Localizable.xcstrings`, its only resource, and the package's `defaultLocalization` is `en`. The app has its own `iTunesJson/iTunesJson/Localizable.xcstrings` for its menus, prompts and alerts, and needs no `#bundle`, since it is the main bundle. A build in Xcode adds new strings to the catalogs. All of the window follows the rules below. Errors that `iTunesArchive` describes stay English, because the command line shares them.
  - A package looks up strings in the app's bundle unless told otherwise, so every string names the bundle: `Text("Copy", bundle: #bundle, comment: …)` and `LocalizedStringResource("…", locale: locale, bundle: #bundle, comment: …)`. Without `#bundle` the string stays English, with no error.
  - Wording functions take a `locale: Locale` (views pass `@Environment(\.locale)`, the Markdown its own `locale`) and look their words up in it. Every string has a comment for the translator.
  - Counts go through the shared format styles in `CountFormatStyle.swift` (`.songs`, `.plays`, `.albums`, `.newArtists`, `.days`, `.musicTime`), whose plurals are catalog variations. Never pick a plural with `count == 1 ?` or by adding "s".
  - A sentence is one localized string with its values in it, never pieces joined with `+` or `joined`. Lists use `.list(type:)`, percentages `.percent`, and Markdown tables `MarkdownTable`.
  - Tests pin the locale (`en_US`) so they do not depend on the machine.
- Tests do not use `Task.sleep`, because timing makes them flaky. Wait on a signal instead, such as a gate or an `AsyncStream`. See `Tests/iTunesArchive/ArchiveEngineTestSupport.swift`.
- Use 2-space indentation (matches existing files).

## Before you change something

Read the RFC for the area first. Each lists what the code does, its known problems and its open questions.

- **Backup and git history ([RFC 0001](docs/rfcs/0001-backup-pipeline.md)).** The git tags and commit messages are an on-disk contract, and changing the `Track` output rewrites every future diff. The known problems with the sources (MusicKit, the daylight saving bug) are listed there.
- **Reading the history ([RFC 0003](docs/rfcs/0003-history-iteration-commands.md)).** How the repository and its tags are read, and the memory use of `archive`. Reading a repository has no tests.
- **The archive ([RFC 0005](docs/rfcs/0005-derived-archive.md)).** `archive` folds the history into a database with its own schema (`Sources/iTunesArchive/Archive/`). Read the RFC before changing its rules, and change the RFC when you change them.
- **The `iTunesArchive` target ([RFC 0006](docs/rfcs/0006-itunes-archive-target.md)).** Implemented. It moved the archive database code out of `iTunes` into a cross-platform target with one API (`ArchiveStore`, `ArchiveMaintaining`), which the commands and the UI use. Read it before changing how the archive is read or written.
- **The `iTunesUI` target and the window ([RFC 0007](docs/rfcs/0007-itunes-ui-and-window.md)).** A draft. The SwiftUI target and the macOS app window that creates and shows the archive. Read it before changing the app.
- **Listening analytics ([RFC 0008](docs/rfcs/0008-listening-analytics.md)).** A draft. Time series and statistics on the plays: trends, the life of an album, sessions and forecasts, with the estimate of plays that snapshots did not date. The same charts by the date a song was added. Read it before changing how plays are counted over time.

## RFCs

| RFC | Topic |
|---|---|
| [0001](docs/rfcs/0001-backup-pipeline.md) | Sources, Track, git snapshots and tags, CLI, CI |
| [0002](docs/rfcs/0002-patch-and-repair.md) | Removed: patch and repair (kept for the record) |
| [0003](docs/rfcs/0003-history-iteration-commands.md) | Repository, tag order, reading the history, tests, roadmap |
| [0004](docs/rfcs/0004-sqlite-schema.md) | Removed: the schema of the old normalized and flat databases (kept for the record) |
| [0005](docs/rfcs/0005-derived-archive.md) | Archive: derive the archive database from the history, without repair (implemented) |
| [0006](docs/rfcs/0006-itunes-archive-target.md) | The `iTunesArchive` target and its API (implemented) |
| [0007](docs/rfcs/0007-itunes-ui-and-window.md) | The `iTunesUI` target and the iTunesJson window (draft) |
| [0008](docs/rfcs/0008-listening-analytics.md) | Listening analytics: time series, statistics and charts of the plays (draft) |

RFCs 0001 and 0003 describe existing behavior (as of 2026-11-25), except `archive`, which RFC 0005 describes. `patch`, `repair`, `batch`, `query` and the database outputs of `backup` are removed, and RFCs 0002 and 0004 are kept for the record. Keep the RFCs in sync when changing the area they cover.
