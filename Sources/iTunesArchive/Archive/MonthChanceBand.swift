//
//  MonthChanceBand.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation

/// The chances of a play in a month that fell in a band on the months tested, and how often they
/// came true (RFC 0008, "Next month").
package struct MonthChanceBand: Sendable, Hashable, Identifiable {
  /// The band is `lower..<upper`, and the last band takes in 1.
  package var lower: Double
  package var upper: Double
  /// The chances in the band.
  package var cases: Int
  /// Their mean.
  package var meanChance: Double
  /// The share of them that were played.
  package var played: Double

  package init(lower: Double, upper: Double, cases: Int, meanChance: Double, played: Double) {
    self.lower = lower
    self.upper = upper
    self.cases = cases
    self.meanChance = meanChance
    self.played = played
  }

  package var id: Double { lower }
}
