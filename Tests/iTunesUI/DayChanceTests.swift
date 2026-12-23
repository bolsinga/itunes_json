//
//  DayChanceTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

/// The Chance report (RFC 0008, Step 4): its model, its words and its Markdown.
@MainActor
struct DayChanceTests {
  private let policy = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let english = Locale(identifier: "en_US")
  private let now = "2030-01-01T00:00:00Z".iso8601Date ?? .now

  /// Daily snapshots from January 1, 2022 for 60 days, after one a month before whose
  /// gap hides plays, and artist 0 played on every third day of them.
  private func plays() throws -> ListeningHistory {
    let snapshots =
      [try #require("2021-12-01T12:00:00Z".iso8601Date)]
      + (0..<60).map { Date(timeIntervalSince1970: 1_640_995_200 + Double($0) * 86_400) }
    var builder = ListeningHistory.Builder(
      policy: policy,
      songs: [ListeningHistory.Song(id: "1", name: "S", duration: 1000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)], artists: ["X"],
      snapshotDates: snapshots)
    // The month's gap hides plays: the play in it was one of 3, so the days start after it.
    builder.append(
      date: try #require("2021-12-15T12:00:00Z".iso8601Date), song: 0, plays: 3, snapshot: 1)
    for day in stride(from: 1, to: 60, by: 3) {
      builder.append(
        date: Date(timeIntervalSince1970: 1_640_995_200 + Double(day) * 86_400 + 3_600), song: 0,
        plays: 1, snapshot: day)
    }
    return builder.finish()
  }

  private let chances = DayChances(
    subject: .artist,
    window: DateInterval(
      start: "2026-01-01T00:00:00Z".iso8601Date ?? .now,
      end: "2027-01-01T00:00:00Z".iso8601Date ?? .now),
    days: 365, undatedShare: 0.02, level: 0.95,
    items: [
      ItemDayChance(id: 0, title: "Stereolab", days: 91, chance: 0.25, range: 0.2...0.31),
      ItemDayChance(
        id: 1, title: "Kind of Blue", artist: "Miles Davis", days: 200, chance: 0.55,
        range: 0.5...0.6),
    ])

  // MARK: The model

  @Test func showsTheChanceOfEachArtist() async throws {
    let reader = StubReader()
    await reader.set(try plays(), for: policy)
    let model = DayChanceModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil, subject: .artist, days: nil, limit: 10, now: now)
    let chances = try #require(model.chances)
    #expect(chances.days == 59)
    #expect(chances.items.map(\.title) == ["X"])
    #expect(chances.items.map(\.days) == [20])
    #expect(abs((chances.items.first?.chance ?? 0) - 20.0 / 59) < 0.02)
    #expect(model.failure == nil)
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = DayChanceModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil, subject: .artist, days: nil, limit: 10)
    #expect(model.failure != nil && model.chances == nil)
  }

  // MARK: The words

  @Test func theWordsSayTheChanceItsRangeAndItsDays() {
    let item = chances.items[0]
    #expect(DayChanceWording.chance(of: item, locale: english) == "About 1 day in 4")
    #expect(DayChanceWording.chance(of: chances.items[1], locale: english) == "About 55% of days")
    #expect(
      DayChanceWording.range(of: item, level: 0.95, locale: english) == "95% range 20% to 31%")
    #expect(DayChanceWording.days(of: item, in: chances, locale: english) == "On 91 of 365 days")
    #expect(
      DayChanceWording.title(of: chances, timeZone: .gmt, locale: english)
        == "Artists, Jan 1\u{2009}–\u{2009}Dec 31, 2026")
    #expect(
      DayChanceWording.tooFewDays(12, locale: english)
        == "Only 12 days have plays with times, and a chance needs 28 days.")
  }

  @Test func theNotesSayWhichDaysAreCounted() {
    let notes = DayChanceWording.notes(for: chances, locale: english)
    #expect(notes[0].hasPrefix("Only days whose plays have times are counted"))
    #expect(notes[1] == "Each range holds the real chance 95 times in 100.")
    #expect(notes[3] == "Left out: 2% of the plays of these days, which have no time.")
    var none = chances
    none.undatedShare = 0
    #expect(DayChanceWording.notes(for: none, locale: english).count == 3)
  }

  // MARK: The Markdown

  @Test func theMarkdownHasATableOfTheItems() {
    let markdown = DayChanceMarkdown(timeZone: .gmt, locale: english).format(chances)
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# Artists, Jan 1\u{2009}–\u{2009}Dec 31, 2026")
    #expect(lines[2].hasPrefix("| # | Name | Days | Chance | Range"))
    #expect(lines[4].hasPrefix("| 1 | Stereolab | 91 | 25% | 95% range 20% to 31%"))
    #expect(lines[5].hasPrefix("| 2 | Kind of Blue (Miles Davis) | 200 | 55%"))
    #expect(lines.last?.hasPrefix("- ") == true)
  }

  @Test func theMarkdownOfTooFewDaysSaysSo() {
    var few = chances
    few.days = 12
    few.items = []
    #expect(
      DayChanceMarkdown(timeZone: .gmt, locale: english).format(few)
        == "# Artists, Jan 1\u{2009}–\u{2009}Dec 31, 2026\n\nOnly 12 days have plays with times, and a chance needs 28 days."
    )
  }
}
