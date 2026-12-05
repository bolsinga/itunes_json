//
//  ArchiveReader.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/28/26.
//

import Foundation

extension Database {
  /// The state to apply the next snapshot to, read from the tables. It is equal to the state that
  /// applying every snapshot so far, in one run, leaves, so an update gives what a rebuild gives.
  ///
  /// Most of it is in the tables. What is not is in `archivestate`: the findings that are not
  /// about a song and that the last snapshot had, and the required numbers of a song that has no
  /// row.
  package func loadArchiveState() throws -> ArchiveState {
    try transaction { db in try db.readState() }
  }
}

extension Database {
  package func rows(_ sql: String) throws -> [[Value]] {
    let statement = try prepare(sql)
    defer { statement.close() }
    return try run(statement, []).map { $0.map(\.value) }
  }

  fileprivate func readState() throws -> ArchiveState {
    var state = ArchiveState()
    let lastTag = try readArchiveState("lasttag")

    for row in try rows("SELECT itunesid, seencount, seendate, musiccount FROM playstate") {
      guard let id = row[0].persistentID, let count = row[1].integer, let date = row[2].string
      else { continue }
      state.playStates[id] = PlayState(seenCount: Int(count), seenDate: date)
      if let musicCount = row[3].integer, musicCount != 0 {
        state.musicCounts[id] = Int(musicCount)
      }
    }
    for row in try rows("SELECT itunesid, MAX(count) FROM plays GROUP BY itunesid") {
      guard let id = row[0].persistentID, let count = row[1].integer else { continue }
      state.playTotals[id] = Int(count)
    }
    for row in try rows("SELECT itunesid, date FROM added") {
      guard let id = row[0].persistentID, let date = row[1].string else { continue }
      state.added[id] = date
    }
    for row in try rows("SELECT itunesid, date FROM released") {
      guard let id = row[0].persistentID, let date = row[1].string else { continue }
      state.released[id] = date
    }
    for row in try rows(
      """
      SELECT s.itunesid, g.lastseen, s.tracknumber, al.trackcount, s.year, s.duration,
        s.name, ar.name, al.name, al.discnumber
      FROM songs s JOIN albums al ON al.id = s.albumid JOIN artists ar ON ar.id = s.artistid
      LEFT JOIN songsgone g ON g.itunesid = s.itunesid
      """)
    {
      // A song that is not gone is in the newest snapshot.
      guard let id = row[0].persistentID, let lastSeen = row[1].string ?? lastTag else { continue }
      if let name = row[6].string, let artist = row[7].string, let album = row[8].string,
        let discNumber = row[9].integer, let trackNumber = row[2].integer
      {
        let key = ArchiveState.SongKey(
          artist: artist, album: album, name: name, discNumber: Int(discNumber),
          trackNumber: Int(trackNumber))
        state.songKeys[id] = key
        state.keyMembers[key, default: []].insert(id)
      }
      state.lastSeen[id] = lastSeen
      state.attributes[id] = CatalogAttributes(
        trackNumber: row[2].integer.map(Int.init), trackCount: row[3].integer.map(Int.init),
        year: row[4].integer.map(Int.init), duration: row[5].integer.map(Int.init))
    }
    // The first song that has a play at a date is the one whose play was written first.
    for row in try rows(
      "SELECT date, itunesid FROM plays WHERE id IN (SELECT MIN(id) FROM plays GROUP BY date)")
    {
      guard let date = row[0].string, let id = row[1].persistentID else { continue }
      state.playDateOwners[date] = id
    }
    for row in try rows(
      """
      SELECT date, itunesid FROM plays
      WHERE date IN (SELECT date FROM plays GROUP BY date HAVING COUNT(*) > 1)
      """)
    {
      guard let date = row[0].string, let id = row[1].persistentID else { continue }
      state.sharedPlayDates[date, default: []].insert(id)
    }
    for row in try rows(
      "SELECT itunesid, date FROM plays WHERE id IN (SELECT MAX(id) FROM plays GROUP BY itunesid)")
    {
      guard let id = row[0].persistentID, let date = row[1].string else { continue }
      state.lastPlayDates[id] = date
    }
    for row in try rows("SELECT itunesid, MIN(date) FROM plays GROUP BY itunesid") {
      guard let id = row[0].persistentID, let date = row[1].string else { continue }
      state.firstPlayDates[id] = date
    }
    for row in try rows("SELECT itunesid, successor FROM successors") {
      guard let id = row[0].persistentID, let successor = row[1].persistentID else { continue }
      state.successors[id] = successor
    }
    // A finding is only written when it differs from the last one of its song and code.
    for row in try rows(
      """
      SELECT itunesid, code, detail FROM findings
      WHERE id IN (SELECT MAX(id) FROM findings WHERE itunesid IS NOT NULL GROUP BY itunesid, code)
      """)
    {
      guard let id = row[0].persistentID, let code = row[1].string, let detail = row[2].string
      else { continue }
      state.lastDetails[ArchiveState.SongFindingKey(persistentID: id, code: code)] = detail
    }

    let decoder = JSONDecoder()
    if let text = try readArchiveState(ArchiveState.activeFindingsKey) {
      state.activeOtherFindings = Set(
        try decoder.decode([ArchiveState.OtherFindingKey].self, from: Data(text.utf8)))
    }
    if let text = try readArchiveState(ArchiveState.partialAttributesKey) {
      for (key, attributes) in try decoder.decode(
        [String: CatalogAttributes].self, from: Data(text.utf8))
      {
        guard let id = UInt(key) else { continue }
        state.attributes[id] = attributes
      }
    }
    if let text = try readArchiveState(ArchiveState.pendingKey) {
      for (key, entry) in try decoder.decode([String: PendingTrack].self, from: Data(text.utf8)) {
        guard let id = UInt(key) else { continue }
        state.pending[id] = entry
      }
    }
    return state
  }
}

extension Database.Value {
  /// The persistent ID in an `itunesid` column.
  package var persistentID: UInt? {
    string.flatMap { UInt($0) }
  }
}
