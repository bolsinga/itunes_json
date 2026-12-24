//
//  SnapshotRows.swift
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
