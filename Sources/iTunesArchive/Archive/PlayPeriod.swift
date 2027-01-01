//
//  PlayPeriod.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

package enum PlayPeriod: Sendable, Hashable {
  case allTime
  /// A calendar year in the machine's time zone.
  case year(Int)
  /// A month, 1 to 12, of a calendar year in the machine's time zone.
  case month(year: Int, month: Int)
}

extension PlayPeriod {
  /// The dates of the year or the month in `timeZone`, or nil for all time.
  package func interval(in timeZone: TimeZone) throws -> DateInterval? {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let (components, length): (DateComponents, Calendar.Component)
    switch self {
    case .allTime: return nil
    case .year(let year): (components, length) = (DateComponents(year: year), .year)
    case .month(let year, let month):
      guard (1...12).contains(month) else { throw ArchiveReadError.invalidMonth(month) }
      (components, length) = (DateComponents(year: year, month: month), .month)
    }
    guard let start = calendar.date(from: components),
      let end = calendar.date(byAdding: length, value: 1, to: start)
    else { throw ArchiveReadError.invalidYear(components.year ?? 0) }
    return DateInterval(start: start, end: end)
  }
}
