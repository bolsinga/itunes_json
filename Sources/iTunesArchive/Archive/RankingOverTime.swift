//
//  RankingOverTime.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation

/// The most played artists or albums of the range, and the place each had in each period.
package struct RankingOverTime: Sendable, Hashable {
  package var subject: RankingSubject
  package var scope: RankingScope
  /// Every year from the first with a dated play to the last, or the 12 months of the year,
  /// oldest first.
  package var periods: [RankingPeriod]
  /// The most played of the range, the most first.
  package var items: [RankedOverTime]
  /// The last period, when it is not over yet.
  package var partialPeriod: RankingPeriod?

  package init(
    subject: RankingSubject, scope: RankingScope = .years, periods: [RankingPeriod],
    items: [RankedOverTime], partialPeriod: RankingPeriod?
  ) {
    self.subject = subject
    self.scope = scope
    self.periods = periods
    self.items = items
    self.partialPeriod = partialPeriod
  }
}
