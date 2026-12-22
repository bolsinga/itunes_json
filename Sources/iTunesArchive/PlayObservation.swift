//
//  PlayObservation.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

/// What one snapshot shows for one song. A missing count is 0. The date is the ISO 8601 `playDateUTC`.
package struct PlayObservation: Hashable, Sendable {
  package let count: Int
  package let date: String?

  package init(
    count: Int,
    date: String?
  ) {
    self.count = count
    self.date = date
  }
}
