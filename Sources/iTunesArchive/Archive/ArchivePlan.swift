//
//  ArchivePlan.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

/// The snapshots a run applies, in tag order, and how many there are.
package struct ArchivePlan<Snapshots: AsyncSequence<Tag<[Track]>, any Error> & Sendable> {
  package let total: Int
  package let snapshots: Snapshots

  package init(total: Int, snapshots: Snapshots) {
    self.total = total
    self.snapshots = snapshots
  }
}
