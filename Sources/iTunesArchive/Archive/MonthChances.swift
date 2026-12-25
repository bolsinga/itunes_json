//
//  MonthChances.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation

/// The chance that each artist or album played in the year before is played in a month (RFC
/// 0008, "Next month"), and how well such chances did on the months before it.
package struct MonthChances: Sendable, Hashable {
  /// Artists or albums.
  package var subject: RankingSubject
  /// The start of the month that the chances are for, the one after the last whole month, or nil
  /// when one of the months right before it is not measured.
  package var month: Date?
  /// The artists or albums with a dated play in the year before the month, the likeliest first.
  package var items: [MonthChanceItem]
  /// How the chances did on the months before, or nil when there are too few to test.
  package var score: MonthChanceScore?

  package init(
    subject: RankingSubject, month: Date?, items: [MonthChanceItem] = [],
    score: MonthChanceScore? = nil
  ) {
    self.subject = subject
    self.month = month
    self.items = items
    self.score = score
  }

  /// Whether the chances did better on the months before than every simple guess, so they are
  /// shown.
  package var wins: Bool { score?.wins ?? false }
}
