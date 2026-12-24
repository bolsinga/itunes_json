//
//  YearCalendarTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

private let en = Locale(identifier: "en_US")

/// The days of a year in UTC, each with the plays that a function gives.
private func calendar(
  year: Int = 2025, undated: Int = 0, partialDay: Int? = nil, _ plays: (Int) -> Int = { _ in 0 }
) -> YearCalendar {
  var gregorian = Calendar(identifier: .gregorian)
  gregorian.timeZone = .gmt
  let start = gregorian.date(from: DateComponents(year: year, month: 1, day: 1)) ?? .now
  let end = gregorian.date(from: DateComponents(year: year + 1, month: 1, day: 1)) ?? .now
  let count = gregorian.dateComponents([.day], from: start, to: end).day ?? 365
  let days = (0..<count).map { index in
    CalendarDay(
      date: gregorian.date(byAdding: .day, value: index, to: start) ?? start, plays: plays(index))
  }
  return YearCalendar(year: year, days: days, undated: undated, partialDay: partialDay)
}

@MainActor
struct YearCalendarLayoutTests {
  @Test func weeksAreColumnsOfSevenDaysThatStartOnTheFirstWeekday() {
    // January 1, 2025 is a Wednesday. With Sunday first it is the fourth day of the first week.
    let weeks = CalendarLayout.weeks(
      of: calendar().days.map(\.date), firstWeekday: 1, timeZone: .gmt)
    #expect(weeks.count == 53)
    #expect(weeks[0].map { $0 == nil } == [true, true, true, false, false, false, false])
    #expect(weeks[0][3] == 0)
    // December 31, 2025 is a Wednesday, so the last week has four days.
    #expect(weeks[52].compactMap { $0 }.count == 4)
    #expect(weeks.flatMap { $0 }.compactMap { $0 }.count == 365)
    // With Monday first, January 1 is the third day.
    let monday = CalendarLayout.weeks(
      of: calendar().days.map(\.date), firstWeekday: 2, timeZone: .gmt)
    #expect(monday[0][2] == 0)
  }

  @Test func aLeapYearHas366DaysInItsWeeks() {
    let weeks = CalendarLayout.weeks(
      of: calendar(year: 2024).days.map(\.date), firstWeekday: 1, timeZone: .gmt)
    #expect(weeks.flatMap { $0 }.compactMap { $0 }.count == 366)
  }

  @Test func aMonthIsNamedOverTheWeekThatHasItsFirstDay() {
    let year = calendar()
    let weeks = CalendarLayout.weeks(of: year.days.map(\.date), firstWeekday: 1, timeZone: .gmt)
    let labels = CalendarLayout.monthLabels(
      of: weeks, in: year.days.map(\.date), timeZone: .gmt, locale: en)
    #expect(labels[0] == "Jan")
    #expect(
      labels.compactMap { $0 } == [
        "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
      ])
    // February 1, 2025 is a Saturday, in the fifth week.
    #expect(labels[4] == "Feb")
  }

  @Test func everyOtherWeekdayIsLabelledInTheOrderOfTheRows() {
    let sunday = CalendarLayout.weekdayLabels(firstWeekday: 1, locale: en)
    #expect(sunday == [nil, "Mon", nil, "Wed", nil, "Fri", nil])
    let monday = CalendarLayout.weekdayLabels(firstWeekday: 2, locale: en)
    #expect(monday == [nil, "Tue", nil, "Thu", nil, "Sat", nil])
  }
}

struct YearCalendarNotesTests {
  // Index 323 is November 20, 2025, which is a Thursday.
  @Test func theTooltipOfADayHasItsDateAsMonthAndDay() {
    let year = calendar(partialDay: 325) { index in index == 323 ? 42 : 0 }
    func hover(_ index: Int) -> ChartTooltipContent? {
      year.hover(for: index, timeZone: .gmt, locale: en)
    }
    #expect(hover(323) == ChartTooltipContent(title: "11/20", lines: ["42 plays"]))
    #expect(hover(324) == ChartTooltipContent(title: "11/21", lines: ["No plays"]))
    // The day that is not over says so, and the days after it have no tooltip.
    #expect(hover(325) == ChartTooltipContent(title: "11/22", lines: ["No plays, so far"]))
    #expect(hover(326) == nil)
    #expect(hover(-1) == nil && hover(365) == nil)
  }

  @Test func aDayIsDescribedInWordsForVoiceOver() {
    let year = calendar(partialDay: 325) { index in index == 323 ? 42 : 0 }
    func words(_ index: Int) -> String { year.description(of: index, timeZone: .gmt, locale: en) }
    #expect(words(323) == "Thursday, November 20, 2025: 42 plays")
    #expect(words(324) == "Friday, November 21, 2025: no plays")
    #expect(words(325) == "Saturday, November 22, 2025: no plays, so far")
    #expect(words(326) == "Sunday, November 23, 2025: not yet")
  }

  @Test func theNotesSayHowManyPlaysAndDaysAndWhereTheOthersAre() {
    let year = calendar(undated: 25) { index in index < 100 ? 2 : (index < 200 ? 1 : 0) }
    let notes = year.notes(timeZone: .gmt, locale: en)
    #expect(
      notes == [
        "300 plays on 200 days. 25 more (8%) have no time and are in no day.",
        "When a song is played more than once between two snapshots, Music keeps the time of only the last play.",
      ])
  }

  @Test func theEstimateIsInTheColorTheWordsAndTheNotes() {
    var year = calendar(undated: 5) { index in index == 2 ? 3 : 0 }
    year.isEstimated = true
    year.days[1].estimatedPlays = 0.4
    year.days[2].estimatedPlays = 1.25
    #expect(year.daysWithPlays == 2 && abs(year.busiestDay - 4.25) < 1e-9)
    #expect(year.busiestPlays == 4)
    #expect(
      year.description(of: 1, timeZone: .gmt, locale: en)
        == "Thursday, January 2, 2025: 0 dated + 0.4 estimated")
    #expect(
      year.hover(for: 2, timeZone: .gmt, locale: en)?.lines == ["3 dated + 1.2 estimated"])
    let notes = year.notes(timeZone: .gmt, locale: en)
    #expect(notes.count == 3)
    #expect(notes[0] == "3 plays that have a time and an estimate of 2 more, on 2 days.")
    #expect(notes[2] == "5 more (52%) are in no day, since their snapshots are farther apart.")
  }

  @Test func theDayThatIsNotOverIsSaid() {
    let year = calendar(partialDay: 68)
    #expect(year.notes(timeZone: .gmt, locale: en).last == "Monday, March 10, 2025 is not over.")
  }
}

struct YearCalendarMarkdownTests {
  @Test func eachMonthIsARowAndTheBusiestDaysAreListed() {
    let year = calendar(undated: 3) { index in
      switch index {
      case 5: 7  // January 6
      case 6: 2  // January 7
      case 40: 30  // February 10
      default: 0
      }
    }
    let lines = YearCalendarMarkdown(timeZone: .gmt, locale: en).format(year)
      .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# Plays by day, 2025")
    #expect(lines[2] == "| Month | Days with plays | Plays | Busiest day |")
    #expect(lines[4] == "| January | 2 of 31 | 9 | Jan 6 (7) |")
    #expect(lines[5] == "| February | 1 of 28 | 30 | Feb 10 (30) |")
    #expect(lines[6] == "| March | 0 of 31 | 0 | – |")
    #expect(lines.contains("- Monday, February 10, 2025: 30 plays"))
    #expect(lines.contains("- Monday, January 6, 2025: 7 plays"))
    #expect(lines.contains("- 39 plays on 3 days. 3 more (7%) have no time and are in no day."))
    #expect(
      lines.last
        == "- When a song is played more than once between two snapshots, Music keeps the time of only the last play."
    )
  }
}

@MainActor
struct YearCalendarModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2020)
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  private func history(_ policy: ListeningPolicy) throws -> ListeningHistory {
    var builder = ListeningHistory.Builder(
      policy: policy,
      songs: [ListeningHistory.Song(id: "1", name: "S", duration: 1000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)],
      artists: ["Artist"], snapshotDates: ["2026-12-07T00:00:00Z".iso8601Date])
    for time in ["2023-12-06T10:00:00Z", "2025-12-06T10:00:00Z"] {
      builder.append(date: try #require(time.iso8601Date), song: 0, plays: 1, snapshot: 0)
    }
    return builder.finish()
  }

  private func reader() async throws -> StubReader {
    let reader = StubReader()
    await reader.set(try history(first), for: first)
    return reader
  }

  private func model(_ reader: StubReader) -> YearCalendarModel {
    YearCalendarModel(store: ListeningHistoryStore(reader: reader))
  }

  @Test func showsTheDaysOfTheYear() async throws {
    let model = model(try await reader())
    await model.load(policy: first, counts: nil, year: 2023, now: now)
    let calendar = try #require(model.calendar)
    #expect(calendar.year == 2023 && calendar.days.count == 365 && model.years == [2023, 2025])
    #expect(calendar.datedPlays == 1 && model.failure == nil)
  }

  @Test func aYearWithNoPlaysShowsTheNewestYearThatHasThem() async throws {
    let model = model(try await reader())
    await model.load(policy: first, counts: nil, year: 2024, now: now)
    #expect(model.calendar?.year == 2025)
  }

  @Test func theHistoryIsReadOnceForAnotherYear() async throws {
    let reader = try await reader()
    let model = model(reader)
    await model.load(policy: first, counts: nil, year: 2023, now: now)
    await model.load(policy: first, counts: nil, year: 2025, now: now)
    #expect(model.calendar?.year == 2025)
    #expect(await reader.asked == [first])
  }

  @Test func noPlaysShowNothing() async throws {
    let model = model(StubReader())
    await model.load(policy: first, counts: nil, year: 2024, now: now)
    #expect(model.calendar == nil && model.years.isEmpty && model.failure == nil)
  }

  @Test func theDaysOfAnotherPolicyAreNotShownWhileItIsRead() async throws {
    let reader = try await reader()
    let model = model(reader)
    await model.load(policy: first, counts: nil, year: 2023, now: now)
    let gate = Gate()
    await reader.hold(second, at: gate)
    let load = Task { await model.load(policy: second, counts: nil, year: 2023, now: now) }
    await gate.waitForArrival()
    #expect(model.calendar == nil && model.years.isEmpty)
    await gate.open()
    _ = await load.value
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = model(reader)
    await model.load(policy: first, counts: nil, year: 2024, now: now)
    #expect(model.failure != nil && model.calendar == nil)
  }
}
