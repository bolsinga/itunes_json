# itunes_json
This uses the [iTunesLibrary framework](https://developer.apple.com/documentation/ituneslibrary) or [MusicKit](https://developer.apple.com/musickit/) to create JSON representing your music library. This JSON contains every field possible, with compatibility with the iTunes.plist file that used to be created before macOS Catalina.

It can backup to a file or commit to a git repository for listening history. The files will be committed to git with a tag indicating the snapshot date (as well as a version). It will not write over existing tags.

`tunes backup --report` prints what is wrong in the library right now, which is the data to fix in Music, and does not back anything up. The archive database (below) is built from that git history, and `tunes counts` and `tunes top` read it.

To have a regular backup schedule, run this as a LaunchAgent. In macOS Sequoia, it must be run in an application bundle with permission to use the Music Library, or it will re-request Music Library permission on every launch. The `iTunesJson` directory is that application: an Xcode project that gives `tunes` a bundle identifier and `NSAppleMusicUsageDescription`, and uses this package as a local package. Run with `tunes` arguments (as the LaunchAgent does), it is the command line tool. Opened from the Dock or Finder, with no arguments, it shows a window.

The package also builds on Linux, which has no Music library, so `backup` cannot read one there.

The json output of this program is also used as input to [web generator](https://github.com/bolsinga/web_generator), which creates [www.bolsinga.com](https://www.bolsinga.com)

## Archive

The archive is useful when there is listening history in a git repository created by this program. It allows the data to be mined.

The code for the archive database is the `iTunesArchive` library, which builds on Linux too. [RFC 0006](docs/rfcs/0006-itunes-archive-target.md) describes its API.

### archive
This will iterate through a git repository and build an archive database of all the artists, albums, songs and plays. Each snapshot is applied in order, oldest first, and a snapshot that the archive already has is not applied again, so running it again only adds the newer snapshots. The database follows [RFC 0005](docs/rfcs/0005-derived-archive.md): the catalog comes from the newest data, and the play counts, play dates and dates added come from the history. Problems in the data are written to the `findings` table, and not fixed.

- `--clear` deletes the database first, to build it again from the whole history. A database of another schema version has to be built again this way.
- `--verify` rebuilds the history into a temporary database and fails if it differs from the archive.

### counts and top
These read the archive database, and cannot change it. `tunes years` prints the plays, the play time and the number of snapshots of each year. `tunes years --year 2026` prints the plays and play time of one year, and `--month 3` of one month of it, in this machine's time zone. A play counts in the month of its date, so where snapshots were far apart, the plays that a snapshot found with only the last of them dated are all in that month. `tunes report` prints a Markdown report of all time, or of one `--year`, or `--month` of it: the plays, the play time, the artists played and the albums played through in order (from the plays with times, as `top album --by through` counts them), then tables of the albums played through the most times, the most played artists by plays, and for a year or a month the albums of the songs from that year played through the most. An album played through is of the year that most of the songs played are from. `--top` sets how many each table has (10). The window's Summary report shows the same, in the words of its language. `tunes counts` prints how many artists, albums and songs it has and how often songs were played. `tunes top artist|album|song` prints the most played, by `--by plays` (the default) or `--by time`, which adds up the duration of every play, for all time or for one `--year` in this machine's time zone, up to `--limit` (10). `--released` counts only the plays of the songs from a year, their Year in Music, so `tunes top album --year 2026 --released 2026` is the most played new albums of 2026. They count everything the history has seen, including what Music no longer has, and the plays are the archive's own total, which keeps plays that Music lost when it reset a count. `tunes top album --by through` ranks albums instead by the times they were played through in order, as the In Order report counts it: at least 80% of the album's tracks, one after another, in track order. Albums played through the same times share a rank, and every album tied with the last place is printed, so the list can be longer than `--limit`. Only plays with times show the order they were played in, so it covers the days since the snapshots started dating the plays, and it prints those days first, or those of the `--year`. All four take `--file` for the database (`itunes.db`). For example, after `tunes archive --output-directory ~/music`, `tunes top song --year 2025 --file ~/music/itunes.db` prints the ten most played songs of 2025.

## Future
Back up to a single already existing database file, instead of many snapshots of data. Music will only tell you the last time a song was played. This database will have all the times it was played. I have backup data dating to 01/01/2006 to work with.
