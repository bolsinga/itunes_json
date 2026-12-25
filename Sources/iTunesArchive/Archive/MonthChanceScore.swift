//
//  MonthChanceScore.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation

/// How the chances of a play in a month did on the months before (RFC 0008, "Next month"): each
/// month was given the chances that the months before it would have given, and scored by the
/// Brier score, the mean of (chance − played)², where played is 1 or 0, against simple guesses.
package struct MonthChanceScore: Sendable, Hashable {
  /// The months tested.
  package var months: Int
  /// The artists or albums of those months, each with a dated play in the year before its month.
  package var cases: Int
  /// The Brier score of the chances.
  package var brier: Double
  /// The Brier scores of the simple guesses: the share of all the cases before that were played,
  /// that share for those played the month before and for those not, and the share of the year
  /// before with a play.
  package var baseRateBrier: Double
  package var lastMonthBrier: Double
  package var yearShareBrier: Double
  /// How often the chances of each band came true.
  package var bands: [MonthChanceBand]

  package init(
    months: Int, cases: Int, brier: Double, baseRateBrier: Double, lastMonthBrier: Double,
    yearShareBrier: Double, bands: [MonthChanceBand]
  ) {
    self.months = months
    self.cases = cases
    self.brier = brier
    self.baseRateBrier = baseRateBrier
    self.lastMonthBrier = lastMonthBrier
    self.yearShareBrier = yearShareBrier
    self.bands = bands
  }

  /// The Brier score of the best simple guess.
  package var bestGuessBrier: Double { min(baseRateBrier, lastMonthBrier, yearShareBrier) }

  /// Whether the chances did better than every simple guess.
  package var wins: Bool { brier < bestGuessBrier }

  /// How much better the chances did than the best simple guess, as a share of its score.
  package var skill: Double { bestGuessBrier > 0 ? 1 - brier / bestGuessBrier : 0 }
}
