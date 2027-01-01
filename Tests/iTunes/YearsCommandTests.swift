//
//  YearsCommandTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation
import Testing

@testable import iTunes
@testable import iTunesArchive

struct YearsCommandTests {
  @Test func yearsTakesAYearAndAMonth() throws {
    let command = try #require(
      try YearsCommand.parseAsRoot(["--year", "2026", "--month", "3", "--file", "a.db"])
        as? YearsCommand)
    #expect(command.year == 2026 && command.month == 3)
    #expect(command.archive.file == "a.db")
    let all = try #require(try YearsCommand.parseAsRoot([]) as? YearsCommand)
    #expect(all.year == nil && all.month == nil)
  }

  @Test func aMonthNeedsAYearAndIsOneToTwelve() {
    #expect(throws: (any Error).self) { try YearsCommand.parseAsRoot(["--month", "3"]) }
    #expect(throws: (any Error).self) {
      try YearsCommand.parseAsRoot(["--year", "2026", "--month", "13"])
    }
    #expect(throws: (any Error).self) {
      try YearsCommand.parseAsRoot(["--year", "2026", "--month", "0"])
    }
  }

  @Test func theTotalNamesItsYearOrMonth() {
    let locale = Locale(identifier: "en_US")
    #expect(
      PeriodPlays(year: 2026, plays: 120, playTime: 25_200_000).text(locale: locale)
        == "2026: 120 play(s), 7h")
    #expect(
      PeriodPlays(year: 2026, month: 3, plays: 1, playTime: 3_720_000).text(locale: locale)
        == "March 2026: 1 play(s), 1h 2m")
  }
}
