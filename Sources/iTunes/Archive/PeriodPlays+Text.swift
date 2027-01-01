//
//  PeriodPlays+Text.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation
import iTunesArchive

extension PeriodPlays {
  /// The year, or the month and the year, the plays and the play time. For example
  /// "March 2026: 120 play(s), 7h 2m". The command line is English, so the month is too.
  func text(locale: Locale = .current) -> String {
    let period = month.map { PlayPeriod.month(year: year, month: $0) } ?? .year(year)
    return "\(period.name): \(plays) play(s), \(formattedPlayTime(locale: locale))"
  }
}
