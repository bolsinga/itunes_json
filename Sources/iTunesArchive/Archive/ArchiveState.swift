//
//  ArchiveState.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

/// A row to add to `plays`.
package struct PlayRow: Hashable, Sendable {
  package let persistentID: UInt
  /// The date as the snapshot has it.
  package let date: String
  /// The plays since the previous row.
  package let delta: Int
  /// The derived total after this row.
  package let count: Int
  package let tag: String
}

/// A row to add to `added` or `released`.
package struct DateRow: Hashable, Sendable {
  package let persistentID: UInt
  /// The date as the snapshot has it.
  package let date: String
}

/// A row to add to `successors`: the song is gone, and `successor` is the song in the library that
/// is the same track.
package struct SuccessorRow: Hashable, Sendable {
  package let persistentID: UInt
  package let successor: UInt
  package let tag: String
  /// The plays added to the successor's total, which is 0 when the song's plays are a copy of the
  /// successor's.
  package let carried: Int
}

/// A row to add to `dateaddedchanges`: the date added of a song is not the one that was kept. For a
/// purchased track the date added now is kept from then on.
package struct DateAddedChangeRow: Hashable, Sendable {
  package let persistentID: UInt
  package let tag: String
  /// The date added that was kept before this change.
  package let kept: String
  /// The date added of the song's last change, or `kept` when it is the first change.
  package let previous: String
  package let now: String
  /// `now` minus `previous`, in seconds. It is 0 if a date cannot be read.
  package let shift: Int
  /// `shift` in whole hours, rounded, and what is left in seconds.
  package let hours: Int
  package let residual: Int
  package let dateModified: String
  package let kind: String
  package let trackType: String
  /// Whether `now` is the date added that is kept from then on.
  package let adopted: Bool

  package init(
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
package struct SnapshotChanges: Sendable {
  package let tag: String
  /// The artists, albums and songs of every valid track in the snapshot, to set in the catalog. The
  /// songs are ordered by persistent ID.
  package let catalog: CatalogRows
  package let plays: [PlayRow]
  package let successors: [SuccessorRow]
  package let dateAddedChanges: [DateAddedChangeRow]
  /// The play states that are different now, by persistent ID.
  package let playStates: [UInt: PlayState]
  /// Music's own play count of each song that it changed, 0 included. The derived total of plays
  /// is higher when Music dropped a count.
  package let musicCounts: [UInt: Int]
  package let added: [DateRow]
  package let released: [DateRow]
  /// The findings to write, after the repeats are left out.
  package let findings: [FindingRecord]
  /// The findings that are not about a song that this snapshot had, which the next snapshot needs
  /// for the no-repeat rule. Ordered by code, then detail.
  package let activeOtherFindings: [ArchiveState.OtherFindingKey]
  /// The required numbers of each song that has no catalog row, because it never had all of them.
  /// A song that has a row has them in the row.
  package let partialAttributes: [UInt: CatalogAttributes]
  /// What the songs that have no row have shown so far, which is replayed when one gets a row.
  package let pending: [UInt: PendingTrack]
}

/// What a track that is not valid yet has shown, so that its history is folded once it is. See RFC
/// 0005, "Invalid tracks".
package struct PendingTrack: Codable, Hashable, Sendable {
  package struct Observation: Codable, Hashable, Sendable {
    package let tag: String
    package let count: Int
    package let date: String?
  }

  /// The first non-empty date added and release date the track had.
  package var added: String?
  package var released: String?
  /// The play count and play date when they changed, oldest first.
  package var observations = [Observation]()
}

/// What the archive has to know to apply the next snapshot. It holds no tracks, so it grows with
/// the number of songs and not with the length of the history.
package struct ArchiveState: Equatable, Sendable {
  /// The song's last accepted play count and date.
  package var playStates = [UInt: PlayState]()
  /// Music's own play count of each song, as of the last snapshot that had it. A count of 0 is
  /// not kept.
  package var musicCounts = [UInt: Int]()
  /// The derived play total of each song, the `count` of its last play row.
  package var playTotals = [UInt: Int]()
  package var added = [UInt: String]()
  package var released = [UInt: String]()
  /// The tag of the newest snapshot that has the song.
  package var lastSeen = [UInt: String]()
  /// Each required number from the newest snapshot in which it was valid.
  package var attributes = [UInt: CatalogAttributes]()
  /// The first song that has a play at a date.
  package var playDateOwners = [String: UInt]()
  /// The date of the last play row of each song that has one.
  package var lastPlayDates = [UInt: String]()
  /// The earliest date of the play rows of each song that has one.
  package var firstPlayDates = [UInt: String]()
  /// The songs that have a play at a date that more than one song has.
  package var sharedPlayDates = [String: Set<UInt>]()
  /// The track each song is, as of the newest snapshot that has it.
  package var songKeys = [UInt: SongKey]()
  /// The songs that are each track, for a track that is more than one song.
  package var keyMembers = [SongKey: Set<UInt>]()
  /// The song that replaced each song that is gone.
  package var successors = [UInt: UInt]()
  /// The detail of the last finding written for a song and code.
  package var lastDetails = [SongFindingKey: String]()
  /// What each song that has no row has shown. It is empty for a song once it has a row.
  package var pending = [UInt: PendingTrack]()
  /// The findings that are not about a song, and were in the previous snapshot.
  package var activeOtherFindings = Set<OtherFindingKey>()

  /// What makes two songs the same track. Names are compared as Swift compares strings, so an
  /// accent in a decomposed form is the same as in a precomposed form.
  package struct SongKey: Hashable, Sendable {
    package let artist: String
    package let album: String
    package let name: String
    package let discNumber: Int
    package let trackNumber: Int
  }

  package struct SongFindingKey: Hashable, Sendable {
    package let persistentID: UInt
    package let code: String
  }

  package struct OtherFindingKey: Hashable, Codable, Sendable {
    package let code: String
    package let detail: String
  }
}
