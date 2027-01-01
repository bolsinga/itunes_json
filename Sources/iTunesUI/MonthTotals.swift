//
//  MonthTotals.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation
import iTunesArchive

/// Every play of a year and of each of its months in the archive, with its play time, as
/// `tunes years --year --month` prints them. A play counts in the month of its date, so unlike the
/// chart of the months, which has only the plays that have a time, it has all of them.
struct MonthTotals: Hashable, Sendable, Codable {
  var year: PeriodPlays
  /// January to December.
  var months: [PeriodPlays]

  /// "All of 2026: 11,458 plays, 802h 14m".
  func summary(locale: Locale = .current) -> String {
    let yearName = String(year.year)
    let plays = year.plays.formatted(.plays.locale(locale))
    let time = year.formattedPlayTime(locale: locale)
    return String(
      localized: LocalizedStringResource(
        "All of \(yearName): \(plays), \(time)", locale: locale, bundle: #bundle,
        comment:
          "Every play of a year in the archive and their play time. The first variable is a year; the second a number of plays, such as 1,204 plays; the third a length of time, such as 802h 14m."
      ))
  }

  /// What the totals count, and where a month can have plays of the months before it.
  static func note(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "Each month counts every play on its date, with its play time. Where snapshots were far apart, a month can have plays of the months before it, since Music kept the time of only the last play.",
        locale: locale, bundle: #bundle,
        comment: "A note under the totals of the plays of each month of a year.")
    )
  }
}
