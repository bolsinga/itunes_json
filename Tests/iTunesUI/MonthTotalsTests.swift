//
//  MonthTotalsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

/// A reader whose month has as many plays as its number, each a minute long.
private actor MonthReader: ArchiveReading {
  var failure: (any Error)?
  private(set) var asked: [Int?] = []

  func fail(_ error: (any Error)?) { failure = error }

  func counts() async throws -> ArchiveCounts {
    ArchiveCounts(artists: 0, songs: 0, albums: 0, plays: 0)
  }
  func top(
    _ subject: RankingSubject, by measure: RankingMeasure, in period: PlayPeriod, released: Int?,
    limit: Int
  ) async throws -> [RankedItem] { [] }
  func playYears() async throws -> [Int] { [] }
  func playsPerYear() async throws -> [YearPlays] { [] }
  func plays(in year: Int, month: Int?) async throws -> PeriodPlays {
    if let failure { throw failure }
    asked.append(month)
    let plays = month ?? 78
    return PeriodPlays(year: year, month: month, plays: plays, playTime: plays * 60_000)
  }
}

private struct ReadFailure: Error {}

private let locale = Locale(identifier: "en_US")

@MainActor
struct MonthTotalsModelTests {
  @Test func aYearHasItsTotalAndTwelveMonths() async throws {
    let reader = MonthReader()
    let model = MonthTotalsModel(reader: reader)
    await model.load(year: 2026)
    let totals = try #require(model.totals)
    #expect(totals.year == PeriodPlays(year: 2026, plays: 78, playTime: 78 * 60_000))
    #expect(totals.months.map(\.month) == Array(1...12))
    #expect(totals.months[2].plays == 3)
    #expect(await reader.asked == [nil] + (1...12).map { $0 })
  }

  @Test func noYearHasNoTotals() async {
    let model = MonthTotalsModel(reader: MonthReader())
    await model.load(year: 2026)
    await model.load(year: 0)
    #expect(model.totals == nil)
  }

  @Test func aFailureIsSaid() async {
    let reader = MonthReader()
    await reader.fail(ReadFailure())
    let model = MonthTotalsModel(reader: reader)
    await model.load(year: 2026)
    #expect(model.totals == nil)
    #expect(model.failure != nil)
  }
}

struct MonthTotalsTests {
  private let totals = MonthTotals(
    year: PeriodPlays(year: 2016, plays: 1_204, playTime: 3_720_000),
    months: (1...12).map {
      PeriodPlays(
        year: 2016, month: $0, plays: $0 == 2 ? 1 : 0, playTime: $0 == 2 ? 240_000 : 0)
    })

  @Test func theSummaryHasThePlaysAndThePlayTime() {
    #expect(totals.summary(locale: locale) == "All of 2016: 1,204 plays, 1h 2m")
  }

  @Test func theMarkdownHasATableOfEveryPlay() throws {
    let year = YearMonths(
      year: 2016,
      months: (1...12).map {
        MonthPlays(
          month: $0,
          start: Calendar(identifier: .gregorian).date(from: DateComponents(year: 2016, month: $0))
            ?? .now, plays: 0)
      }, undated: 0)
    let lines = MonthsMarkdown(locale: locale, totals: totals).format(year)
      .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    let heading = try #require(lines.firstIndex(of: "## Every play"))
    #expect(lines[heading + 2] == "All of 2016: 1,204 plays, 1h 2m")
    #expect(lines[heading + 4] == "| Month | Plays | Play Time |")
    #expect(lines[heading + 7] == "| February | 1 | 4m |")
    #expect(lines.last == MonthTotals.note(locale: locale))
    let other = MonthsMarkdown(locale: locale, totals: totals).format(
      YearMonths(year: 2015, months: year.months, undated: 0))
    #expect(!other.contains("Every play"))
  }
}
