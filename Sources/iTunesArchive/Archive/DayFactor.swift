//
//  DayFactor.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// Something about a day that can make a play of an artist or album more or less likely.
package enum DayFactor: Sendable, Hashable {
  /// A weekday, 1 for Sunday to 7 for Saturday, as `Calendar` numbers them.
  case weekday(Int)
  /// A month, 1 to 12.
  case month(Int)
  /// The day before had a play.
  case afterPlay
  /// None of the `ListeningHistory.dayLookBack` days before had a play.
  case afterQuiet
}
