//
//  SnapshotChanges.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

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
