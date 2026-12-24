//
//  ListeningLevels.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation

/// The months of the plays and the levels that the measured ones fall into (RFC 0008, "Change
/// points").
package struct ListeningLevels: Sendable, Hashable {
  /// Every whole month of the history, oldest first.
  package var months: [LevelMonth]
  /// The levels, oldest first. A run of measured months that is too short has none.
  package var levels: [ListeningLevel]

  package init(months: [LevelMonth], levels: [ListeningLevel]) {
    self.months = months
    self.levels = levels
  }

  /// The levels that start where the plays a month change, which are all but the first of each
  /// run.
  package var changes: [ListeningLevel] { levels.filter { $0.change != nil } }
}
