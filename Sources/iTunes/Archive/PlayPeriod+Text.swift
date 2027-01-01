//
//  PlayPeriod+Text.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation
import iTunesArchive

extension PlayPeriod {
  /// "all time", "2026" or "March 2026". The command line is English, so the month is too.
  var name: String {
    switch self {
    case .allTime: return "all time"
    case .year(let year): return String(year)
    case .month(let year, let month):
      // A calendar with no locale names a month "M03".
      var calendar = Calendar(identifier: .gregorian)
      calendar.locale = Locale(identifier: "en_US_POSIX")
      let names = calendar.monthSymbols
      guard names.indices.contains(month - 1) else { return String(year) }
      return "\(names[month - 1]) \(year)"
    }
  }
}
