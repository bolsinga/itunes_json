//
//  LongRunAlignment.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation

/// Where the periods of a long run are laid.
package enum LongRunAlignment: Sendable, Hashable {
  /// The last period ends where the history shown ends, and the others are laid back from it, so
  /// the latest listening is in.
  case latest
  /// The periods start on the first of this month, 1 for January to 12 for December. Half-years
  /// that start in a month also start six months later, so 1 and 7 are the same for them.
  case month(Int)

  /// The month, 1 to 12, that `month` stands for, or nil for `latest`.
  var startMonth: Int? {
    guard case .month(let month) = self else { return nil }
    return (month - 1).modulo(12) + 1
  }
}

extension Int {
  /// The remainder that is never negative.
  fileprivate func modulo(_ divisor: Int) -> Int {
    let remainder = self % divisor
    return remainder < 0 ? remainder + divisor : remainder
  }
}
