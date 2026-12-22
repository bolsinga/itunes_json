//
//  PlayTime.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

/// How a play time is shown.
package enum PlayTime {
  /// Hours and minutes, with the seconds left off. For example "1h 2m".
  package static func format(milliseconds: Int, locale: Locale = .current) -> String {
    Duration.milliseconds(milliseconds).formatted(
      .units(
        allowed: [.hours, .minutes], width: .narrow, fractionalPart: .hide(rounded: .towardZero)
      ).locale(locale))
  }
}
