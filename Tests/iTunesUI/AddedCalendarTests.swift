//
//  AddedCalendarTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

/// The calendar of the Added report (RFC 0008, Step 7): its model, its words and its Markdown.
@MainActor
struct AddedCalendarTests {
  private let policy = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let now = Date(timeIntervalSince1970: 1_800_000_000)
  private let counts = ArchiveCounts(artists: 1, songs: 1, albums: 1, plays: 1)
  private let english = Locale(identifier: "en_US")

  private func additions(_ dates: [String]) throws -> ListeningHistory {
    var builder = ListeningHistory.Builder(
      additionsIn: .gmt,
      songs: [ListeningHistory.Song(id: "1", name: "S", duration: 1000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)], artists: ["X"])
    for date in dates {
      builder.appendAddition(date: try #require(date.iso8601Date), song: 0)
    }
    return builder.finish()
  }

  /// The days of 2004 in UTC: 3,700 songs on January 4, in bulk, 12 songs and 2 albums on January
  /// 5, and none on the others.
  private func calendar(partialDay: Int? = nil) -> AddedCalendar {
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = .gmt
    let start = gregorian.date(from: DateComponents(year: 2004, month: 1, day: 1)) ?? .now
    let days = (0..<366).map { index in
      let date = gregorian.date(byAdding: .day, value: index, to: start) ?? start
      return switch index {
      case 3: AddedDay(date: date, songs: 3_700, albums: 300, bulk: true)
      case 4: AddedDay(date: date, songs: 12, albums: 2)
      default: AddedDay(date: date, songs: 0)
      }
    }
    return AddedCalendar(year: 2004, days: days, partialDay: partialDay)
  }

  // MARK: The model

  @Test func showsTheDaysOfTheYearAskedFor() async throws {
    let reader = StubReader()
    await reader.setAdditions(
      try additions(["2020-01-01T10:00:00Z", "2020-01-01T11:00:00Z", "2022-03-01T00:00:00Z"]))
    let model = AddedCalendarModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil, year: 2020, now: now)
    #expect(model.years == [2020, 2022])
    #expect(model.calendar?.year == 2020 && model.calendar?.days.first?.songs == 2)
    #expect(model.failure == nil)
    // A year with none, such as 0 for the newest, shows the newest.
    await model.load(policy: policy, counts: nil, year: 0, now: now)
    #expect(model.calendar?.year == 2022)
    #expect(await reader.askedAdditions == [.gmt])
  }

  @Test func aCalendarLoadThatIsNotTheLastDoesNotShowItsResult() async throws {
    let reader = StubReader()
    await reader.setAdditions(try additions(["2010-01-01T00:00:00Z"]))
    let gate = Gate()
    await reader.holdAdditions(at: gate)
    let model = AddedCalendarModel(store: ListeningHistoryStore(reader: reader))
    let stale = Task { await model.load(policy: policy, counts: nil, year: 2010, now: now) }
    await gate.waitForArrival()
    #expect(model.calendar == nil)
    await reader.setAdditions(try additions(["2021-01-01T00:00:00Z"]))
    await model.load(policy: policy, counts: counts, year: 2021, now: now)
    #expect(model.calendar?.year == 2021)
    await gate.open()
    await stale.value
    #expect(model.calendar?.year == 2021)
  }

  @Test func aCalendarFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = AddedCalendarModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil, year: 2020, now: now)
    #expect(model.failure != nil && model.calendar == nil)
  }

  // MARK: The words

  @Test func aDayTellsItsSongsAlbumsAndBulkInWords() throws {
    let calendar = calendar()
    let bulk = try #require(calendar.hover(for: 3, timeZone: .gmt, locale: english))
    #expect(bulk.title == "Jan 4")
    #expect(bulk.lines == ["3,700 songs added", "300 albums", "Added in bulk"])
    let day = try #require(calendar.hover(for: 4, timeZone: .gmt, locale: english))
    #expect(day.lines == ["12 songs added", "2 albums"])
    #expect(calendar.hover(for: 0, timeZone: .gmt, locale: english)?.lines == ["Nothing added"])
    #expect(
      calendar.description(of: 3, timeZone: .gmt, locale: english)
        == "Sunday, January 4, 2004: 3,700 songs, 300 albums added in bulk")
    #expect(
      calendar.description(of: 4, timeZone: .gmt, locale: english)
        == "Monday, January 5, 2004: 12 songs, 2 albums added")
    #expect(
      calendar.description(of: 0, timeZone: .gmt, locale: english)
        == "Thursday, January 1, 2004: nothing added")
  }

  @Test func aDayThatHasNotHappenedHasNoTooltip() {
    let calendar = calendar(partialDay: 4)
    #expect(calendar.hover(for: 5, timeZone: .gmt, locale: english) == nil)
    #expect(
      calendar.description(of: 5, timeZone: .gmt, locale: english)
        == "Tuesday, January 6, 2004: not yet")
  }

  @Test func theNotesCountTheSongsAndTheDaysAddedInBulk() {
    #expect(
      calendar(partialDay: 4).notes(timeZone: .gmt, locale: english) == [
        "3,712 songs added on 2 days.",
        "3,700 songs were added in bulk, on 1 day, and the colors leave them out.",
        "Monday, January 5, 2004 is not over.",
      ])
  }

  @Test func theColorOfADayIsNeverClearAndFullForTheBusiest() {
    #expect(AddedCalendarContent.opacity(songs: 1, busiest: 100) > 0.15)
    #expect(AddedCalendarContent.opacity(songs: 100, busiest: 100) == 1)
    // A day added in bulk is more than the busiest, and is not stronger.
    #expect(AddedCalendarContent.opacity(songs: 3_700, busiest: 100) == 1)
  }

  @Test func theCalendarMarkdownHasTheMonthsAndTheDaysAddedInBulk() {
    let markdown = AddedCalendarMarkdown(timeZone: .gmt, locale: english).format(calendar())
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# Songs added by day, 2004")
    #expect(lines[2].hasPrefix("| Month | Days with songs added | Songs | Albums | Busiest day"))
    #expect(lines[4].hasPrefix("| January | 2 of 31 | 3,712 | 302 | Jan 4 (3,700)"))
    #expect(lines[5].hasPrefix("| February | 0 of 29 | 0 | 0 | –"))
    #expect(lines.contains("The days added in bulk:"))
    #expect(lines.contains("- Sunday, January 4, 2004: 3,700 songs"))
    #expect(
      lines.contains(
        "- Added in bulk (100+ songs in a day, and at least 2% of the library then)"))
    #expect(lines.last == "- An album is counted on the day its first song was added.")
    #expect(!markdown.localizedCaseInsensitiveContains("play"))
  }
}
