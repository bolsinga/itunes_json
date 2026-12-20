//
//  ListeningHistoryQuery.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation

/// The plays since a date, and the names that they need, read in one transaction. SQL filters and
/// orders them, and Swift reads the dates, works out the days and numbers the songs, albums and
/// artists from 0, so that a play is a few numbers.
package struct ListeningHistoryQuery: Sendable {
  package let policy: ListeningPolicy

  package init(policy: ListeningPolicy) {
    self.policy = policy
  }

  /// The plays, the songs that have them, the albums, the artists and the snapshots, in that
  /// order. A play is of a song that is not one that a successor replaced (RFC 0005): its plays
  /// are already under the successor. Plays are ordered by time, and by the order the archive
  /// wrote them for the same time, so the order is always the same. `plays.date` and `since` are
  /// ISO 8601.
  package var statements: [(sql: String, arguments: [String: Database.Value])] {
    let since: [String: Database.Value] = [
      "since": .string(policy.since.formatted(Date.ISO8601FormatStyle(timeZone: .gmt)))
    ]
    let current = "itunesid NOT IN (SELECT itunesid FROM successors)"
    return [
      (
        """
        SELECT date, itunesid, delta, tag,
          EXISTS (
            SELECT 1 FROM successors s
            WHERE s.successor = plays.itunesid AND s.tag = plays.tag
              AND s.carried > 0 AND s.carried = plays.delta) AS carried
        FROM plays
        WHERE date >= :since AND \(current)
        ORDER BY date, id
        """, since
      ),
      (
        """
        SELECT itunesid, name, duration, artistid, albumid,
          (SELECT a.date FROM added a WHERE a.itunesid = songs.itunesid) AS added
        FROM songs
        WHERE itunesid IN (SELECT itunesid FROM plays WHERE date >= :since AND \(current))
        ORDER BY itunesid
        """, since
      ),
    ] + ListeningHistoryNames.statements + [
      ("SELECT tag, date FROM snapshots ORDER BY date, tag", [:])
    ]
  }

  /// The history that the rows of `statements` make. It runs off the actor that read them, and
  /// stops when it is cancelled.
  @concurrent
  package func history(from results: [[Database.Row]]) async throws -> ListeningHistory {
    guard results.count == 5 else {
      throw DatabaseError.unexpectedValue(column: "results", expected: "5 results")
    }
    let (plays, songRows, albumRows, artistRows, snapshotRows) =
      (results[0], results[1], results[2], results[3], results[4])
    let names = try ListeningHistoryNames(albumRows: albumRows, artistRows: artistRows)
    let (artistIndices, albumIndices, albums, artists) =
      (names.artistIndices, names.albumIndices, names.albums, names.artists)

    var songIndices = [String: Int](minimumCapacity: songRows.count)
    var songs = [ListeningHistory.Song]()
    songs.reserveCapacity(songRows.count)
    for row in songRows {
      let id = try row.string("itunesid")
      songIndices[id] = songs.count
      songs.append(
        ListeningHistory.Song(
          id: id, name: try row.string("name"), duration: try row.int("duration"),
          artist: artistIndices[try row.int("artistid")] ?? 0,
          album: albumIndices[try row.int("albumid")] ?? 0,
          added: try row.optionalString("added")?.iso8601Date))
    }

    var snapshotIndices = [String: Int](minimumCapacity: snapshotRows.count)
    var snapshotDates = [Date?]()
    snapshotDates.reserveCapacity(snapshotRows.count)
    for row in snapshotRows {
      snapshotIndices[try row.string("tag")] = snapshotDates.count
      // A tag that is not a structured tag has no date.
      snapshotDates.append(try row.string("date").iso8601Day)
    }

    var builder = ListeningHistory.Builder(
      policy: policy, songs: songs, albums: albums, artists: artists, snapshotDates: snapshotDates)
    for row in plays {
      try Task.checkCancellation()
      guard let date = try row.string("date").iso8601Date else {
        throw DatabaseError.unexpectedValue(column: "date", expected: "an ISO 8601 date")
      }
      guard let song = songIndices[try row.string("itunesid")] else {
        throw DatabaseError.unexpectedValue(column: "itunesid", expected: "the id of a song")
      }
      guard let snapshot = snapshotIndices[try row.string("tag")] else {
        throw DatabaseError.unexpectedValue(column: "tag", expected: "the tag of a snapshot")
      }
      builder.append(
        date: date, song: song, plays: try row.int("delta"), snapshot: snapshot,
        carried: try row.int("carried") == 1)
    }
    return builder.finish()
  }
}

/// The albums and the artists of a history, numbered from 0, from the rows of the archive's
/// `albums` and `artists` tables. The plays and the additions read them the same way.
package struct ListeningHistoryNames: Sendable {
  /// The statements that read them, in the order that `init` takes their rows.
  package static let statements: [(sql: String, arguments: [String: Database.Value])] = [
    ("SELECT id, name, artistid, compilation, disccount, trackcount FROM albums ORDER BY id", [:]),
    ("SELECT id, name FROM artists ORDER BY id", [:]),
  ]

  private struct AlbumKey: Hashable {
    let owner: Int
    let name: String
    let compilation: Bool
    let discCount: Int
    let trackCount: Int
  }

  /// The index of an artist of the history, by the id of the archive.
  package let artistIndices: [Int: Int]
  /// The index of an album of the history, by the id of the archive.
  package let albumIndices: [Int: Int]
  package let albums: [ListeningHistory.Album]
  package let artists: [String]

  package init(albumRows: [Database.Row], artistRows: [Database.Row]) throws {
    var artistIndices = [Int: Int](minimumCapacity: artistRows.count)
    var artists = [String]()
    artists.reserveCapacity(artistRows.count)
    for row in artistRows {
      artistIndices[try row.int("id")] = artists.count
      artists.append(try row.string("name"))
    }

    // The discs of an album are one album. The archive has a row for each disc (RFC 0005), and the
    // history has one for the album: its owner, its name, its number of discs and its compilation
    // flag, which are the same for every disc. A track count is of a disc, so it only tells
    // albums apart when there is one disc.
    var albumIndices = [Int: Int](minimumCapacity: albumRows.count)
    var albumKeys = [AlbumKey: Int]()
    var albums = [ListeningHistory.Album]()
    albums.reserveCapacity(albumRows.count)
    for row in albumRows {
      let owner = artistIndices[try row.int("artistid")] ?? 0
      let name = try row.string("name")
      let compilation = try row.int("compilation") == 1
      let discCount = try row.int("disccount")
      let key = AlbumKey(
        owner: owner, name: name, compilation: compilation, discCount: discCount,
        trackCount: discCount > 1 ? 0 : try row.int("trackcount"))
      if let index = albumKeys[key] {
        albumIndices[try row.int("id")] = index
      } else {
        albumKeys[key] = albums.count
        albumIndices[try row.int("id")] = albums.count
        albums.append(ListeningHistory.Album(name: name, owner: owner, compilation: compilation))
      }
    }
    self.artistIndices = artistIndices
    self.albumIndices = albumIndices
    self.albums = albums
    self.artists = artists
  }
}

extension String {
  /// The day of a snapshot, `YYYY-MM-DD`, as the start of that day in UTC. The archive has no time
  /// of day for a snapshot. nil for '' and for anything else.
  fileprivate var iso8601Day: Date? {
    guard utf8.count == 10 else { return nil }
    return "\(self)T00:00:00Z".iso8601Date
  }
}
