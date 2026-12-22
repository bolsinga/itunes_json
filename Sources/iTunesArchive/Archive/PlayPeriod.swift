//
//  PlayPeriod.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

package enum PlayPeriod: Sendable, Hashable {
  case allTime
  /// A calendar year in the machine's time zone.
  case year(Int)
}
