//
//  ReportCommandTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation
import Testing

@testable import iTunes
@testable import iTunesArchive

struct ReportCommandTests {
  private let locale = Locale(identifier: "en_US")

  @Test func reportTakesAYearAMonthAndATop() throws {
    let command = try #require(
      try ReportCommand.parseAsRoot(["--year", "2026", "--month", "3", "--top", "5"])
        as? ReportCommand)
    #expect(command.period == .month(year: 2026, month: 3) && command.top == 5)
    let year = try #require(try ReportCommand.parseAsRoot(["--year", "2026"]) as? ReportCommand)
    #expect(year.period == .year(2026))
    let all = try #require(try ReportCommand.parseAsRoot([]) as? ReportCommand)
    #expect(all.period == .allTime && all.top == 10)
  }

  @Test func aMonthNeedsAYearAndTheTopIsMoreThanZero() {
    #expect(throws: (any Error).self) { try ReportCommand.parseAsRoot(["--month", "3"]) }
    #expect(throws: (any Error).self) {
      try ReportCommand.parseAsRoot(["--year", "2026", "--month", "13"])
    }
    #expect(throws: (any Error).self) { try ReportCommand.parseAsRoot(["--top", "0"]) }
  }

  @Test func thePeriodIsNamedInEnglish() {
    #expect(PlayPeriod.allTime.name == "all time")
    #expect(PlayPeriod.year(2026).name == "2026")
    #expect(PlayPeriod.month(year: 2026, month: 3).name == "March 2026")
  }

  @Test func theAlbumsPlayedThroughAreOfTheDaysWithTimes() throws {
    let start = "2026-03-02T00:00:00Z".iso8601Date ?? .now
    let order = AlbumOrder(
      window: DateInterval(start: start, duration: 40 * 86_400), split: true,
      playThroughs: [
        AlbumPlayThrough(album: 0, title: "First", artist: "X", start: start),
        AlbumPlayThrough(album: 0, title: "First", artist: "X", start: start + 86_400),
        AlbumPlayThrough(album: 1, title: "Mix", artist: nil, start: start + 35 * 86_400),
      ])
    let march = try ListeningReport.PlayedThrough(
      order: order, period: .month(year: 2026, month: 3), timeZone: .gmt)
    guard case .albums(let albums, let times, let days) = march else {
      Issue.record("March has plays with times")
      return
    }
    #expect(albums == 1 && times == 2)
    #expect(days.daysText(timeZone: .gmt, locale: locale) == "Mar 2, 2026 to Mar 31, 2026")
    let all = try ListeningReport.PlayedThrough(order: order, period: .allTime, timeZone: .gmt)
    if case .albums(let albums, let times, _) = all {
      #expect(albums == 2 && times == 3)
    } else {
      Issue.record("All time has plays with times")
    }
    #expect(
      try ListeningReport.PlayedThrough(
        order: order, period: .month(year: 2026, month: 1), timeZone: .gmt) == .noDays)
    #expect(
      try ListeningReport.PlayedThrough(
        order: AlbumOrder(window: order.window), period: .allTime, timeZone: .gmt) == .noSessions)
  }

  @Test func theReportHasTheTotalsAndTheTables() throws {
    let days = DateInterval(
      start: "2026-03-02T00:00:00Z".iso8601Date ?? .now, duration: 30 * 86_400)
    let album = RankedItem(
      id: 1, rank: 1, title: "We | They", artist: "A", plays: 1_204, playTime: 3_720_000)
    let mix = RankedItem(id: 2, rank: 2, title: "Mix", artist: nil, plays: 3, playTime: 240_000)
    let artist = RankedItem(id: 1, rank: 1, title: "A", plays: 1_204, playTime: 3_720_000)
    let report = ListeningReport(
      totals: PeriodTotals(
        period: .month(year: 2026, month: 3), plays: 1_207, playTime: 3_960_000, artists: 2),
      playedThrough: .albums(1, times: 2, days: days), albums: [album, mix], artists: [artist],
      released: [])
    let lines = report.markdown(timeZone: .gmt, locale: locale)
      .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(
      lines == [
        "# Listening report, March 2026", "",
        "- Plays: 1,207",
        "- Play time: 1h 6m",
        "- Artists: 2",
        "- Albums played through in order: 1 album(s), 2 time(s), Mar 2, 2026 to Mar 31, 2026.",
        "", "## Top albums", "",
        "| Rank | Album | Artist | Plays | Play Time |",
        "|---:|---|---|---:|---:|",
        "| 1 | We \\| They | A | 1,204 | 1h 2m |",
        "| 2 | Mix | Various Artists | 3 | 4m |",
        "", "## Top artists", "",
        "| Rank | Artist | Plays | Play Time |",
        "|---:|---|---:|---:|",
        "| 1 | A | 1,204 | 1h 2m |",
        "", "## Top albums from 2026", "",
        "No plays.",
      ])
  }

  @Test func allTimeHasNoAlbumsOfAYear() {
    let report = ListeningReport(
      totals: PeriodTotals(period: .allTime, plays: 0, playTime: 0, artists: 0),
      playedThrough: .noSessions, albums: [], artists: [], released: nil)
    let markdown = report.markdown(timeZone: .gmt, locale: locale)
    #expect(markdown.hasPrefix("# Listening report, all time"))
    #expect(!markdown.contains("from 2"))
    #expect(markdown.contains("- Albums played through in order: not known"))
  }
}
