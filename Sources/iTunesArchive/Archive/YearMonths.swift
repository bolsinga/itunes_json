//
//  YearMonths.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation

/// The plays of one year by month, in the time zone of the policy.
package struct YearMonths: Sendable, Hashable {
  package var year: Int
  /// Always 12 months, with 0 for a month that has no plays.
  package var months: [MonthPlays]
  /// The plays of the year that have no time, so that they are in no month (RFC 0008, "A play that
  /// is not dated").
  package var undated: Int
  /// The month, 1 to 12, that the time that was asked for is in, which is not over yet.
  package var partialMonth: Int?
  /// Whether the months have an estimate of the plays that have no time. Then `undated` is 0, since
  /// those plays are in the months that the estimate puts them in.
  package var isEstimated: Bool

  package init(
    year: Int, months: [MonthPlays], undated: Int, partialMonth: Int? = nil,
    isEstimated: Bool = false
  ) {
    self.year = year
    self.months = months
    self.undated = undated
    self.partialMonth = partialMonth
    self.isEstimated = isEstimated
  }

  /// The plays of the months that are estimated, which is 0 when they are not.
  package var estimatedPlays: Double { months.reduce(0) { $0 + $1.estimatedPlays } }

  package var datedPlays: Int { months.reduce(0) { $0 + $1.plays } }
  package var totalPlays: Int { datedPlays + undated }
}
