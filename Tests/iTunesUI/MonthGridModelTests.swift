//
//  MonthGridModelTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

@MainActor
struct MonthGridModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2020)
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  private func history(_ policy: ListeningPolicy, _ rows: [(String, Int)]) throws
    -> ListeningHistory
  {
    var builder = ListeningHistory.Builder(
      policy: policy,
      songs: [
        ListeningHistory.Song(id: "1", name: "S", duration: 1000, artist: 0, album: 0),
        ListeningHistory.Song(id: "2", name: "T", duration: 1000, artist: 1, album: 1),
      ],
      albums: [
        ListeningHistory.Album(name: "A", owner: 0, compilation: false),
        ListeningHistory.Album(name: "B", owner: 1, compilation: false),
      ], artists: ["Artist", "Other"], snapshotDates: [nil])
    for (time, song) in rows {
      builder.append(date: try #require(time.iso8601Date), song: song, plays: 1, snapshot: 0)
    }
    return builder.finish()
  }

  private let rows = [
    ("2023-12-06T10:00:00Z", 0), ("2023-12-06T11:00:00Z", 0), ("2023-12-07T11:00:00Z", 1),
    ("2025-12-06T10:00:00Z", 1),
  ]

  private func reader() async throws -> StubReader {
    let reader = StubReader()
    await reader.set(try history(first, rows), for: first)
    return reader
  }

  private func model(_ reader: StubReader) -> MonthGridModel {
    MonthGridModel(store: ListeningHistoryStore(reader: reader))
  }

  @Test func showsTheYearByMonth() async throws {
    let model = model(try await reader())
    await model.load(
      policy: first, counts: nil, year: 2023, subject: .artist, limit: 5, now: now)
    let grid = try #require(model.grid)
    #expect(grid.year == 2023 && model.years == [2023, 2025])
    #expect(grid.rows.map(\.title) == ["Artist", "Other"])
    #expect(grid.rows[0].months[11] == 2 && grid.rows[1].months[11] == 1)
    #expect(model.failure == nil)
  }

  @Test func aYearWithNoPlaysShowsTheNewestYearThatHasThem() async throws {
    let model = model(try await reader())
    await model.load(
      policy: first, counts: nil, year: 2024, subject: .artist, limit: 5, now: now)
    #expect(model.grid?.year == 2025)
  }

  @Test func theHistoryIsReadOnceForAnotherYearSubjectOrLimit() async throws {
    let reader = try await reader()
    let model = model(reader)
    await model.load(policy: first, counts: nil, year: 2023, subject: .artist, limit: 5, now: now)
    await model.load(policy: first, counts: nil, year: 2025, subject: .album, limit: 1, now: now)
    #expect(model.grid?.year == 2025 && model.grid?.subject == .album)
    #expect(await reader.asked == [first])
  }

  @Test func noPlaysShowNothing() async throws {
    let model = model(StubReader())
    await model.load(policy: first, counts: nil, year: 2024, subject: .artist, limit: 5, now: now)
    #expect(model.grid == nil && model.years.isEmpty && model.failure == nil)
  }

  @Test func theGridOfAnotherPolicyIsNotShownWhileItIsRead() async throws {
    let reader = try await reader()
    let model = model(reader)
    await model.load(policy: first, counts: nil, year: 2023, subject: .artist, limit: 5, now: now)
    let gate = Gate()
    await reader.hold(second, at: gate)
    let load = Task {
      await model.load(
        policy: second, counts: nil, year: 2023, subject: .artist, limit: 5, now: now)
    }
    await gate.waitForArrival()
    #expect(model.grid == nil && model.years.isEmpty)
    await gate.open()
    _ = await load.value
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = model(reader)
    await model.load(policy: first, counts: nil, year: 2024, subject: .artist, limit: 5, now: now)
    #expect(model.failure != nil && model.grid == nil)
  }
}

struct MonthGridContentTests {
  @Test func theBusiestCellIsTheDarkestAndNoPlaysAreNot() {
    #expect(MonthGridContent.shade(plays: 0, busiest: 100) == 0)
    #expect(MonthGridContent.shade(plays: 100, busiest: 100) == 1)
    #expect(MonthGridContent.shade(plays: 25, busiest: 100) == 0.5)
    #expect(MonthGridContent.shade(plays: 5, busiest: 0) == 0)
  }

  @Test func aLimitThatIsNotOfferedIsTheDefault() {
    #expect(MonthGridContent.validLimit(10) == 10)
    #expect(MonthGridContent.validLimit(7) == MonthGridContent.defaultLimit)
  }
}

struct MonthGridMarkdownTests {
  @Test func eachItemIsARowAndTheLastRowHasAllThePlaysOfTheMonth() {
    let grid = MonthGrid(
      year: 2024, subject: .album,
      rows: [
        MonthGridRow(
          id: 1, title: "Record", artist: "Band", totalPlays: 5,
          months: [3, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0])
      ], monthTotals: [4, 1, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0], undated: 2, partialMonth: nil)
    let lines = MonthGridMarkdown(locale: Locale(identifier: "en_US")).format(grid)
      .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# The 1 most played albums of 2024, by month")
    #expect(lines[2].hasPrefix("| Name | Jan | Feb | Mar |"))
    #expect(lines[2].hasSuffix("| Dec | Total |"))
    #expect(lines[4] == "| Record (Band) | 3 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 5 |")
    #expect(lines[5].hasPrefix("| All plays that month | 4 | 1 | 2 |"))
    #expect(lines[5].hasSuffix("| 7 |"))
    #expect(lines.last?.contains("2 more are in no month") == true)
  }

  @Test func noRowsIsOnlyTheHeading() {
    let grid = MonthGrid(
      year: 2024, subject: .artist, rows: [], monthTotals: [], undated: 0, partialMonth: nil)
    #expect(MonthGridMarkdown().format(grid) == "# The 0 most played artists of 2024, by month")
  }
}
