//
//  OnThisDateModelTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

@MainActor
struct OnThisDateRowsTests {
  @Test func theSameItemInTwoYearsHasTwoRows() {
    let stereolab = DatePlay(id: 7, title: "Stereolab", plays: 14)
    let first = DatePlays(year: 2024, plays: 14, items: [stereolab], undatedShare: 0)
    let second = DatePlays(
      year: 2023, plays: 3, items: [DatePlay(id: 7, title: "Stereolab", plays: 3)], undatedShare: 0)
    let ids = (OnThisDateContent.rows(of: first) + OnThisDateContent.rows(of: second)).map(\.id)
    #expect(Set(ids).count == 2)
  }

  @Test func aRowHasTheRankOfItsPlaceInTheYear() {
    let year = DatePlays(
      year: 2023, plays: 3,
      items: [
        DatePlay(id: 1, title: "A", plays: 2), DatePlay(id: 2, title: "B", plays: 1),
        DatePlay(id: 3, title: "C", plays: 1),
      ], undatedShare: 0)
    #expect(OnThisDateContent.rows(of: year).map(\.rank) == [1, 2, 3])
    #expect(OnThisDateContent.rows(of: year).map(\.item.title) == ["A", "B", "C"])
  }

  @Test func aMonthIsNamedInTheLanguageOfThePerson() {
    #expect(
      OnThisDateContent.monthName(12, timeZone: .gmt, locale: Locale(identifier: "en_US"))
        == "December")
    #expect(
      OnThisDateContent.monthName(12, timeZone: .gmt, locale: Locale(identifier: "fr_FR"))
        == "décembre")
  }
}

struct OnThisDateTests {
  private let now = Date(timeIntervalSince1970: 1_796_731_200)  // 2026-12-08 12:00 UTC

  @Test func aMonthAndDayThatAreOneAreKept() {
    let date = OnThisDate(month: 3, day: 14, in: .gmt, now: now)
    #expect(date == OnThisDate(month: 3, day: 14, in: .gmt, now: now))
    #expect(date.month == 3 && date.day == 14)
  }

  @Test func noMonthOrDayIsToday() {
    let date = OnThisDate(month: 0, day: 0, in: .gmt, now: now)
    #expect(date.month == 12 && date.day == 8)
  }

  @Test func aDayPastTheEndOfTheMonthIsTheLastDay() {
    #expect(OnThisDate(month: 4, day: 31, in: .gmt, now: now).day == 30)
    #expect(OnThisDate(month: 2, day: 30, in: .gmt, now: now).day == 29)
    #expect(OnThisDate(month: 2, day: 29, in: .gmt, now: now).day == 29)
  }

  @Test func todayIsInTheZoneOfThePolicy() throws {
    // 2026-12-08 12:00 UTC is already December 9 in Tokyo.
    let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
    #expect(OnThisDate(month: 0, day: 0, in: tokyo, now: now).day == 8)
    let late = Date(timeIntervalSince1970: 1_796_731_200 + 12 * 3600)
    #expect(OnThisDate(month: 0, day: 0, in: tokyo, now: late).day == 9)
  }
}

@MainActor
struct OnThisDateModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2020)

  private func history(_ policy: ListeningPolicy, _ rows: [(String, Int)]) throws
    -> ListeningHistory
  {
    var builder = ListeningHistory.Builder(
      policy: policy,
      songs: [ListeningHistory.Song(id: "1", name: "S", duration: 1000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)],
      artists: ["Artist"], snapshotDates: [nil])
    for (time, plays) in rows {
      builder.append(date: try #require(time.iso8601Date), song: 0, plays: plays, snapshot: 0)
    }
    return builder.finish()
  }

  private let rows = [
    ("2023-12-06T10:00:00Z", 1), ("2023-12-06T11:00:00Z", 1), ("2025-12-06T10:00:00Z", 1),
  ]

  private func reader() async throws -> StubReader {
    let reader = StubReader()
    await reader.set(try history(first, rows), for: first)
    return reader
  }

  @Test func showsWhatWasPlayedOnTheDate() async throws {
    let model = OnThisDateModel(store: ListeningHistoryStore(reader: try await reader()))
    await model.load(policy: first, counts: nil, month: 12, day: 6, subject: .artist)
    #expect(model.years.map(\.year) == [2023, 2024, 2025])
    #expect(model.years.map(\.plays) == [2, 0, 1])
    #expect(model.failure == nil)
  }

  @Test func noPlaysShowNothing() async throws {
    let model = OnThisDateModel(store: ListeningHistoryStore(reader: StubReader()))
    await model.load(policy: first, counts: nil, month: 12, day: 6, subject: .artist)
    #expect(model.years.isEmpty && model.failure == nil)
  }

  @Test func anotherDateIsWorkedOutFromTheHistoryThatIsThere() async throws {
    let reader = try await reader()
    let model = OnThisDateModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, month: 12, day: 6, subject: .artist)
    await model.load(policy: first, counts: nil, month: 12, day: 7, subject: .song)
    #expect(model.years.map(\.plays) == [0, 0, 0])
    #expect(await reader.asked == [first])
    await model.load(policy: second, counts: nil, month: 12, day: 6, subject: .artist)
    #expect(await reader.asked == [first, second])
  }

  @Test func whatWasPlayedUnderAnotherPolicyIsNotShownWhileItIsRead() async throws {
    let reader = try await reader()
    let model = OnThisDateModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, month: 12, day: 6, subject: .artist)
    let gate = Gate()
    await reader.hold(second, at: gate)
    let load = Task {
      await model.load(policy: second, counts: nil, month: 12, day: 6, subject: .artist)
    }
    await gate.waitForArrival()
    #expect(model.years.isEmpty)
    await gate.open()
    await load.value
  }

  @Test func aLoadThatIsNotTheLastDoesNotShowItsResult() async throws {
    let reader = try await reader()
    await reader.set(try history(second, [("2021-12-06T10:00:00Z", 1)]), for: second)
    let gate = Gate()
    await reader.hold(first, at: gate)
    let model = OnThisDateModel(store: ListeningHistoryStore(reader: reader))
    let stale = Task {
      await model.load(policy: first, counts: nil, month: 12, day: 6, subject: .artist)
    }
    await gate.waitForArrival()
    await model.load(policy: second, counts: nil, month: 12, day: 6, subject: .artist)
    #expect(model.years.map(\.year) == [2021])
    await gate.open()
    await stale.value
    #expect(model.years.map(\.year) == [2021])
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = OnThisDateModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, month: 12, day: 6, subject: .artist)
    #expect(model.failure != nil && model.years.isEmpty)
  }
}

struct DatesMarkdownTests {
  @Test func eachYearIsATableNewestFirst() {
    let years = [
      DatePlays(year: 2023, plays: 0, items: [], undatedShare: 0),
      DatePlays(
        year: 2024, plays: 5,
        items: [
          DatePlay(id: 1, title: "Song", artist: "Artist", album: "Album", plays: 3),
          DatePlay(id: 2, title: "Band", plays: 2),
        ], undatedShare: 0.1),
    ]
    let markdown = DatesMarkdown(
      title: "On this date, December 6", locale: Locale(identifier: "en_US")
    )
    .format(years)
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# On this date, December 6")
    #expect(lines[2] == "## 2024")
    #expect(lines[4] == "| # | Name | Plays |")
    #expect(lines[6] == "| 1 | Song (Artist — Album) | 3 |")
    #expect(lines[7] == "| 2 | Band | 2 |")
    #expect(lines[9] == "## 2023")
    #expect(lines[11] == "No plays.")
  }

  @Test func noYearsIsOnlyTheHeading() {
    #expect(DatesMarkdown(title: "T").format([]) == "# T")
  }
}
