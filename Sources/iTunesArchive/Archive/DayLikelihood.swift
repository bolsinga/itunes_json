//
//  DayLikelihood.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// How much the weekday, the month and the plays of the weeks before change the chance that a day
/// has a play of an artist or album (RFC 0008, Step 4).
package struct DayLikelihood: Sendable, Hashable {
  package var subject: RankingSubject
  /// The index of the artist or album in its table of the history.
  package var id: Int
  package var title: String
  /// For an album that is not a compilation.
  package var artist: String?
  /// The days that are counted, or nil when no day has plays with times. They are the days of
  /// `ListeningHistory.dayChances(by:days:limit:now:)`, less the first `dayLookBack` days, which
  /// are only the weeks before the first of them.
  package var window: DateInterval?
  /// The days of the window.
  package var days: Int
  /// The days of the window with a play.
  package var played: Int
  /// The probability that a range holds its ratio.
  package var level: Double
  /// The weekdays, Sunday first. Empty when there are too few days or no fit.
  package var weekdays: [FactorLikelihood]
  /// The months, January first. Empty when the window is shorter than
  /// `ListeningHistory.dayLikelihoodMonthDays`.
  package var months: [FactorLikelihood]
  /// A play the day before, and none in the weeks before.
  package var lately: [FactorLikelihood]
  /// A cell for each weekday of each month with days counted, by weekday and then month. Empty
  /// when there are too few days, or every day or none has a play.
  package var grid: [DayGridCell]

  package init(
    subject: RankingSubject, id: Int, title: String, artist: String? = nil,
    window: DateInterval?, days: Int, played: Int, level: Double,
    weekdays: [FactorLikelihood] = [], months: [FactorLikelihood] = [],
    lately: [FactorLikelihood] = [], grid: [DayGridCell] = []
  ) {
    self.subject = subject
    self.id = id
    self.title = title
    self.artist = artist
    self.window = window
    self.days = days
    self.played = played
    self.level = level
    self.weekdays = weekdays
    self.months = months
    self.lately = lately
    self.grid = grid
  }

  /// The cell of a weekday and a month, or nil when it has no days.
  package func cell(weekday: Int, month: Int) -> DayGridCell? {
    grid.first { $0.weekday == weekday && $0.month == month }
  }

  /// Whether the factors were worked out.
  package var isFitted: Bool { !weekdays.isEmpty }
}
