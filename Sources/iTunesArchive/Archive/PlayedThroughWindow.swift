//
//  PlayedThroughWindow.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation

/// The days that the albums played through in a period cover. Only plays with times show the order
/// they were played in, so it is the days of the period whose plays have times.
package enum PlayedThroughWindow: Sendable, Hashable {
  /// Too few plays have times to split them into sessions.
  case noSessions
  /// No plays of the period have times.
  case noDays
  case days(DateInterval)

  package init(order: AlbumOrder, period: PlayPeriod, timeZone: TimeZone) throws {
    guard order.window != nil, order.split else {
      self = .noSessions
      return
    }
    guard let days = try order.days(in: period, timeZone: timeZone) else {
      self = .noDays
      return
    }
    self = .days(days)
  }
}
