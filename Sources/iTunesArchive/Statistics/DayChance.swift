//
//  DayChance.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// The chance that a day has a play of an artist or album, from the days of a window that had one
/// (RFC 0008, Step 4).
///
/// The plain chance is the days with a play over the days. A Jeffreys prior, Beta(½, ½), keeps 1
/// day in 3 from being read as exactly a third and gives a range. Days are not independent, since
/// listening comes in runs, so a range for independent days is too narrow. How much more the weeks
/// vary than independent days would is the dispersion, as in Step 3, and the days are divided by it
/// before the range is worked out, which widens the range by about its square root. That is the
/// variance that resampling whole weeks would find, worked out without random numbers.
enum DayChance {
  struct Estimate: Hashable {
    /// The middle of the range: the mean of the Beta of the days.
    var chance: Double
    var lower: Double
    var upper: Double
    /// How many times more the days with a play vary from week to week than independent days do,
    /// at least 1.
    var dispersion: Double
  }

  /// The chance from each week of a window: its days, and its days with a play.
  /// - Parameter level: The probability that the range holds the chance.
  static func estimate(weeks: [(days: Int, played: Int)], level: Double) -> Estimate {
    let days = Double(weeks.reduce(0) { $0 + $1.days })
    let played = Double(weeks.reduce(0) { $0 + $1.played })
    let dispersion = dispersion(of: weeks, days: days, played: played)
    let a = played / dispersion + 0.5
    let b = (days - played) / dispersion + 0.5
    return Estimate(
      chance: a / (a + b),
      lower: SpecialFunctions.inverseIncompleteBeta((1 - level) / 2, a, b),
      upper: SpecialFunctions.inverseIncompleteBeta((1 + level) / 2, a, b),
      dispersion: dispersion)
  }

  /// The Pearson χ² of the days with a play of each week, against the chance of the whole window,
  /// over its degrees of freedom, and at least 1.
  static func dispersion(of weeks: [(days: Int, played: Int)], days: Double, played: Double)
    -> Double
  {
    guard weeks.count > 1, days > 0 else { return 1 }
    let chance = played / days
    guard chance > 0, chance < 1 else { return 1 }
    var sum = 0.0
    for week in weeks where week.days > 0 {
      let expected = Double(week.days) * chance
      let difference = Double(week.played) - expected
      sum += difference * difference / (expected * (1 - chance))
    }
    return max(1, sum / Double(weeks.count - 1))
  }
}
