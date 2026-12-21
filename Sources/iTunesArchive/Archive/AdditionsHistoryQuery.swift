//
//  AdditionsHistoryQuery.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// The songs of the library at the dates they were added, and the names that they need, read in
/// one transaction (RFC 0008, Step 7). It is a `ListeningHistory` of `ListeningMeasure.additions`,
/// with a row for each song, so the analyses of the plays work on it as they are.
package struct AdditionsHistoryQuery: Sendable {
  /// The zone of the days of the analyses.
  package let timeZone: TimeZone

  package init(timeZone: TimeZone) {
    self.timeZone = timeZone
  }

  /// The songs that a successor did not replace, the dates added of each song and of every song
  /// that it replaced, the albums and the artists, in that order. A song that a successor replaced
  /// is the same track under another ID (RFC 0005), so it is not counted again: the song that
  /// replaced it is counted once, at the earliest date added of them all. A song that was removed
  /// from the library is counted, since this is what was added, and is marked `gone`.
  package var statements: [(sql: String, arguments: [String: Database.Value])] {
    let current = "itunesid NOT IN (SELECT itunesid FROM successors)"
    return [
      (
        """
        SELECT itunesid, name, duration, artistid, albumid,
        itunesid IN (SELECT itunesid FROM songsgone) AS gone FROM songs
        WHERE \(current)
        ORDER BY itunesid
        """, [:]
      ),
      (
        """
        SELECT a.itunesid AS itunesid, a.date AS date FROM added a
        JOIN songs s ON s.itunesid = a.itunesid WHERE s.\(current)
        UNION ALL
        SELECT f.successor AS itunesid, a.date AS date FROM finalsuccessors f
        JOIN added a ON a.itunesid = f.itunesid
        """, [:]
      ),
    ] + ListeningHistoryNames.statements
  }

  /// The history that the rows of `statements` make. The earliest date of a song is worked out
  /// here, and not by SQL, which would compare the dates as text. A song with no date added has no
  /// row. It runs off the actor that read them, and stops when it is cancelled.
  @concurrent
  package func history(from results: [[Database.Row]]) async throws -> ListeningHistory {
    guard results.count == 4 else {
      throw DatabaseError.unexpectedValue(column: "results", expected: "4 results")
    }
    let (songRows, dateRows, albumRows, artistRows) =
      (results[0], results[1], results[2], results[3])
    let names = try ListeningHistoryNames(albumRows: albumRows, artistRows: artistRows)

    var earliest = [String: Date](minimumCapacity: songRows.count)
    for row in dateRows {
      try Task.checkCancellation()
      guard let date = try row.string("date").iso8601Date else {
        throw DatabaseError.unexpectedValue(column: "date", expected: "an ISO 8601 date")
      }
      let id = try row.string("itunesid")
      if earliest[id].map({ date < $0 }) ?? true { earliest[id] = date }
    }

    var songs = [ListeningHistory.Song]()
    songs.reserveCapacity(songRows.count)
    for row in songRows {
      let id = try row.string("itunesid")
      guard let added = earliest[id] else { continue }
      songs.append(
        ListeningHistory.Song(
          id: id, name: try row.string("name"), duration: try row.int("duration"),
          artist: names.artistIndices[try row.int("artistid")] ?? 0,
          album: names.albumIndices[try row.int("albumid")] ?? 0, added: added,
          gone: try row.int("gone") != 0))
    }

    // The rows are in the order of their dates, and songs added at one time in the order of their
    // IDs, so the order is always the same.
    let order = songs.indices.sorted {
      let (lhs, rhs) = (songs[$0], songs[$1])
      return (lhs.added ?? .distantPast, lhs.id) < (rhs.added ?? .distantPast, rhs.id)
    }
    var builder = ListeningHistory.Builder(
      additionsIn: timeZone, songs: songs, albums: names.albums, artists: names.artists)
    for song in order {
      try Task.checkCancellation()
      builder.appendAddition(date: songs[song].added ?? .distantPast, song: song)
    }
    return builder.finish()
  }
}
