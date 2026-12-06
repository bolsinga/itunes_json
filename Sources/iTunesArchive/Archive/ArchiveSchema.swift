//
//  ArchiveSchema.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/28/26.
//

import Foundation

/// The tables and views of the derived archive. See RFC 0005, "Schema changes".
package enum ArchiveSchema {
  /// The version written to `archivestate`. Change it when the tables change, or what their rows mean.
  package static let version = "9"

  /// The tables that verifying compares, with the rows of each that are compared. The tool
  /// version is not compared, because it says which build wrote the archive.
  package static let comparedTables: [(table: String, filter: String)] = [
    ("artists", ""), ("albums", ""), ("songs", ""), ("added", ""), ("released", ""),
    ("plays", ""), ("playstate", ""), ("successors", ""), ("dateaddedchanges", ""),
    ("findings", ""), ("snapshots", ""), ("songsgone", ""),
    ("archivestate", "WHERE key != 'toolversion'"),
  ]

  /// itunesid is TEXT since UInt is bigger than Int64 in sqlite.
  static let tables = """
    CREATE TABLE IF NOT EXISTS artists (
      id INTEGER PRIMARY KEY,
      name TEXT NOT NULL UNIQUE,
      sortname TEXT NOT NULL DEFAULT '',
      CHECK(length(name) > 0),
      CHECK(name != sortname)
    ) STRICT;
    CREATE TABLE IF NOT EXISTS albums (
      id INTEGER PRIMARY KEY,
      artistid INTEGER NOT NULL,
      name TEXT NOT NULL,
      sortname TEXT NOT NULL DEFAULT '',
      trackcount INTEGER NOT NULL,
      disccount INTEGER NOT NULL,
      discnumber INTEGER NOT NULL,
      compilation INTEGER NOT NULL,
      UNIQUE(artistid, name, trackcount, disccount, discnumber, compilation),
      FOREIGN KEY(artistid) REFERENCES artists(id),
      CHECK(length(name) > 0),
      CHECK(name != sortname),
      CHECK(trackcount > 0),
      CHECK(disccount > 0),
      CHECK(discnumber > 0),
      CHECK(compilation = 0 OR compilation = 1)
    ) STRICT;
    CREATE TABLE IF NOT EXISTS songs (
      itunesid TEXT NOT NULL PRIMARY KEY,
      name TEXT NOT NULL,
      sortname TEXT NOT NULL DEFAULT '',
      artistid INTEGER NOT NULL,
      albumid INTEGER NOT NULL,
      composer TEXT NOT NULL DEFAULT '',
      tracknumber INTEGER NOT NULL,
      year INTEGER NOT NULL,
      duration INTEGER NOT NULL,
      comments TEXT NOT NULL DEFAULT '',
      genre TEXT NOT NULL DEFAULT '',
      UNIQUE(itunesid, name, sortname, artistid, albumid, composer, tracknumber, year, duration, comments),
      FOREIGN KEY(artistid) REFERENCES artists(id),
      FOREIGN KEY(albumid) REFERENCES albums(id),
      CHECK(length(name) > 0),
      CHECK(name != sortname),
      CHECK(tracknumber > 0),
      CHECK(year > 0),
      CHECK(duration > 0)
    ) STRICT;
    CREATE TABLE IF NOT EXISTS songsgone (
      itunesid TEXT NOT NULL PRIMARY KEY,
      lastseen TEXT NOT NULL,
      FOREIGN KEY(itunesid) REFERENCES songs(itunesid),
      CHECK(length(lastseen) > 0)
    ) STRICT, WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS added (
      itunesid TEXT NOT NULL PRIMARY KEY,
      date TEXT NOT NULL
    ) STRICT;
    CREATE TABLE IF NOT EXISTS released (
      itunesid TEXT NOT NULL PRIMARY KEY,
      date TEXT NOT NULL
    ) STRICT;
    CREATE TABLE IF NOT EXISTS plays (
      id INTEGER PRIMARY KEY,
      itunesid TEXT NOT NULL,
      date TEXT NOT NULL,
      delta INTEGER NOT NULL,
      count INTEGER NOT NULL,
      tag TEXT NOT NULL,
      UNIQUE(itunesid, date),
      FOREIGN KEY(itunesid) REFERENCES songs(itunesid),
      CHECK(length(date) > 0),
      CHECK(delta > 0),
      CHECK(count >= delta)
    ) STRICT;
    CREATE TABLE IF NOT EXISTS playstate (
      itunesid TEXT NOT NULL PRIMARY KEY,
      seencount INTEGER NOT NULL,
      seendate TEXT NOT NULL,
      musiccount INTEGER NOT NULL DEFAULT 0,
      FOREIGN KEY(itunesid) REFERENCES songs(itunesid),
      CHECK(musiccount >= 0)
    ) STRICT;
    CREATE TABLE IF NOT EXISTS successors (
      itunesid TEXT NOT NULL PRIMARY KEY,
      successor TEXT NOT NULL,
      tag TEXT NOT NULL,
      carried INTEGER NOT NULL,
      FOREIGN KEY(itunesid) REFERENCES songs(itunesid),
      FOREIGN KEY(successor) REFERENCES songs(itunesid),
      CHECK(itunesid != successor),
      CHECK(carried >= 0)
    ) STRICT;
    CREATE TABLE IF NOT EXISTS dateaddedchanges (
      id INTEGER PRIMARY KEY,
      tag TEXT NOT NULL,
      itunesid TEXT NOT NULL,
      kept TEXT NOT NULL,
      previous TEXT NOT NULL,
      now TEXT NOT NULL,
      shift INTEGER NOT NULL,
      hours INTEGER NOT NULL,
      residual INTEGER NOT NULL,
      datemodified TEXT NOT NULL DEFAULT '',
      kind TEXT NOT NULL DEFAULT '',
      tracktype TEXT NOT NULL DEFAULT '',
      adopted INTEGER NOT NULL,
      FOREIGN KEY(itunesid) REFERENCES songs(itunesid)
    ) STRICT;
    CREATE TABLE IF NOT EXISTS findings (
      id INTEGER PRIMARY KEY,
      tag TEXT NOT NULL,
      itunesid TEXT,
      code TEXT NOT NULL,
      detail TEXT NOT NULL
    ) STRICT;
    CREATE TABLE IF NOT EXISTS snapshots (
      tag TEXT NOT NULL PRIMARY KEY,
      date TEXT NOT NULL,
      CHECK(length(tag) > 0)
    ) STRICT, WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS archivestate (
      key TEXT NOT NULL PRIMARY KEY,
      value TEXT NOT NULL
    ) STRICT;
    """

  static let views = """
    CREATE VIEW IF NOT EXISTS tracks AS
    SELECT
      s.itunesid AS itunesid,
      s.name AS name,
      s.sortname AS sortname,
      a.name AS artist,
      a.sortname AS sortartist,
      al.name AS album,
      al.sortname AS sortalbum,
      s.tracknumber AS tracknumber,
      al.trackcount AS trackcount,
      al.disccount AS disccount,
      al.discnumber AS discnumber,
      s.year AS year,
      s.duration AS duration,
      da.date AS dateadded,
      al.compilation AS compilation,
      s.composer AS composer,
      COALESCE(dr.date, '') AS datereleased,
      s.comments AS comments,
      s.genre AS genre,
      p.date AS playdate,
      p.count AS playcount,
      COALESCE(ps.musiccount, 0) AS musicplaycount
    FROM songs s
    LEFT JOIN artists a ON s.artistid=a.id
    LEFT JOIN albums al ON s.albumid=al.id
    LEFT JOIN plays p ON s.itunesid=p.itunesid
    LEFT JOIN added da ON s.itunesid=da.itunesid
    LEFT JOIN released dr ON s.itunesid=dr.itunesid
    LEFT JOIN playstate ps ON s.itunesid=ps.itunesid
    WHERE s.itunesid NOT IN (SELECT itunesid FROM successors)
    ;
    CREATE VIEW IF NOT EXISTS lastplays AS
      SELECT p.itunesid AS itunesid, MAX(p.date) AS date, MAX(p.count) AS count,
        COALESCE(ps.musiccount, 0) AS musiccount
        FROM plays p
        LEFT JOIN playstate ps ON ps.itunesid = p.itunesid
      GROUP BY p.itunesid
    ;
    CREATE VIEW IF NOT EXISTS lostplays AS
      SELECT s.itunesid AS itunesid, s.name AS name, a.name AS artist, al.name AS album,
        lp.count AS playcount, lp.musiccount AS musiccount, lp.count - lp.musiccount AS lost
        FROM lastplays lp
        JOIN songs s ON s.itunesid = lp.itunesid
        JOIN artists a ON a.id = s.artistid
        JOIN albums al ON al.id = s.albumid
      WHERE lp.count > lp.musiccount
    ;
    CREATE VIEW IF NOT EXISTS finalsuccessors AS
      WITH RECURSIVE chain(itunesid, successor) AS (
        SELECT itunesid, successor FROM successors
        UNION
        SELECT c.itunesid, s.successor FROM chain c JOIN successors s ON s.itunesid = c.successor
      )
      SELECT itunesid, successor FROM chain
      WHERE successor NOT IN (SELECT itunesid FROM successors)
    ;
    CREATE VIEW IF NOT EXISTS playsbeforeadded AS
      SELECT s.itunesid AS itunesid, s.name AS name, a.name AS artist, MIN(p.date) AS firstplay,
        ad.date AS added, julianday(ad.date) - julianday(MIN(p.date)) AS days
        FROM plays p
        JOIN songs s ON s.itunesid = p.itunesid
        JOIN artists a ON a.id = s.artistid
        JOIN added ad ON ad.itunesid = s.itunesid
      GROUP BY s.itunesid
      HAVING days > 1
    ;
    CREATE VIEW IF NOT EXISTS dateaddedchangebatches AS
      SELECT tag,
        CASE
          WHEN ABS(hours) > 4 THEN 'other'
          WHEN hours = 0 AND residual = 0 THEN 'none'
          WHEN hours = 0 AND ABS(residual) <= 10 THEN 'seconds'
          WHEN residual = 0 THEN 'hours'
          WHEN ABS(residual) <= 10 THEN 'hours and seconds'
          ELSE 'other'
        END AS class,
        COUNT(*) AS songs
      FROM dateaddedchanges
      GROUP BY tag, class
    ;
    CREATE VIEW IF NOT EXISTS removedsongs AS
      SELECT s.*, g.lastseen AS lastseen FROM songs s
      JOIN songsgone g ON g.itunesid = s.itunesid
    ;
    CREATE VIEW IF NOT EXISTS songlastseen AS
      SELECT s.itunesid AS itunesid,
        COALESCE(g.lastseen, (SELECT value FROM archivestate WHERE key = 'lasttag')) AS lastseen
      FROM songs s LEFT JOIN songsgone g ON g.itunesid = s.itunesid
    ;
    CREATE VIEW IF NOT EXISTS sharedplaydates AS
      SELECT date, COUNT(*) AS songs FROM plays GROUP BY date HAVING COUNT(*) > 1
    ;
    """
}
