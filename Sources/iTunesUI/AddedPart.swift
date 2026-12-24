//
//  AddedPart.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// The parts of the plays of a year, by when their songs were added.
enum AddedPart: CaseIterable {
  case thatYear
  case yearBefore
  case earlier

  /// The plays of the part in a year.
  func plays(of year: YearPlaysByAdded) -> Int {
    switch self {
    case .thatYear: year.addedThatYear
    case .yearBefore: year.addedYearBefore
    case .earlier: year.addedEarlier
    }
  }
}
