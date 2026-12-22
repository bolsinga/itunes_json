//
//  ListeningPolicy.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation

/// Which plays an analysis is given, and the time zone its days are in (RFC 0008, "The resolution
/// policy"). The library has no start of its own: the caller says where the history that it
/// trusts begins.
package struct ListeningPolicy: Hashable, Sendable {
  /// The zone that a day is midnight to midnight in. It is the zone of its identifier, so that a
  /// policy made with `.current` and one made with `.autoupdatingCurrent` are the same policy.
  package let timeZone: TimeZone
  /// The first moment that a play can have. `.distantPast` is all of the history.
  package let since: Date

  package init(timeZone: TimeZone = .current, since: Date) {
    self.timeZone = TimeZone(identifier: timeZone.identifier) ?? timeZone
    self.since = since
  }

  /// The plays from the start of January 1 of `sinceYear` in `timeZone`.
  package init(timeZone: TimeZone = .current, sinceYear: Int) {
    let zone = TimeZone(identifier: timeZone.identifier) ?? timeZone
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    self.init(
      timeZone: zone, since: calendar.date(from: DateComponents(year: sinceYear)) ?? .distantPast)
  }

  /// Every play of the history.
  package static func all(timeZone: TimeZone = .current) -> ListeningPolicy {
    ListeningPolicy(timeZone: timeZone, since: .distantPast)
  }
}
