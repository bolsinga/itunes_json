//
//  RankedOverTime.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation

/// An artist or album of the most played of the range, and where it ranked in each period.
package struct RankedOverTime: Sendable, Hashable, Identifiable {
  /// The index of the artist or album in its table of the history.
  package var id: Int
  package var title: String
  /// For an album that is not a compilation.
  package var artist: String?
  /// The dated plays over the whole range.
  package var totalPlays: Int
  /// One for each of `RankingOverTime.periods`, oldest first.
  package var ranks: [PeriodRank]

  package init(id: Int, title: String, artist: String?, totalPlays: Int, ranks: [PeriodRank]) {
    self.id = id
    self.title = title
    self.artist = artist
    self.totalPlays = totalPlays
    self.ranks = ranks
  }
}
