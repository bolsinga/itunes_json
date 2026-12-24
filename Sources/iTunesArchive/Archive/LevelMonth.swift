//
//  LevelMonth.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation

/// The plays of a month, which the levels of the listening are found in (RFC 0008, "Change
/// points").
package struct LevelMonth: Sendable, Hashable, Identifiable {
  /// The start of the month, in the time zone of the history.
  package var start: Date
  /// Its dated plays and the plays with no time spread into it.
  package var plays: Double
  /// Whether its snapshots are no more than `ListeningHistory.yearEarlierSnapshotGap` days apart,
  /// so it is not the estimate's even spread. Only these are split into levels.
  package var measured: Bool

  package var id: Date { start }

  package init(start: Date, plays: Double, measured: Bool) {
    self.start = start
    self.plays = plays
    self.measured = measured
  }
}
