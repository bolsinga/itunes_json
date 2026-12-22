//
//  LongRunPeriod.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation

/// How long each point of a long run is (RFC 0008, Step 3). Where the periods start is a
/// `LongRunAlignment`.
package enum LongRunPeriod: String, Sendable, Hashable, CaseIterable {
  /// Twelve months.
  case year
  /// Six months.
  case halfYear

  /// The months of a period.
  package var months: Int { self == .year ? 12 : 6 }
}
