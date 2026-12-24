//
//  LevelsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

private func monthStart(_ offset: Int) -> Date {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  return calendar.date(from: DateComponents(year: 2020, month: 1 + offset)) ?? .now
}

/// Levels of 320 plays a month from Jan 2020, 640 from Jan 2022 and 300 from Sep 2022, to Dec 2023.
private let sample = ListeningLevels(
  months: (0..<48).map { LevelMonth(start: monthStart($0), plays: 300, measured: $0 > 0) },
  levels: [
    ListeningLevel(start: monthStart(1), end: monthStart(24), months: 23, perMonth: 320.4),
    ListeningLevel(
      start: monthStart(24), end: monthStart(32), months: 8, perMonth: 640, change: 2),
    ListeningLevel(
      start: monthStart(32), end: monthStart(48), months: 16, perMonth: 300, change: 0.47),
  ])

@MainActor
struct LevelsModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  /// A snapshot at the start of each month of 2020 through 2023, and in each month 100 plays, or
  /// 400 from 2022.
  private func history(_ policy: ListeningPolicy) -> ListeningHistory {
    let snapshots = (0...48).map { monthStart($0) }
    var builder = ListeningHistory.Builder(
      policy: policy,
      songs: [ListeningHistory.Song(id: "0", name: "s", duration: 1000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)],
      artists: ["Artist"], snapshotDates: snapshots)
    for offset in 0..<48 {
      // A little noise, so the months are not all one value.
      let plays = (offset < 24 ? 100 : 400) + (offset % 3) * 5
      for play in 0..<plays {
        builder.append(
          date: snapshots[offset].addingTimeInterval(Double(play % 28) * 86_400 + 43_200),
          song: 0, plays: 1, snapshot: offset + 1)
      }
    }
    return builder.finish()
  }

  @Test func showsTheLevelsOfAllTheHistory() async throws {
    // The levels have the estimate, so they read all the history, whatever the start.
    let all = ListeningPolicy.all(timeZone: .gmt)
    let reader = StubReader()
    await reader.set(history(all), for: all)
    let model = LevelsModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    let levels = try #require(model.levels)
    #expect(levels.months.count == 48)
    #expect(levels.changes.map(\.start) == [monthStart(24)])
    #expect(model.failure == nil)
    #expect(await reader.asked == [all])
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = LevelsModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    #expect(model.failure != nil && model.levels == nil)
  }
}

struct LevelsWordingTests {
  private let locale = Locale(identifier: "en_US")

  @Test func aLevelSaysItsMonthsPlaysAndChange() {
    #expect(
      LevelsWording.range(of: sample.levels[1], timeZone: .gmt, locale: locale)
        == "Jan\u{2009}–\u{2009}Aug 2022")
    #expect(
      LevelsWording.range(of: sample.levels[0], timeZone: .gmt, locale: locale)
        == "Feb 2020\u{2009}–\u{2009}Dec 2021")
    #expect(LevelsWording.perMonth(sample.levels[0], locale: locale) == "About 320 plays a month")
    #expect(LevelsWording.change(of: sample.levels[0], locale: locale) == nil)
    #expect(
      LevelsWording.change(of: sample.levels[1], locale: locale)
        == "Up 100% from the level before")
    #expect(
      LevelsWording.change(of: sample.levels[2], locale: locale)
        == "Down 53% from the level before")
    #expect(
      LevelsWording.accessibilityValue(of: sample.levels[2], timeZone: .gmt, locale: locale)
        == "Sep 2022\u{2009}–\u{2009}Dec 2023: About 300 plays a month, Down 53% from the level before"
    )
  }

  @Test func theHeadlineIsTheNewestChange() {
    #expect(
      LevelsWording.headline(of: sample, timeZone: .gmt, locale: locale)
        == "The latest change: from Sep 2022, about 300 plays a month, down 53% from the level before."
    )
    let one = ListeningLevels(months: sample.months, levels: [sample.levels[0]])
    #expect(
      LevelsWording.headline(of: one, timeZone: .gmt, locale: locale)
        == "No change in level: the plays a month stay about the same.")
    #expect(
      LevelsWording.headline(
        of: ListeningLevels(months: [], levels: []), timeZone: .gmt, locale: locale) == nil)
    #expect(
      LevelsWording.title(of: sample, timeZone: .gmt, locale: locale)
        == "Levels, Jan 2020\u{2009}–\u{2009}Dec 2023")
  }

  @Test func theNotesSayHowTheLevelsAreFound() {
    let notes = LevelsWording.notes(locale: locale)
    #expect(notes.count == 3)
    #expect(notes[0].hasPrefix("A level is at least 6 months"))
    #expect(
      notes[1].hasPrefix("Only runs of at least 24 months with snapshots no more than 35 days"))
    #expect(
      LevelsWording.unavailable(locale: locale)
        == "Levels need at least 24 months in a row with snapshots no more than 35 days apart.")
  }

  @Test func theMarkdownHasTheLevelsNewestFirst() {
    let markdown = LevelsMarkdown(timeZone: .gmt, locale: locale).format(sample)
    #expect(
      markdown.hasPrefix(
        "# Levels, Jan 2020\u{2009}–\u{2009}Dec 2023\n\nThe latest change: from Sep 2022"))
    let rows = markdown.split(separator: "\n").filter { $0.hasPrefix("| ") }
    #expect(rows.first?.contains("Plays a Month") == true)
    // The heading and the levels, newest first. The row under the heading starts with "|-".
    #expect(rows.count == 4)
    #expect(rows[1].contains("Sep 2022\u{2009}–\u{2009}Dec 2023") && rows[1].contains("53%"))
    #expect(!rows[1].contains("+") && rows[2].contains("+100%"))
    #expect(rows[3].contains("| 320 | – |"))
    #expect(markdown.contains("- The plays with no time are estimated."))
    let none = LevelsMarkdown(timeZone: .gmt, locale: locale).format(
      ListeningLevels(months: [], levels: []))
    #expect(none == "# Levels\n\n" + LevelsWording.unavailable(locale: locale))
  }
}
