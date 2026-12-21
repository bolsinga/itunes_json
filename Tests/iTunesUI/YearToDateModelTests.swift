//
//  YearToDateModelTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

@MainActor
struct YearToDateModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2020)
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  private func history(_ policy: ListeningPolicy, _ rows: [String]) throws -> ListeningHistory {
    var builder = ListeningHistory.Builder(
      policy: policy,
      songs: [ListeningHistory.Song(id: "1", name: "S", duration: 1000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)],
      artists: ["Artist"], snapshotDates: [])
    for time in rows {
      builder.append(date: try #require(time.iso8601Date), song: 0, plays: 1, snapshot: 0)
    }
    return builder.finish()
  }

  private let rows = ["2024-03-10T10:00:00Z", "2025-02-10T10:00:00Z", "2025-03-10T10:00:00Z"]

  private func reader() async throws -> StubReader {
    let reader = StubReader()
    await reader.set(try history(first, rows), for: first)
    return reader
  }

  private func model(_ reader: StubReader) -> YearToDateModel {
    YearToDateModel(store: ListeningHistoryStore(reader: reader))
  }

  @Test func showsTheWindowsThroughTheDay() async throws {
    let model = model(try await reader())
    await model.load(
      policy: first, counts: nil, through: MonthDay(month: 3, day: 10), now: now)
    let result = try #require(model.result)
    #expect(result.years.map(\.year) == [2024, 2025])
    #expect(result.years.map(\.plays) == [1, 2])
    #expect(model.failure == nil)
  }

  @Test func noPlaysShowNoYears() async throws {
    let model = model(StubReader())
    await model.load(policy: first, counts: nil, through: nil, now: now)
    #expect(model.result?.years.isEmpty == true && model.failure == nil)
  }

  @Test func noDayIsYesterday() async throws {
    let model = model(try await reader())
    // now is 2027-01-15 08:00 UTC.
    await model.load(policy: first, counts: nil, through: nil, now: now)
    #expect(model.result?.through == MonthDay(month: 1, day: 14))
  }

  @Test func theHistoryIsReadOnceForAnotherDay() async throws {
    let reader = try await reader()
    let model = model(reader)
    await model.load(policy: first, counts: nil, through: MonthDay(month: 3, day: 10), now: now)
    await model.load(policy: first, counts: nil, through: MonthDay(month: 2, day: 20), now: now)
    #expect(model.result?.years.map(\.plays) == [0, 1])
    #expect(await reader.asked == [first])
  }

  @Test func theWindowsOfAnotherPolicyAreNotShownWhileItIsRead() async throws {
    let reader = try await reader()
    let model = model(reader)
    await model.load(policy: first, counts: nil, through: nil, now: now)
    let gate = Gate()
    await reader.hold(second, at: gate)
    let load = Task { await model.load(policy: second, counts: nil, through: nil, now: now) }
    await gate.waitForArrival()
    #expect(model.result == nil)
    await gate.open()
    _ = await load.value
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = model(reader)
    await model.load(policy: first, counts: nil, through: nil, now: now)
    #expect(model.failure != nil && model.result == nil)
  }
}

struct YearsToDateNotesTests {
  private let en = Locale(identifier: "en_US")

  private func result(_ years: [YearToDate]) -> YearsToDate {
    YearsToDate(
      through: MonthDay(month: 12, day: 6), years: years)
  }

  @Test func theNewestCompleteYearSaysItsPlaceAmongTheYears() {
    let notes = result([
      YearToDate(year: 2023, plays: 1_600, undatedShare: 0, complete: true),
      YearToDate(year: 2024, plays: 900, undatedShare: 0, complete: true),
      YearToDate(year: 2025, plays: 1_200, undatedShare: 0, complete: true),
    ]).notes(locale: en)
    #expect(notes[0] == "Plays that have a time, from January 1 through December 6 of each year.")
    #expect(notes[1] == "February 29 adds a day to 2024.")
    #expect(
      notes[2]
        == "2025 is place 2 of 3 years by plays through December 6 (1,200 plays). The most is 2023 with 1,600."
    )
    #expect(notes.count == 3)
  }

  @Test func aWindowBeforeFebruary29HasNoNoteAboutIt() {
    let before = YearsToDate(
      through: MonthDay(month: 2, day: 28),
      years: [YearToDate(year: 2024, plays: 5, undatedShare: 0, complete: true)])
    #expect(before.notes(locale: en).count == 1)
    let through = YearsToDate(
      through: MonthDay(month: 2, day: 29),
      years: [
        YearToDate(year: 2020, plays: 5, undatedShare: 0, complete: true),
        YearToDate(year: 2024, plays: 5, undatedShare: 0, complete: true),
      ])
    #expect(
      through.notes(locale: en)[1]
        == "February 29 adds a day to 2020 and 2024.")
  }

  @Test func theNewestCompleteYearCanHaveTheMost() {
    let notes = result([
      YearToDate(year: 2024, plays: 900, undatedShare: 0, complete: true),
      YearToDate(year: 2025, plays: 1_200, undatedShare: 0, complete: true),
    ]).notes(locale: en)
    #expect(notes.last == "2025 has the most plays of 2 years through December 6: 1,200.")
  }

  @Test func equalPlaysPlaceTheEarlierYearFirst() {
    let one = result([
      YearToDate(year: 2024, plays: 5, undatedShare: 0, complete: true),
      YearToDate(year: 2025, plays: 5, undatedShare: 0, complete: true),
    ])
    #expect(one.newestCompletePlace?.place == 2)
    #expect(one.newestCompletePlace?.most.year == 2024)
  }

  @Test func aYearThatIsNotThroughTheDayYetIsNamedAndIsNotPlaced() {
    let notes = result([
      YearToDate(year: 2024, plays: 900, undatedShare: 0, complete: true),
      YearToDate(year: 2025, plays: 1_200, undatedShare: 0, complete: true),
      YearToDate(year: 2026, plays: 50, undatedShare: 0, complete: false),
    ]).notes(locale: en)
    #expect(notes.contains { $0.hasPrefix("2025 has the most plays of 2 years") })
    #expect(notes.last == "2026 is not through December 6 yet, so it has the plays so far.")
    #expect(!notes.joined().contains("snapshot"))
  }

  @Test func yearsWithManyPlaysWithNoTimeAreNamed() {
    let notes = result([
      YearToDate(year: 2018, plays: 10, undatedShare: 0.14, complete: true),
      YearToDate(year: 2019, plays: 10, undatedShare: 0.049, complete: true),
      YearToDate(year: 2020, plays: 10, undatedShare: 0.05, complete: true),
    ]).notes(locale: en)
    #expect(
      notes.dropLast().last?.hasPrefix("In 2018 and 2020, 5% or more of the plays have no time")
        == true)
    #expect(
      notes.last
        == "When a song is played more than once between two snapshots, Music keeps the time of only the last play."
    )
  }

  @Test func oneCompleteYearHasNoPlace() {
    let one = result([YearToDate(year: 2025, plays: 5, undatedShare: 0, complete: true)])
    #expect(one.newestCompletePlace == nil)
    #expect(one.notes(locale: en).count == 1)
  }
}

@MainActor
struct YearToDateTooltipTests {
  private let result = YearsToDate(
    through: MonthDay(month: 12, day: 6),
    years: [
      YearToDate(year: 2025, plays: 1_200, undatedShare: 0, complete: true),
      YearToDate(year: 2026, plays: 50, undatedShare: 0, complete: false),
    ])

  @Test func aYearSaysItsPlaysThroughTheDay() {
    let tooltip = YearToDateContent.tooltip(
      for: "2025", in: result, locale: Locale(identifier: "en_US"))
    #expect(
      tooltip == ChartTooltipContent(title: "2025", lines: ["1,200 plays through December 6"]))
  }

  @Test func aYearThatIsNotThroughTheDayYetSaysSoFar() {
    let tooltip = YearToDateContent.tooltip(
      for: "2026", in: result, locale: Locale(identifier: "en_US"))
    #expect(tooltip?.lines == ["50 plays through December 6", "so far"])
    #expect(YearToDateContent.tooltip(for: "1999", in: result) == nil)
  }
}

struct YearsToDateMarkdownTests {
  @Test func theNewestYearIsFirstAndEachRowSaysIfItIsCompleteOrSoFar() {
    let result = YearsToDate(
      through: MonthDay(month: 3, day: 14),
      years: [
        YearToDate(year: 2024, plays: 1_200, undatedShare: 0.08, complete: true),
        YearToDate(year: 2025, plays: 40, undatedShare: 0, complete: false),
      ])
    let lines = YearsToDateMarkdown(locale: Locale(identifier: "en_US")).format(result)
      .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# Plays from January 1 through March 14, by year")
    #expect(lines[2] == "| Year | Plays | Plays with no time | Status |")
    #expect(lines[4] == "| 2025 | 40 | 0% | so far |")
    #expect(lines[5] == "| 2024 | 1,200 | 8% | complete |")
    #expect(lines.contains { $0.hasPrefix("- 2025 is not through March 14 yet") })
  }

  @Test func noYearsIsOnlyTheHeading() {
    let empty = YearsToDate(through: MonthDay(month: 1, day: 2), years: [])
    #expect(
      YearsToDateMarkdown(locale: Locale(identifier: "en_US")).format(empty)
        == "# Plays from January 1 through January 2, by year")
  }
}
