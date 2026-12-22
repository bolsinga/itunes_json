//
//  RankingMeasure.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

/// What a ranking orders by.
package enum RankingMeasure: String, Sendable, CaseIterable, Codable {
  /// How often the songs were played.
  case plays
  /// How long the songs were played: each play counts the song's duration.
  case playTime = "time"
}
