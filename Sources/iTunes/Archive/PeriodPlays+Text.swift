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
  /// "March 2026: 120 play(s), 7h 0m". The command line is English, so the month is too.
  func text(locale: Locale = .current) -> String {
    var period = String(year)
    if let month {
      // A calendar with no locale names a month "M03".
      var calendar = Calendar(identifier: .gregorian)
      calendar.locale = Locale(identifier: "en_US_POSIX")
      let names = calendar.monthSymbols
      if names.indices.contains(month - 1) { period = "\(names[month - 1]) \(year)" }
    }
    return "\(period): \(plays) play(s), \(formattedPlayTime(locale: locale))"
  }
}
