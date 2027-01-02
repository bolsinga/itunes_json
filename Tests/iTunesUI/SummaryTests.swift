//
//  SummaryTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

/// A reader of the years 2025 and 2026, with an album and an artist, which keeps the periods of
/// the totals it was asked for.
private actor SummaryReader: ArchiveReading {
  private(set) var asked: [PlayPeriod] = []
  var failure: (any Error)?

  func fail(_ error: (any Error)?) { failure = error }

  func counts() async throws -> ArchiveCounts {
    ArchiveCounts(artists: 0, songs: 0, albums: 0, plays: 0)
  }
  func top(
    _ subject: RankingSubject, by measure: RankingMeasure, in period: PlayPeriod, released: Int?,
    limit: Int
  ) async throws -> [RankedItem] {
    [RankedItem(id: 1, rank: 1, title: "\(subject)", plays: 3, playTime: 180_000)]
  }
  func playYears() async throws -> [Int] { [2025, 2026] }
  func playsPerYear() async throws -> [YearPlays] { [] }
  func totals(in period: PlayPeriod) async throws -> PeriodTotals {
    if let failure { throw failure }
    asked.append(period)
    return PeriodTotals(period: period, plays: 3, playTime: 180_000, artists: 1)
  }
}

private struct ReadFailure: Error {}

private let locale = Locale(identifier: "en_US")

struct SummarySelectionTests {
  @Test func theSelectionIsAllTimeAYearOrAMonth() {
    #expect(SummarySelection().period == .allTime)
    #expect(SummarySelection(year: 2026).period == .year(2026))
    #expect(SummarySelection(year: 2026, month: 3).period == .month(year: 2026, month: 3))
    #expect(SummarySelection(year: 0, month: 3).period == .allTime)
  }

  @Test func storedValuesThatDoNotFitAreReplaced() {
    let years = [2025, 2026]
    #expect(SummarySelection(year: 2019, month: 3).valid(in: years) == SummarySelection())
    #expect(
      SummarySelection(year: 2026, month: 13).valid(in: years) == SummarySelection(year: 2026))
    #expect(SummarySelection(year: 0, month: 3).valid(in: years) == SummarySelection())
    #expect(SummarySelection(top: 7).valid(in: years).top == TopListSelection.defaultLimit)
    let kept = SummarySelection(year: 2026, month: 3, top: 25)
    #expect(kept.valid(in: years) == kept)
  }
}

struct SummaryWordingTests {
  @Test func theMarkdownIsInTheWordsOfTheLocale() {
    let start = "2026-03-02T00:00:00Z".iso8601Date ?? .now
    let summary = ListeningSummary(
      totals: PeriodTotals(
        period: .month(year: 2026, month: 3), plays: 1_207, playTime: 3_960_000, artists: 1),
      playedThroughWindow: .days(DateInterval(start: start, duration: 30 * 86_400)),
      playedThroughAlbums: 1, playedThroughTimes: 2,
      albums: [RankedItem(id: 1, rank: 1, title: "Mix", plays: 3)],
      artists: [], released: [])
    let lines = summary.markdown(SummaryWording(timeZone: .gmt, locale: locale))
      .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# Summary of March 2026")
    #expect(lines[2] == "- 1,207 plays")
    #expect(lines[3] == "- Play time: 1 hr, 6 min")
    #expect(lines[4] == "- 1 artist")
    let days = "Mar 2\u{2009}–\u{2009}31, 2026"
    #expect(lines[5] == "- Albums played: 1 album, 2 times, \(days)")
    #expect(lines[7] == "## Top albums played")
    #expect(lines[9] == "| Rank | Album | Artist | Played |")
    #expect(lines[11] == "| 1 | Mix | Various Artists | 3 |")
    #expect(lines.contains("No plays."))
    #expect(lines.contains("## Top albums from 2026 played"))
    #expect(lines.last == "No albums played.")
  }

  @Test func thePeriodsAreNamed() {
    let wording = SummaryWording(timeZone: .gmt, locale: locale)
    #expect(wording.title(of: .allTime) == "Summary of all time")
    #expect(wording.title(of: .year(2026)) == "Summary of 2026")
    #expect(
      wording.playedThrough(
        albums: 0, times: 0, window: .noDays, period: .month(year: 2010, month: 5))
        == "No plays of May 2010 have times, so the albums played are not known.")
    #expect(
      SummaryWording(timeZone: .gmt, locale: Locale(identifier: "fr_FR")).monthName(3, of: 2026)
        == "mars 2026")
  }

  @Test func aPlayTimeIsInDaysHoursAndMinutes() {
    let wording = SummaryWording(timeZone: .gmt, locale: locale)
    // 800 hours and 9 minutes.
    #expect(wording.duration(milliseconds: 2_880_540_000) == "33 days, 8 hr, 9 min")
    #expect(wording.duration(milliseconds: 11_280_000) == "3 hr, 8 min")
    #expect(wording.duration(milliseconds: 86_400_000) == "1 day")
    #expect(
      wording.playTime(milliseconds: 2_880_540_000) == "Play time: 33 days, 8 hr, 9 min")
    // In the words of the locale, whose spaces may not be plain ones.
    let french = SummaryWording(timeZone: .gmt, locale: Locale(identifier: "fr_FR"))
      .duration(milliseconds: 2_880_540_000)
    #expect(french.contains("j") && french.contains("et") && !french.contains("days"))
  }
}

@MainActor
struct SummaryModelTests {
  @Test func theSummaryIsOfTheValidSelection() async throws {
    let reader = SummaryReader()
    let model = SummaryModel(reader: reader, history: ListeningHistoryStore(reader: reader))
    let valid = await model.load(
      SummarySelection(year: 2019, month: 3), policy: .all(timeZone: .gmt), counts: nil)
    #expect(valid == SummarySelection())
    #expect(model.years == [2025, 2026])
    let summary = try #require(model.summary)
    #expect(summary.period == .allTime && summary.released == nil)
    #expect(summary.artists.map(\.title) == ["artist"])
    // An empty history has too few plays with times to find the albums played through.
    #expect(summary.playedThroughWindow == .noSessions && summary.albums.isEmpty)

    await model.load(
      SummarySelection(year: 2026, month: 3), policy: .all(timeZone: .gmt), counts: nil)
    #expect(model.summary?.period == .month(year: 2026, month: 3))
    #expect(model.summary?.released == [])
    #expect(await reader.asked == [.allTime, .month(year: 2026, month: 3)])
  }

  @Test func aFailureIsSaid() async {
    let reader = SummaryReader()
    await reader.fail(ReadFailure())
    let model = SummaryModel(reader: reader, history: ListeningHistoryStore(reader: reader))
    await model.load(SummarySelection(), policy: .all(timeZone: .gmt), counts: nil)
    #expect(model.summary == nil && model.failure != nil)
  }
}
