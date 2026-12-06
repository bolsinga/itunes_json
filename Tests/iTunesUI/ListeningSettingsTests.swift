//
//  ListeningSettingsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import Testing
import iTunesArchive

@testable import iTunesUI

struct ListeningSettingsTests {
  @Test func aStoredYearStartsTheHistoryThere() {
    let policy = ListeningSettings.policy(sinceYear: 2015, timeZone: .gmt)
    #expect(policy == ListeningPolicy(timeZone: .gmt, sinceYear: 2015))
  }

  @Test func noYearIsAllOfTheHistory() {
    #expect(ListeningSettings.policy(sinceYear: 0, timeZone: .gmt) == .all(timeZone: .gmt))
    #expect(ListeningSettings.policy(sinceYear: -3, timeZone: .gmt) == .all(timeZone: .gmt))
  }

  @Test func theWindowStartsAt2015() {
    #expect(ListeningSettings.defaultSinceYear == 2015)
  }
}
