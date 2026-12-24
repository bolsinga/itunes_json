//
//  MonthlyPlays.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation

/// The plays of each whole month of a history, with the plays that have no time spread into them,
/// and whether each month is measured (RFC 0008): its snapshots are no more than
/// `ListeningHistory.yearEarlierSnapshotGap` days apart, so it is not the estimate's even spread.
struct MonthlyPlays {
  /// The start of each month, and the end of the last.
  var starts: [Date]
  /// The plays of each month.
  var plays: [Double]
  /// Whether each month is measured.
  var measured: [Bool]

  var count: Int { plays.count }
}
