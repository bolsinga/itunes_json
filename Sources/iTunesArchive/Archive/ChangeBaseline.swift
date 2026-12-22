//
//  ChangeBaseline.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation

/// What the plays lately are compared with (RFC 0008, Step 3).
package enum ChangeBaseline: String, Sendable, Hashable, CaseIterable {
  /// The same number of days just before.
  case daysBefore
  /// The same days a year earlier.
  case yearEarlier
}
