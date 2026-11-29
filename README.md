# itunes_json
This uses the [iTunesLibrary framework](https://developer.apple.com/documentation/ituneslibrary) or [MusicKit](https://developer.apple.com/musickit/) to create JSON representing your music library. This JSON contains every field possible, with compatibility with the iTunes.plist file that used to be created before macOS Catalina.

It can backup to a file or commit to a git repository for listening history. The files will be committed to git with a tag indicating the snapshot date (as well as a version). It will not write over existing tags.

It can also emit SQL (normalized only) or a SQLite3 database (normalized or flat). `tunes backup --sql-code | sqlite3 /tmp/itunes.db` The schema is described in [RFC 0004](docs/rfcs/0004-sqlite-schema.md). Then you can get information such as last playdates in order: `SELECT s.name, a.name, p.date, p.count FROM songs s, artists a, plays p WHERE s.artistid=a.id AND p.itunesid=s.itunesid ORDER BY p.date;` The `plays` table holds the play count Music reports, not the number of plays since the last backup.
The normalized schema is strict by default. In order to allow work to be done while the data may be incomplete, there are options to create the tables with lax schema constraints.

To have a regular backup schedule, run this as a LaunchAgent. In macOS Sequoia, it must be run in an application bundle with permission to use the Music Library, or it will re-request Music Library permission on every launch. The `iTunesJson` directory is that application: an Xcode project that gives `tunes` a bundle identifier and `NSAppleMusicUsageDescription`, and uses this package as a local package.

The json output of this program is also used as input to [web generator](https://github.com/bolsinga/web_generator), which creates [www.bolsinga.com](https://www.bolsinga.com)

## Other Modes

These modes are useful when there is listening history in a git repository created by this program. It allows the data to be mined. Iterations over the data will allow it to populate the database tables with strict schema enabled.

There are two database formats.
- Normalized: It has four tables: artists, albums, songs, plays. They each reference each other via IDs. The intent is that an artist only appears once, etc.
- Flat: It has a single table, which is all the tracks that are SQL encodable (aka music tracks), with the columns non unique. This will be useful for more data mining.

### batch
This will iterate through a git repository with listening history and either create a directory full of sql code or a database file (normalized or flat) for each tag found in the repository. This is used to find bad data as the schema is made more strict.

### query
This will iterate through a git repository with listening history and execute the given SQL code on each individual database. This is useful to help determine next steps with this code and data.

- `raw` - This is the default, where the normalized database rows are just written to standard out.
- `tracks` - This will attempt to transform the query result from the normalized database `tracks` view into `[Track]`. It will just emit these tracks as JSON.
- `flat` - This will query the flat databases, written to standard out.

### archive
This will iterate through a git repository and build an archive database of all the artists, albums, songs and plays. Each snapshot is applied in order, oldest first, and a snapshot that the archive already has is not applied again, so running it again only adds the newer snapshots. The database follows [RFC 0005](docs/rfcs/0005-derived-archive.md): the catalog comes from the newest data, and the play counts, play dates and dates added come from the history. Problems in the data are written to the `findings` table, and not fixed.

- `--clear` deletes the database first, to build it again from the whole history. A database of another schema version has to be built again this way.
- `--report` prints what is wrong in the newest snapshot, which is the data to fix in Music.
- `--verify` rebuilds the history into a temporary database and fails if it differs from the archive.

## Future
Back up to a single already existing database file, instead of many snapshots of data. Music will only tell you the last time a song was played. This database will have all the times it was played. I have backup data dating to 01/01/2006 to work with.
