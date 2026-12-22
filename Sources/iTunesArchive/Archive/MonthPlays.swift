//
//  MonthPlays.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation

/// The dated plays of one month.
package struct MonthPlays: Sendable, Hashable, Identifiable {
  /// 1 for January to 12 for December.
  package var month: Int
  /// The start of the month in the time zone of the policy.
  package var start: Date
  package var plays: Int
  /// The plays that have no time, spread over the time that they were played in, as far as it falls
  /// in the month (RFC 0008, Step 2). It is a model and not a count, and 0 unless the months are
  /// estimated.
  package var estimatedPlays: Double

  package var id: Int { month }

  /// The dated and the estimated plays.
  package var totalPlays: Double { Double(plays) + estimatedPlays }

  package init(month: Int, start: Date, plays: Int, estimatedPlays: Double = 0) {
    self.month = month
    self.start = start
    self.plays = plays
    self.estimatedPlays = estimatedPlays
  }
}
