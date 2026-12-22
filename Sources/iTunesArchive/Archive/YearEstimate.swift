//
//  YearEstimate.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation

/// The plays of a year: the ones that have a time, and an estimate of the ones that do not (RFC
/// 0008, Step 2).
package struct YearEstimate: Sendable, Hashable, Identifiable, Codable {
  package var year: Int
  /// The plays that have a time and are in the year.
  package var datedPlays: Int
  /// The plays that have no time, spread over the time that they were played in, as far as it falls
  /// in the year. It is a model, and not a count.
  package var estimatedPlays: Double
  /// The milliseconds of the dated plays, as the current duration of each song.
  package var datedPlayTime: Int
  /// The milliseconds of the estimated plays.
  package var estimatedPlayTime: Double

  package var id: Int { year }

  package var totalPlays: Double { Double(datedPlays) + estimatedPlays }
  package var totalPlayTime: Double { Double(datedPlayTime) + estimatedPlayTime }

  package init(
    year: Int, datedPlays: Int, estimatedPlays: Double, datedPlayTime: Int,
    estimatedPlayTime: Double
  ) {
    self.year = year
    self.datedPlays = datedPlays
    self.estimatedPlays = estimatedPlays
    self.datedPlayTime = datedPlayTime
    self.estimatedPlayTime = estimatedPlayTime
  }
}
