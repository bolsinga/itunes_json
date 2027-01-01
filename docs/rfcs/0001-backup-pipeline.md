# RFC 0001: Backup Pipeline

Status: Documented (describes existing behavior)

## Summary

`tunes backup` (the default subcommand) reads the user's Music library, converts each item to a `Track`, optionally reduces the list, sorts it, and writes it out as JSON. With `--json-git` the JSON is committed to a git repository and tagged with the snapshot date. Existing tags are never overwritten. This RFC covers that path, the build and CI setup, and the permission notes from the README.

## Motivation

The git history of `itunes.json` is the long-lived record of listening history. The later command `archive` read that history, so the commit and tag format is a de facto on-disk contract. The same JSON feeds the web generator described in README.md. A contributor changing `Track`, tag naming, or the git flow needs to know what other code depends on them.

## Detailed design

### Targets and build (Package.swift)

- swift-tools-version 6.4. Platforms are macOS 27, iOS 27 and tvOS 27.
- Library `iTunesArchive` (`Sources/iTunesArchive`) has `Track`, the `Database` and the archive fold, and builds everywhere including Linux (RFC 0006). Library `iTunes` (`Sources/iTunes`) has the commands, the git code and the Music sources, and depends on it. Executable `tunes` (`Sources/tunes/Program.swift`) is only an `@main` shim that calls `Program.main()`.
- The real root command is `Sources/iTunes/Program.swift` (`Program`, an `AsyncParsableCommand`). Its subcommands are `BackupCommand` and `ArchiveCommand`. `defaultSubcommand` is `BackupCommand`, so `tunes --json-git ...` and `tunes backup ...` are equivalent.
- Dependencies are all pinned with `exact:`: swift-argument-parser, GitLibrary (bolsinga), PackageBuildInfo (bolsinga) and swift-collections.
- `PackageBuildInfoPlugin` runs as a build plugin on `iTunesArchive`. `Sources/iTunesArchive/Version.swift` exposes `iTunesVersion = PackageBuild.info.version`. This version string goes into every commit message.
- The command line tools are not localized. The window's `iTunesUI` target is, with a String Catalog that is the package's only resource (issue #1086).
- On Linux (CI job `linux`), `iTunesLibrary` and `MusicKit` do not exist, so `canImport` guards leave them out and `--itunes` and `--musickit` throw. SQLite comes from the `CSQLite` system library target (`libsqlite3-dev`), and logging from the `Logger+Linux.swift` shim over swift-log.
- Tests are in `Tests/iTunes` and use Swift Testing (`import Testing`).

### CI (.github/workflows)

`main.yml` (`push-and-prs-on-main`) runs on push and PR to `main`. `release.yml` (`release-builds`) runs the same jobs when a release is published. The `build` job uses the runner label `xcode-27`, and `linux` and `format` run on `ubuntu-latest`. The shared steps are composite actions in `.github/actions`, so the two workflows do not repeat them.

- **`build`** is one job with several steps. It builds the package and its tests with the shared `build-without-warnings` action, which fails on any warning in the build (the package treats warnings as errors with `.treatAllWarnings(as: .error)`, and the action catches the ones the compiler downgrades, such as those inside `#expect`), runs `swift test -v`, builds the `iTunesJson` scheme of `iTunesJson/iTunesJson.xcodeproj` for macOS with code signing off, then builds the package's own scheme, `itunes_json-Package`, for `generic/platform=iOS Simulator` and `generic/platform=tvOS Simulator` in one `xcodebuild -skipPackagePluginValidation` call. That scheme has every target (`iTunesArchive`, `iTunes`, `iTunesUI` and `tunes`), so one call checks them all on both platforms, without starting `xcodebuild` and resolving the packages once for each. There is no separate `xcodebuild` macOS build of the package, because `swift test` and the app build both compile the library for macOS. The app is a step of `build`, and not a job of its own, so each run needs only one Mac runner.
- **`linux`** (`main.yml` only) runs `swift build` and `swift test` on `ubuntu-latest` in a `swift:6.4-jammy` container (Ubuntu 22.04, so the saved `tunes` runs on it and newer), after installing `libsqlite3-dev`. It keeps the package building without `os`, `SQLite3`, `iTunesLibrary` and `MusicKit`. `backup` has no source there, since neither Music framework exists.
- **`format`** runs the `check-format` action over `Sources`, `Tests`, `Package.swift` and `iTunesJson`, on `ubuntu-latest` in a `swift:6.4-jammy` container, so it does not wait for a Mac runner. Move the container and Xcode to a new Swift version together, so that both format the same way. It formats in place with `swift format` and fails if that changed any file, then runs `swift format lint --strict` and fails on any finding. A deliberate finding is marked with `// swift-format-ignore: <Rule>` above its statement or declaration.
- **Retries.** `retry.yml` (`Retry macOS`) runs after each run of those two. GitHub cancels a job that has waited 15 minutes for a Mac, which fails the run, so this runs such a job again, up to 3 times. It leaves a run alone when anything else in it failed, or when somebody cancelled it. Each of its runs is named for the run's title and branch, and its summary links the pull request, the commit and the attempt it looked at, and says whether it ran the jobs again.
- **`setup-xcode`** selects the newest installed Xcode of the minimum version's major release (27.0 here) and fails if it is older than the minimum. It also accepts the license, runs first launch, and prints the SDKs and destinations.
- **`build-without-warnings`** runs `swift build --build-tests`, keeps its output, and fails if any line has `warning:`.
- **Warnings in the app.** The `iTunesJson` project sets `SWIFT_TREAT_WARNINGS_AS_ERRORS` and `GCC_TREAT_WARNINGS_AS_ERRORS`, so a warning in the app fails the `build` job and the build in Xcode.

The iOS and tvOS builds matter because the library must compile on both. That is why the iTunesLibrary code is wrapped in `#if canImport(iTunesLibrary)`. Dependabot proposes updates to the actions weekly.

### Data flow

```
BackupCommand.run()
  -> Source.gather(reduce:)               Source+Tracks.swift
  -> BackupCommand.emit(tracks)
       guard non-empty -> sorted() -> jsonData() -> Output.emit or GitBackupContext.write
```

### Sources (Source.swift, Source+Tracks.swift)

`Source` has two cases, exposed as flags through `EnumerableFlag` in `BackupCommand.swift`. The flag names are derived by ArgumentParser, so the flags are `--itunes` (default) and `--musickit`.

- **iTunesLibrary** (`Track+MediaItem.swift`) builds each Track from an `ITLibMediaItem`. It uses `ITLibrary(apiVersion: "1.1")` and `allMediaItems`, in `Track.gatherAllTracks()`. The whole file is under `#if canImport(iTunesLibrary)`. Where the framework is absent, `Source.gather()` throws a local `iTunesError.notAvailable`. Most zero or unset numeric fields are omitted so they encode as absent. The exceptions are `year`, `trackNumber` and `totalTime`, which are copied as they are, so a zero is in the JSON (see "Missing values" in RFC 0004).
- **MusicKit** (`Track+Song.swift`) calls `MusicAuthorization.request()` and logs the status with `Logger` (category `musickit.authorization`). It then issues a `MusicLibrarySectionedRequest<Album, Song>` and builds Tracks from the sections. Many fields are commented out because MusicKit does not provide them. MusicKit output is therefore sparser than iTunesLibrary output.

After gathering, `Source.gather(reduce:)` does three things:

1. With `--reduce`, `Track.reducedTrack` (`Track+Reduce.swift`) drops everything that is not `isMusic` (podcasts, voice memos, TV shows, apps, books, video, and so on; `Track+SQLEncodable.swift`). It then applies `Track.pruned` (`Track+Prune.swift`), which keeps only the fields the SQL schema and history need.
2. `duplicateAndEmptyFieldsRemoved` (`Track+ReduceFields.swift`) turns empty strings into nil. It also drops `sort*` fields that merely repeat the unsorted field. This always runs, so git diffs stay small.
3. `namesPrecomposed` (`Track+PrecomposedNames.swift`) turns the song name, album, artist and album artist into Unicode normalization form C, so accents are stored precomposed (`è` as U+00E8 and not `e` and U+0300). Both forms are valid UTF-8 and look the same, but SQLite, JSON and Java compare them as different, so a decomposed name does not match the same name stored precomposed (web_generator joins artists by name). It uses canonical equivalence only, so ligatures and full-width letters are left alone. The sort names, every other field and the location are not changed. A snapshot from before this has the names as Music gave them, and the history is not rewritten.

### Track (Track.swift and extensions)

`Track` is a flat `Codable, Hashable, Sendable` struct. Property names map to the iTunes.plist keys in trailing comments, and most are optional. Only `name` and `persistentID` are required. Dates are ISO8601 strings. `isrc` is the only non-plist field. Output order comes from `Track+Comparable.swift`. SQL-encodable (music) tracks sort first, then by artist (falling back to album artist), album, disc number and track number. A stable sort keeps JSON diffs deterministic, so changing this ordering rewrites history diffs. Other extensions cover patching (`Track+Patch.swift`), DB rows (`Track+RowSong.swift`, `Track+RowAlbum.swift`, `Track+RowPlay.swift`, `Track+DatabaseRow.swift`) and `Track+SQLEncodable.swift`.

### CLI options (BackupCommand.swift)

| Option | Meaning |
|---|---|
| `--itunes` / `--musickit` | `Source`. Default is itunes. |
| `--json` (default), `--json-git` | `Destination`. |
| `--reduce` | Minimal, music-only tracks. |
| `--report` | Prints what is wrong in the library now (RFC 0005, `ArchiveReport`) instead of writing anything: the data to fix in Music. The library is what the next snapshot will have, so it is also a preview of it. It reads the library with the same source and `--reduce`, and ignores the destination. |
| `--output-directory <dir>` | Created (with intermediate directories) if missing. |
| `--file-name <name>` | Defaults to `iTunes-yyyy-MM-dd` (`String+DefaultName.swift`). The extension comes from the destination: `.json`. Ignored by `--json-git`, which always writes `itunes.json`. |

`validate()` rules:

- `--json-git` requires `--output-directory`, which is the repository.
- With no output directory, `--json` writes UTF-8 to stdout.

`Destination` (`BackupCommand.swift`) is `.json` or `.jsonGit`. `Output` (`Output.swift`) is `.file(URL)` or `.standardOut`. Files are written with `.atomic`. An empty track list throws `noTracks`, so a failed or unauthorized read cannot overwrite a backup or create an empty commit. (`--sql-code`, `--db` and `--flat` wrote SQL and databases of the schema in RFC 0004, and were removed.)

### Git backup (`--json-git`)

Files: `GitBackupContext.swift`, `Git+Backup.swift`, `Repository.swift`, `URL+BackupFile.swift`, `Backup.swift`, `String+GitNames.swift`, `TagParser.swift`, `StructuredTag.swift`. Git itself comes from the `GitLibrary` package, via `Implementation.subProcess(directory:)`. That means it shells out to the `git` binary.

`Repository.backupFile` is always `<output-directory>/itunes.json`, and `--file-name` is ignored here. The directory must already be a git repository.

Sequence (`Git.backup` in `Git+Backup.swift`):

1. `git status` to check the repo is valid. Then `checkout main`. The branch name is hardcoded.
2. Find the tag prefix with `describeTag()`, the latest tag. `GitBackupContext.tag` parses it with `TagParser.tagPrefix`. It falls back to `"iTunes"` (`GitBackupContext.defaultTag`) if there is no tag or it cannot be parsed. This lets a repo keep a custom prefix.
3. Write the JSON atomically to `itunes.json`.
4. `git add`, then `git diff`. The code treats a thrown error as "there are changes". The assumption is that GitLibrary's `diff()` throws when the staged diff is non-empty and returns when it is empty.
5. Compute the name and commit or tag it (see below).
6. `git push`, `git push --tags`, then `gc`. A remote must be configured, or the command fails after the local commit and tag already exist. A failed git command throws GitLibrary's `GitCommandError`, whose description has the command, its exit status and what git wrote to its standard error (from GitLibrary 3.1.0), so the log says why a push failed, such as `git push failed (push(128)): fatal: …`.

### Tag and commit format

- Base name is `<prefix>-<yyyy-MM-dd>`, from `String.defaultDestinationName` using today's date in the local timezone. Example: `iTunes-2026-11-25`.
- `String.calculateBackupName(from:)` looks at existing tags for that prefix that start with the base name. It strips `-empty` and takes the highest. If none exist it uses the base name. Otherwise it applies `nextTag`, which appends or increments a two-digit suffix: `iTunes-2026-11-25`, then `.01`, then `.02`, and so on. This is how "never overwrite existing tags" works: every run produces a new unique name.
- `Backup.noChanges` appends `-empty` (`Backup.swift`). In that case no commit is made, and the tag points at the current HEAD. Example: `iTunes-2026-11-25.01-empty`. The `-empty` suffix is ignored when computing the next number.
- `Backup.changes` creates a commit whose message is `"<tagName>\n<version>"`. The second line is the `PackageBuildInfo` version of the tool, and the commit is then tagged with `tagName`.
- `TagParser` has two patterns: `tagPrefixAndStamp` matches `<prefix>-YYYY-MM-DD[.NN]` and `tagVersion` matches `<root>-V<n>` or `<root>.V<n>`. The regexes define them. A tag that is only ASCII is read by hand, which is much faster for a repository with many tags, and any other tag is left to the regexes. The tests check that both say the same. `StructuredTag` (`root`, `version`, `stamp`) renders as `root-V<version>-<stamp>`. Ordering is by root, then version, then stamp. Its `next` bumps the version. `Tag<Item>` and the `Tagged` protocol (`Tag.swift`, `Tagged.swift`) pair a tag name with an item (for example `Tag<Data>`).

### Permissions and scheduling (README.md)

- For scheduled backups, run `tunes` as a LaunchAgent.
- Since macOS Sequoia, the process needs to be in an application bundle that has Music Library permission (`iTunesJson/` is that application, an Xcode project that uses this package as a local package). Otherwise it asks for permission on every launch. The app's `main.swift` runs `Program.main()` when there are arguments after the executable name, other than Xcode's `-NSTreatUnknownArgumentsAsOpen`, and otherwise opens a SwiftUI window.
- A bare SwiftPM executable has no Info.plist and no entitlement, so permission prompts are not persistent. This repo does not contain the app bundle.

## Edge cases and gotchas

- Same-day reruns produce `.01`, `.02` tags. Reruns with no changes still make `-empty` tags. They do not commit.
- Tag selection depends on string prefixes. A custom prefix that is a prefix of another (for example `iTunes` and `iTunesTest`) can match the other's tags in `allMatchingTags` (`starts(with:)`).
- A failed push leaves a local commit and tag. The next run still works and picks the next name.
- Version numbers in commit messages change whenever the package is released. Tools that parse history should not rely on them.
- Existing history was produced with older tag shapes. The regexes accept `-` or `.` before the version, which is why they look loose.
- `--reduce` changes the JSON contents. Mixing reduced and unreduced backups in one repo creates noisy diffs and may confuse `archive`.

## Decisions

- **`main` is not configurable.** It stays hardcoded in `Git+Backup.swift`.
- **`--file-name` is documented as ignored for `--json-git`, not rejected.** Rejecting it would break an existing launch agent that passes it. It can be revisited.
- **`-empty` tags stay.** A run with no changes still tags, as evidence that it ran. Without the tag there is no way to tell a skipped run from one that found nothing.
- **CI runs on Linux too.** The package builds and its tests pass on Linux, so the `canImport` guards are checked on every PR ([#1004](https://github.com/bolsinga/itunes_json/issues/1004)).

## Known issues

- **MusicKit is incomplete.** The MusicKit source is implemented but does not fully work as expected. See [#405](https://github.com/bolsinga/itunes_json/issues/405).
- **Daylight saving bug in the source data.** The dates in the data from Music have a daylight saving time bug, regardless of whether iTunesLibrary or MusicKit is the source. See [#328](https://github.com/bolsinga/itunes_json/issues/328).
