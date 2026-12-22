//
//  ArchiveSnapshotSource.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

/// Where the snapshots come from.
package protocol ArchiveSnapshotSource: Sendable {
  associatedtype Snapshots: AsyncSequence<Tag<[Track]>, any Error> & Sendable

  /// The snapshots after the tag, if there is one, up to the last, if there is one, in tag order.
  func snapshots(after tag: String?, through last: String?) async throws -> ArchivePlan<Snapshots>
}
