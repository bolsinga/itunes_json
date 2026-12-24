//
//  DayLikelihoodSection.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// The lists of the factors, in the order they are shown.
enum DayLikelihoodSection: CaseIterable {
  case weekdays, months, lately

  func factors(of likelihood: DayLikelihood, firstWeekday: Int) -> [FactorLikelihood] {
    switch self {
    case .weekdays:
      // In the order of the locale's week.
      likelihood.weekdays.sorted {
        order(of: $0.factor, firstWeekday: firstWeekday)
          < order(of: $1.factor, firstWeekday: firstWeekday)
      }
    case .months: likelihood.months
    case .lately: likelihood.lately
    }
  }

  private func order(of factor: DayFactor, firstWeekday: Int) -> Int {
    guard case .weekday(let weekday) = factor else { return 0 }
    return (weekday - firstWeekday + 7) % 7
  }

  /// The weekdays, 1 for Sunday to 7 for Saturday, in the order of a week that starts on
  /// `firstWeekday`.
  static func weekdays(firstWeekday: Int) -> [Int] {
    (0..<7).map { (firstWeekday - 1 + $0) % 7 + 1 }
  }
}
