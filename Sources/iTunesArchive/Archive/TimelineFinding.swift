//
//  TimelineFinding.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

/// What the timeline rules noticed about one song. See RFC 0005, "Shared play dates" and "Date
/// added and date released".
struct TimelineFinding: Hashable, Sendable {
  let persistentID: UInt
  let code: TimelineFindingCode
  let detail: String
}
