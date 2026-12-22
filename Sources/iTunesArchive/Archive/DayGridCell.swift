//
//  DayGridCell.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// The days of a weekday in a month, and those of them with a play, for the grid of the chance by
/// month and weekday.
package struct DayGridCell: Sendable, Hashable {
  /// 1 for Sunday to 7 for Saturday, as `Calendar` numbers them.
  package var weekday: Int
  /// 1 to 12.
  package var month: Int
  /// The days counted that are this weekday in this month.
  package var days: Int
  /// Those of them with a play.
  package var played: Int

  package init(weekday: Int, month: Int, days: Int, played: Int) {
    self.weekday = weekday
    self.month = month
    self.days = days
    self.played = played
  }

  /// The share of the days with a play, 0 to 1, or 0 with no days.
  package var share: Double { days > 0 ? Double(played) / Double(days) : 0 }
}
