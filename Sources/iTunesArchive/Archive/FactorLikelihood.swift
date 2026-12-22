//
//  FactorLikelihood.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// How much more or less likely than a usual day a day with a factor is to have a play.
package struct FactorLikelihood: Sendable, Hashable, Identifiable {
  package var factor: DayFactor
  package var id: DayFactor { factor }
  /// The days counted that have the factor.
  package var days: Int
  /// Those of them that have a play.
  package var played: Int
  /// The chance of a day with the factor over the chance of a usual day, the rest of the day
  /// being as it was.
  package var ratio: Double
  /// The range of the ratio, which holds it with the probability of `DayLikelihood.level`.
  package var range: ClosedRange<Double>

  package init(
    factor: DayFactor, days: Int, played: Int, ratio: Double, range: ClosedRange<Double>
  ) {
    self.factor = factor
    self.days = days
    self.played = played
    self.ratio = ratio
    self.range = range
  }

  /// Whether the range leaves out 1, so the factor is more or less likely than usual.
  package var differs: Bool { range.lowerBound > 1 || range.upperBound < 1 }
}
