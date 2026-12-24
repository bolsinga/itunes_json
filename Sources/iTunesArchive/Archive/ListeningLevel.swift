//
//  ListeningLevel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation

/// A stretch of months whose plays stay about one level (RFC 0008, "Change points").
package struct ListeningLevel: Sendable, Hashable, Identifiable {
  /// The start of its first month, and of the month after its last, in the time zone of the
  /// history.
  package var start: Date
  package var end: Date
  package var months: Int
  /// The mean plays of its months.
  package var perMonth: Double
  /// Its plays a month over those of the level before it, when the one before is in the same run
  /// of measured months. nil for the first level of a run.
  package var change: Double?

  package var id: Date { start }

  package init(start: Date, end: Date, months: Int, perMonth: Double, change: Double? = nil) {
    self.start = start
    self.end = end
    self.months = months
    self.perMonth = perMonth
    self.change = change
  }
}
