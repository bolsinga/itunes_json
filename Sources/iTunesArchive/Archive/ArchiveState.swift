//
//  ArchiveState.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

/// What the archive has to know to apply the next snapshot. It holds no tracks, so it grows with
/// the number of songs and not with the length of the history.
struct ArchiveState: Equatable, Sendable {
  /// The song's last accepted play count and date.
  var playStates = [UInt: PlayState]()
  /// Music's own play count of each song, as of the last snapshot that had it. A count of 0 is
  /// not kept.
  var musicCounts = [UInt: Int]()
  /// The derived play total of each song, the `count` of its last play row.
  var playTotals = [UInt: Int]()
  var added = [UInt: String]()
  var released = [UInt: String]()
  /// The tag of the newest snapshot that has the song.
  var lastSeen = [UInt: String]()
  /// Each required number from the newest snapshot in which it was valid.
  var attributes = [UInt: CatalogAttributes]()
  /// The first song that has a play at a date.
  var playDateOwners = [String: UInt]()
  /// The date of the last play row of each song that has one.
  var lastPlayDates = [UInt: String]()
  /// The earliest date of the play rows of each song that has one.
  var firstPlayDates = [UInt: String]()
  /// The songs that have a play at a date that more than one song has.
  var sharedPlayDates = [String: Set<UInt>]()
  /// The track each song is, as of the newest snapshot that has it.
  var songKeys = [UInt: SongKey]()
  /// The songs that are each track, for a track that is more than one song.
  var keyMembers = [SongKey: Set<UInt>]()
  /// The song that replaced each song that is gone.
  var successors = [UInt: UInt]()
  /// The detail of the last finding written for a song and code.
  var lastDetails = [SongFindingKey: String]()
  /// What each song that has no row has shown. It is empty for a song once it has a row.
  var pending = [UInt: PendingTrack]()
  /// The findings that are not about a song, and were in the previous snapshot.
  var activeOtherFindings = Set<OtherFindingKey>()

  /// What makes two songs the same track. Names are compared as Swift compares strings, so an
  /// accent in a decomposed form is the same as in a precomposed form.
  struct SongKey: Hashable, Sendable {
    let artist: String
    let album: String
    let name: String
    let discNumber: Int
    let trackNumber: Int
  }

  struct SongFindingKey: Hashable, Sendable {
    let persistentID: UInt
    let code: String
  }

  struct OtherFindingKey: Hashable, Codable, Sendable {
    let code: String
    let detail: String
  }
}
