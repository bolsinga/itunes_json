//
//  ArchiveState.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

/// A row to add to `plays`.
struct PlayRow: Hashable, Sendable {
  let persistentID: UInt
  /// The date as the snapshot has it.
  let date: String
  /// The plays since the previous row.
  let delta: Int
  /// The derived total after this row.
  let count: Int
  let tag: String
}

/// A row to add to `added` or `released`.
struct DateRow: Hashable, Sendable {
  let persistentID: UInt
  /// The date as the snapshot has it.
  let date: String
}

/// A row to add to `successors`: the song is gone, and `successor` is the song in the library that
/// is the same track.
struct SuccessorRow: Hashable, Sendable {
  let persistentID: UInt
  let successor: UInt
  let tag: String
  /// The plays added to the successor's total, which is 0 when the song's plays are a copy of the
  /// successor's.
  let carried: Int
}

/// A row to add to `dateaddedchanges`: the date added of a song is not the one that was kept. For a
/// purchased track the date added now is kept from then on.
struct DateAddedChangeRow: Hashable, Sendable {
  let persistentID: UInt
  let tag: String
  /// The date added that was kept before this change.
  let kept: String
  /// The date added of the song's last change, or `kept` when it is the first change.
  let previous: String
  let now: String
  /// `now` minus `previous`, in seconds. It is 0 if a date cannot be read.
  let shift: Int
  /// `shift` in whole hours, rounded, and what is left in seconds.
  let hours: Int
  let residual: Int
  let dateModified: String
  let kind: String
  let trackType: String
  /// Whether `now` is the date added that is kept from then on.
  let adopted: Bool

  init(
    persistentID: UInt, tag: String, kept: String, previous: String, now: String,
    dateModified: String, kind: String, trackType: String, adopted: Bool
  ) {
    self.persistentID = persistentID
    self.tag = tag
    self.kept = kept
    self.previous = previous
    self.now = now
    if let before = previous.iso8601Date, let after = now.iso8601Date {
      shift = Int(after.timeIntervalSince(before).rounded())
    } else {
      shift = 0
    }
    hours = Int((Double(shift) / 3600).rounded())
    residual = shift - hours * 3600
    self.dateModified = dateModified
    self.kind = kind
    self.adopted = adopted
    self.trackType = trackType
  }
}

/// What applying one snapshot changes. A later step writes it in one transaction.
struct SnapshotChanges: Sendable {
  let tag: String
  /// The artists, albums and songs of every valid track in the snapshot, to set in the catalog. The
  /// songs are ordered by persistent ID.
  let catalog: CatalogRows
  let plays: [PlayRow]
  let successors: [SuccessorRow]
  let dateAddedChanges: [DateAddedChangeRow]
  /// The play states that are different now, by persistent ID.
  let playStates: [UInt: PlayState]
  /// Music's own play count of each song that it changed, 0 included. The derived total of plays
  /// is higher when Music dropped a count.
  let musicCounts: [UInt: Int]
  let added: [DateRow]
  let released: [DateRow]
  /// The findings to write, after the repeats are left out.
  let findings: [FindingRecord]
  /// The findings that are not about a song that this snapshot had, which the next snapshot needs
  /// for the no-repeat rule. Ordered by code, then detail.
  let activeOtherFindings: [ArchiveState.OtherFindingKey]
  /// The required numbers of each song that has no catalog row, because it never had all of them.
  /// A song that has a row has them in the row.
  let partialAttributes: [UInt: CatalogAttributes]
  /// What the songs that have no row have shown so far, which is replayed when one gets a row.
  let pending: [UInt: PendingTrack]
}

/// What a track that is not valid yet has shown, so that its history is folded once it is. See RFC
/// 0005, "Invalid tracks".
struct PendingTrack: Codable, Hashable, Sendable {
  struct Observation: Codable, Hashable, Sendable {
    let tag: String
    let count: Int
    let date: String?
  }

  /// The first non-empty date added and release date the track had.
  var added: String?
  var released: String?
  /// The play count and play date when they changed, oldest first.
  var observations = [Observation]()
}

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
