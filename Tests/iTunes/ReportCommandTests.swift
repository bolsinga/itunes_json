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

  @Test func theAlbumsPlayedThroughAreOfTheDaysWithTimes() async throws {
    let start = "2026-03-02T00:00:00Z".iso8601Date ?? .now
    let order = AlbumOrder(
      window: DateInterval(start: start, duration: 40 * 86_400), split: true,
      playThroughs: [
        AlbumPlayThrough(album: 0, title: "First", artist: "X", start: start, year: 2026),
        AlbumPlayThrough(
          album: 0, title: "First", artist: "X", start: start + 86_400, year: 2026),
        AlbumPlayThrough(
          album: 1, title: "Mix", artist: nil, start: start + 35 * 86_400, year: 2025),
        AlbumPlayThrough(album: 2, title: "Old", artist: "Y", start: start + 2 * 86_400),
      ])
    let reader = RankingReader()
    let march = try await ListeningSummary.read(
      from: reader, period: .month(year: 2026, month: 3), top: 10, order: order, timeZone: .gmt)
    #expect(march.playedThroughAlbums == 2 && march.playedThroughTimes == 3)
    #expect(march.albums.map(\.title) == ["First", "Old"] && march.albums.map(\.plays) == [2, 1])
    // Only the albums whose songs are from the year of the period.
    #expect(march.released?.map(\.title) == ["First"])
    #expect(march.artists.map(\.title) == ["artist"])
    guard case .days(let days) = march.playedThroughWindow else {
      Issue.record("March has plays with times")
      return
    }
    #expect(days.daysText(timeZone: .gmt, locale: locale) == "Mar 2, 2026 to Mar 31, 2026")
    let all = try await ListeningSummary.read(
      from: reader, period: .allTime, top: 10, order: order, timeZone: .gmt)
    #expect(all.playedThroughAlbums == 3 && all.playedThroughTimes == 4)
    #expect(all.released == nil)
    let january = try await ListeningSummary.read(
      from: reader, period: .month(year: 2026, month: 1), top: 10, order: order, timeZone: .gmt)
    #expect(january.playedThroughWindow == .noDays && january.playedThroughAlbums == 0)
    #expect(january.albums.isEmpty && january.released == [])
    let unsplit = try await ListeningSummary.read(
      from: reader, period: .allTime, top: 10, order: AlbumOrder(window: order.window),
      timeZone: .gmt)
    #expect(unsplit.playedThroughWindow == .noSessions)
  }

  @Test func theReportHasTheTotalsAndTheTables() throws {
    let days = DateInterval(
      start: "2026-03-02T00:00:00Z".iso8601Date ?? .now, duration: 30 * 86_400)
    let album = RankedItem(id: 1, rank: 1, title: "We | They", artist: "A", plays: 1_204)
    let mix = RankedItem(id: 2, rank: 2, title: "Mix", artist: nil, plays: 3)
    let artist = RankedItem(id: 1, rank: 1, title: "A", plays: 1_204, playTime: 3_720_000)
    let summary = ListeningSummary(
      totals: PeriodTotals(
        period: .month(year: 2026, month: 3), plays: 1_207, playTime: 3_960_000, artists: 2),
      playedThroughWindow: .days(days), playedThroughAlbums: 1, playedThroughTimes: 2,
      albums: [album, mix], artists: [artist], released: [])
    let lines = summary.markdown(EnglishSummaryWording(timeZone: .gmt, locale: locale))
      .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(
      lines == [
        "# Listening report, March 2026", "",
        "- Plays: 1,207",
        "- Play time: 1h 6m",
        "- Artists: 2",
        "- Albums played: 1 album(s), 2 time(s), Mar 2, 2026 to Mar 31, 2026.",
        "", "## Top albums played", "",
        "| Rank | Album | Artist | Played |",
        "|---:|---|---|---:|",
        "| 1 | We \\| They | A | 1,204 |",
        "| 2 | Mix | Various Artists | 3 |",
        "", "## Top artists", "",
        "| Rank | Artist | Plays | Play Time |",
        "|---:|---|---:|---:|",
        "| 1 | A | 1,204 | 1h 2m |",
        "", "## Top albums from 2026 played", "",
        "No albums played.",
      ])
  }

  @Test func allTimeHasNoAlbumsOfAYear() {
    let summary = ListeningSummary(
      totals: PeriodTotals(period: .allTime, plays: 0, playTime: 0, artists: 0),
      playedThroughWindow: .noSessions, albums: [], artists: [], released: nil)
    let markdown = summary.markdown(EnglishSummaryWording(timeZone: .gmt, locale: locale))
    #expect(markdown.hasPrefix("# Listening report, all time"))
    #expect(!markdown.contains("from 2"))
    #expect(markdown.contains("- Albums played: not known"))
  }
}

/// A reader with one album and one artist.
private actor RankingReader: ArchiveReading {
  func counts() async throws -> ArchiveCounts {
    ArchiveCounts(artists: 0, songs: 0, albums: 0, plays: 0)
  }
  func top(
    _ subject: RankingSubject, by measure: RankingMeasure, in period: PlayPeriod, released: Int?,
    limit: Int
  ) async throws -> [RankedItem] {
    released == nil ? [RankedItem(id: 1, rank: 1, title: "\(subject)", plays: 3)] : []
  }
  func playYears() async throws -> [Int] { [2026] }
  func playsPerYear() async throws -> [YearPlays] { [] }
}
