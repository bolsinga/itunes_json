//
//  LongRun.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation

/// The artists or albums that have been played clearly more, or clearly less, over the years.
package struct LongRun: Sendable, Hashable {
  package var subject: RankingSubject
  package var period: LongRunPeriod
  /// Where the periods are laid.
  package var alignment: LongRunAlignment
  /// The complete periods of the history, oldest first.
  package var periods: [DateInterval]
  /// The months after the first song of an item was added before its periods start.
  package var waitMonths: Int
  /// The fewest periods that an item is judged over.
  package var atLeast: Int
  /// The probability that a range holds its trend.
  package var level: Double
  /// The share, 0 to 1, of the plays of the periods that have no time and were spread into them.
  package var estimatedShare: Double
  /// The items whose whole range is above 1, the clearest first: by the low end of the range.
  package var growing: [ItemTrend]
  /// The items whose whole range is below 1, the clearest first: by the high end of the range.
  package var fading: [ItemTrend]
  /// The items that are judged, whose trend is up or down but whose range has 1 in it.
  package var unsureGrowing: Int
  package var unsureFading: Int
  /// The items with plays that have fewer than `atLeast` periods, so are not judged.
  package var tooFewPeriods: Int
  /// The items that are played in fewer than `LongRun.playedShare` of their periods, so are not
  /// judged: a steady change does not fit plays that are all in a few periods.
  package var tooSparse: Int

  /// The least share of its periods that an item is played in to be judged. An item played in two
  /// periods of 23, after none for ten years, fits a curve that starts near none and climbs fast,
  /// and fits it so closely that its range is narrow. It came back, and has no steady trend.
  static let playedShare = 0.25

  /// A period has a play of an item when it has half a play or more, so that the plays that have
  /// no time, spread thinly over a long gap, do not count as a play in each period of it.
  static let playedPlays = 0.5

  /// Whether the history has fewer complete periods than `atLeast`, so nothing can be judged.
  package var isTooShort: Bool { periods.count < atLeast }

  package init(
    subject: RankingSubject, period: LongRunPeriod, alignment: LongRunAlignment = .latest,
    periods: [DateInterval], waitMonths: Int,
    atLeast: Int, level: Double, estimatedShare: Double, growing: [ItemTrend],
    fading: [ItemTrend], unsureGrowing: Int, unsureFading: Int, tooFewPeriods: Int,
    tooSparse: Int = 0
  ) {
    self.subject = subject
    self.period = period
    self.alignment = alignment
    self.periods = periods
    self.waitMonths = waitMonths
    self.atLeast = atLeast
    self.level = level
    self.estimatedShare = estimatedShare
    self.growing = growing
    self.fading = fading
    self.unsureGrowing = unsureGrowing
    self.unsureFading = unsureFading
    self.tooFewPeriods = tooFewPeriods
    self.tooSparse = tooSparse
  }
}
