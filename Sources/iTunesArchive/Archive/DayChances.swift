//
//  DayChances.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// The chance of a day with each of the artists or albums played on the most days.
package struct DayChances: Sendable, Hashable {
  package var subject: RankingSubject
  /// The days that are counted, or nil when no day has plays with times. They start after the last
  /// gap between snapshots of more than `ListeningHistory.daySnapshotGap` days that hides too many
  /// plays (`ListeningHistory.daySnapshotGapUndatedShare`), and end at the end of the day of the
  /// last snapshot, or at the start of today when that is earlier.
  package var window: DateInterval?
  /// The days of the window.
  package var days: Int
  /// The share, 0 to 1, of the plays of the window that have no time. They are in no day, so they
  /// are not counted.
  package var undatedShare: Double
  /// The probability that a range holds its chance.
  package var level: Double
  /// The items played on the most days, the most first. It is empty when the window has fewer
  /// than `ListeningHistory.dayChanceMinimumDays` days.
  package var items: [ItemDayChance]

  package init(
    subject: RankingSubject, window: DateInterval?, days: Int, undatedShare: Double = 0,
    level: Double, items: [ItemDayChance]
  ) {
    self.subject = subject
    self.window = window
    self.days = days
    self.undatedShare = undatedShare
    self.level = level
    self.items = items
  }
}
