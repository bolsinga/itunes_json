//
//  RisingAndFalling.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation

/// The artists or albums that are played clearly more, or clearly less, lately than before.
package struct RisingAndFalling: Sendable, Hashable {
  package var subject: RankingSubject
  /// What the plays lately are compared with.
  package var baseline: ChangeBaseline
  /// The days of the baseline, and the same number of days lately. Lately ends at the start of
  /// today, or at the end of the day of the last snapshot when that is earlier, since plays after
  /// it are not known yet. The baseline is the days just before, or the same days a year earlier.
  package var before: DateInterval
  package var lately: DateInterval
  /// Whether the window before starts before the history does, so that its plays are too few and
  /// everything would look like it rose. Nothing is rising or falling then.
  package var isTruncated: Bool
  /// Whether the snapshots around the days a year earlier are too far apart for the plays that
  /// have no time to be spread well into them. Nothing is rising or falling then.
  package var isSparse: Bool
  /// How many times more the plays vary than if each were independent of the others, as an
  /// album played through does: the Pearson χ² of the dated plays of each item on each day, over
  /// its degrees of freedom, and at least 1. The plays are divided by it before they are compared.
  package var dispersion: Double
  /// The plays of the library in each window.
  package var beforePlays: Double
  package var latelyPlays: Double
  /// The share, 0 to 1, of the plays of both windows that have no time and were spread into them.
  package var estimatedShare: Double
  /// What a typical item plays like, fitted from the window before. nil when a window has no plays,
  /// and then nothing is rising or falling.
  package var prior: GammaPrior?
  /// The probability that a range holds its ratio.
  package var level: Double
  /// The items whose whole range is above 1, the clearest first: by the low end of the range.
  package var rising: [ItemChange]
  /// The items whose whole range is below 1, the clearest first: by the high end of the range.
  package var falling: [ItemChange]
  /// The items whose ratio is above or below 1, but whose range has 1 in it, so there are too few
  /// plays to be sure.
  package var unsureRising: Int
  package var unsureFalling: Int

  package init(
    subject: RankingSubject, baseline: ChangeBaseline = .daysBefore, before: DateInterval,
    lately: DateInterval, isTruncated: Bool = false, isSparse: Bool = false,
    dispersion: Double = 1, beforePlays: Double,
    latelyPlays: Double, estimatedShare: Double, prior: GammaPrior?, level: Double,
    rising: [ItemChange], falling: [ItemChange], unsureRising: Int, unsureFalling: Int
  ) {
    self.subject = subject
    self.baseline = baseline
    self.before = before
    self.lately = lately
    self.isTruncated = isTruncated
    self.isSparse = isSparse
    self.dispersion = dispersion
    self.beforePlays = beforePlays
    self.latelyPlays = latelyPlays
    self.estimatedShare = estimatedShare
    self.prior = prior
    self.level = level
    self.rising = rising
    self.falling = falling
    self.unsureRising = unsureRising
    self.unsureFalling = unsureFalling
  }
}
