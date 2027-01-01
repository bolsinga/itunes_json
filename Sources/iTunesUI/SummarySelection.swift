//
//  SummarySelection.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation
import iTunesArchive

/// What the Summary report shows: all time, a year or a month of it, and how many albums and
/// artists each table has.
struct SummarySelection: Hashable, Sendable {
  /// The year, or 0 for all time.
  var year: Int
  /// The month, 1 to 12, of the year, or 0 for the whole year.
  var month: Int
  var top: Int

  init(year: Int = 0, month: Int = 0, top: Int = TopListSelection.defaultLimit) {
    self.year = year
    self.month = month
    self.top = top
  }

  var period: PlayPeriod {
    guard year != 0 else { return .allTime }
    guard (1...12).contains(month) else { return .year(year) }
    return .month(year: year, month: month)
  }

  /// A year with no plays is all time, and a month of no year or out of 1 to 12 is the whole
  /// year. A top that is not offered is the default.
  func valid(in years: [Int]) -> SummarySelection {
    var valid = self
    if valid.year != 0 && !years.contains(valid.year) { valid.year = 0 }
    if valid.year == 0 || !(1...12).contains(valid.month) { valid.month = 0 }
    if !TopListSelection.limits.contains(valid.top) { valid.top = TopListSelection.defaultLimit }
    return valid
  }
}
