//
//  ListeningSettingsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import Testing

@testable import iTunesArchive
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

  @Test func theKeyThatIsStoredDoesNotChange() {
    // A new name would lose what a person chose.
    #expect(ListeningSettings.sinceYearKey == "listening.sinceYear")
  }

  @Test func theStartIsOfferedFromThirtyYearsBack() throws {
    let now = try #require("2026-12-08T10:00:00Z".iso8601Date)
    let options = ListeningSettings.sinceYearOptions(including: 2015, now: now)
    #expect(options.first == 0 && options[1] == 2026 && options.last == 1996)
    #expect(options.count == 32)
  }

  @Test func aStoredStartOutsideTheOptionsIsKept() throws {
    let now = try #require("2026-12-08T10:00:00Z".iso8601Date)
    #expect(ListeningSettings.sinceYearOptions(including: 1980, now: now).contains(1980))
    #expect(ListeningSettings.sinceYearOptions(including: 0, now: now).count == 32)
    #expect(ListeningSettings.validSinceYear(-5) == 0)
    #expect(ListeningSettings.validSinceYear(2015) == 2015)
  }

  @Test func theSnapshotsAreNotShownToBeginWith() {
    #expect(ListeningSettings.defaultShowSnapshots == false)
  }

  @Test func theKeyOfTheSnapshotsDoesNotChange() {
    #expect(ListeningSettings.showSnapshotsKey == "reports.showSnapshots")
  }
}
