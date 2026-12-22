//
//  MonthsMarkdownTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

struct MonthsMarkdownTests {
  private let year = YearMonths(
    year: 2016,
    months: (1...12).map {
      MonthPlays(
        month: $0,
        start: Calendar(identifier: .gregorian).date(from: DateComponents(year: 2016, month: $0))
          ?? .now, plays: $0 == 2 ? 7 : 0)
    }, undated: 3)

  @Test func aYearIsATableWithTheUndatedPlaysSaid() {
    let markdown = MonthsMarkdown(locale: Locale(identifier: "en_US")).format(year)
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# Plays by month, 2016")
    #expect(lines[2] == "| Month | Plays |")
    #expect(lines[4] == "| January | 0 |")
    #expect(lines[5] == "| February | 7 |")
    #expect(lines[15] == "| December | 0 |")
    #expect(lines[17].hasPrefix("7 plays have a time. 3 more are in no month"))
  }

  @Test func theMonthsAreInTheLanguageOfTheLocale() {
    #expect(
      MonthsMarkdown(locale: Locale(identifier: "fr_FR")).format(year).contains("| février | 7 |"))
  }

  @Test func anEstimatedYearHasTheDatedAndTheEstimatedPlays() {
    var estimated = year
    estimated.isEstimated = true
    estimated.undated = 0
    estimated.months[1].estimatedPlays = 2.6
    let lines = MonthsMarkdown(locale: Locale(identifier: "en_US")).format(estimated)
      .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[2] == "| Month | Plays | Dated | Estimated |")
    #expect(lines[5] == "| February | 10 | 7 | 3 |")
    #expect(lines[17].hasPrefix("7 plays have a time. The others are an estimate of 3 plays"))
  }
}
