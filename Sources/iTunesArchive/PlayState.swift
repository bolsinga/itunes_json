//
//  PlayState.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

/// The last count and date the fold accepted as a baseline. The count is Music's own, so it can be 0 with a date, when Music
/// dropped the count and kept the date. `seenDate` is empty only while `seenCount` is 0 and no date has been seen.
struct PlayState: Hashable, Sendable {
  var seenCount: Int
  var seenDate: String
}
