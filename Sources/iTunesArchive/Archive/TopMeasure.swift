//
//  TopMeasure.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/31/26.
//

import Foundation

/// What a top list ranks by: a measure of the archive's plays, or the times an album was played
/// through in order (RFC 0008, Step 6), which only albums are ranked by.
package enum TopMeasure: String, Sendable, Hashable, CaseIterable {
  case plays
  /// The same raw value as `RankingMeasure.playTime`, so a stored choice keeps its meaning.
  case time
  case through

  /// The measure of the archive's ranking, or nil for `through`, which the listening history
  /// counts.
  package var ranking: RankingMeasure? {
    switch self {
    case .plays: .plays
    case .time: .playTime
    case .through: nil
    }
  }

  /// The measures that `subject` can be ranked by.
  package static func measures(of subject: RankingSubject) -> [TopMeasure] {
    subject == .album ? allCases : [.plays, .time]
  }
}
