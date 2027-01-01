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
}

extension PlayPeriod {
  /// The dates of the year in `timeZone`, or nil for all time.
  package func interval(in timeZone: TimeZone) throws -> DateInterval? {
    guard case .year(let year) = self else { return nil }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    guard let start = calendar.date(from: DateComponents(year: year)),
      let end = calendar.date(byAdding: .year, value: 1, to: start)
    else { throw ArchiveReadError.invalidYear(year) }
    return DateInterval(start: start, end: end)
  }
}
