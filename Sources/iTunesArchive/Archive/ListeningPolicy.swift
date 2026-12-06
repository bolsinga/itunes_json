//
//  ListeningPolicy.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation

/// Which plays an analysis is given, and the time zone its days are in (RFC 0008, "The resolution
/// policy").
public struct ListeningPolicy: Hashable, Sendable {
  /// The year that the monthly snapshots start in, and the default start of the plays.
  public static let defaultSinceYear = 2015

  /// The zone that a day is midnight to midnight in. It is the zone of its identifier, so that a
  /// policy made with `.current` and one made with `.autoupdatingCurrent` are the same policy.
  public let timeZone: TimeZone
  /// The first moment that a play can have. `.distantPast` is all of the history.
  public let since: Date

  /// - Parameter since: The first moment of the plays. By default it is the start of January 1 of
  ///   `defaultSinceYear` in `timeZone`.
  public init(timeZone: TimeZone = .current, since: Date? = nil) {
    let zone = TimeZone(identifier: timeZone.identifier) ?? timeZone
    self.timeZone = zone
    self.since = since ?? Self.defaultSince(in: zone)
  }

  /// Every play of the history.
  public static func all(timeZone: TimeZone = .current) -> ListeningPolicy {
    ListeningPolicy(timeZone: timeZone, since: .distantPast)
  }

  private static func defaultSince(in timeZone: TimeZone) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    return calendar.date(from: DateComponents(year: defaultSinceYear)) ?? .distantPast
  }
}
