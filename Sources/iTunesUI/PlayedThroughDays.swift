//
//  PlayedThroughDays.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/31/26.
//

import Foundation
import iTunesArchive

/// The days that a list of the albums played through covers. Only plays with times show the order
/// they were played in, so it is the days whose plays have times, of the year when there is one.
enum PlayedThroughDays: Hashable, Sendable {
  /// Too few plays have times to split them into sessions.
  case noSessions
  /// No plays of the year have times.
  case noneIn(year: Int)
  case days(DateInterval)

  init(order: AlbumOrder, period: PlayPeriod, timeZone: TimeZone) throws {
    switch try PlayedThroughWindow(order: order, period: period, timeZone: timeZone) {
    case .noSessions: self = .noSessions
    case .days(let days): self = .days(days)
    case .noDays:
      // The Top report has no months, so a period with no days with times is a year.
      if case .year(let year) = period { self = .noneIn(year: year) } else { self = .noSessions }
    }
  }

  /// "Albums played through in order, from the plays with times, Jan 1 – Dec 24, 2026", or why
  /// there are none.
  func text(timeZone: TimeZone, locale: Locale = .current) -> String {
    switch self {
    case .noSessions:
      String(
        localized: LocalizedStringResource(
          "Too few plays have times to know the order they were played in.", locale: locale,
          bundle: #bundle,
          comment:
            "Why there is no list of the albums played through: too few plays have a time of their own."
        ))
    case .noneIn(let year):
      String(
        localized: LocalizedStringResource(
          "No plays of \(String(year)) have times, so the order they were played in is not known.",
          locale: locale, bundle: #bundle,
          comment:
            "Why there is no list of the albums played through in a year. The variable is the year."
        ))
    case .days(let days):
      String(
        localized: LocalizedStringResource(
          "Albums played through in order, from the plays with times, \(ChangesWording.days(of: days, timeZone: timeZone, locale: locale)).",
          locale: locale, bundle: #bundle,
          comment:
            "What a list of the albums played through covers. The variable is a range of days, such as Jan 1 – Dec 24, 2026."
        ))
    }
  }
}
