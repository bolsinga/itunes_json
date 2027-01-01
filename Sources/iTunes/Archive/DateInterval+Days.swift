//
//  DateInterval+Days.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation

extension DateInterval {
  /// The first and the last day, such as "Mar 1, 2026 to Mar 31, 2026", in `timeZone`. The
  /// interval ends at the start of the day after its last.
  func daysText(timeZone: TimeZone, locale: Locale = .current) -> String {
    var style = Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale)
    style.timeZone = timeZone
    let last = max(start, end.addingTimeInterval(-1))
    return "\(start.formatted(style)) to \(last.formatted(style))"
  }
}
