//
//  Track+RequiredValues.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/26/26.
//

import Foundation

extension Track {
  /// The required numbers this track does not have. Absent, zero and negative numbers are missing.
  package var missingRequiredFields: [String] {
    [
      ("track number", trackNumber), ("track count", trackCount), ("year", year),
      ("duration", totalTime),
    ].filter { $0.1.positive == nil }.map { $0.0 }
  }
}
