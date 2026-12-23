//
//  DayEndsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

/// January 2, 2022.
private let firstDay = Date(timeIntervalSince1970: 1_641_081_600)

@MainActor
struct DayEndsModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2016)
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  /// Daily snapshots through March 2022, and each morning and evening a session of albums 0, 1
  /// and 2.
  private func history(_ policy: ListeningPolicy) -> ListeningHistory {
    let snapshots = (-1..<89).map { firstDay.addingTimeInterval(Double($0) * 86_400) }
    var builder = ListeningHistory.Builder(
      policy: policy,
      songs: (0..<3).map {
        ListeningHistory.Song(id: "\($0)", name: "S\($0)", duration: 200_000, artist: $0, album: $0)
      },
      albums: (0..<3).map { ListeningHistory.Album(name: "A\($0)", owner: $0, compilation: false) },
      artists: ["X", "Y", "Z"], snapshotDates: snapshots)
    for day in 0..<60 {
      for hour in [9, 21] {
        for (index, song) in [0, 1, 2].enumerated() {
          // Gaps of 3 to 33 seconds inside a session.
          let offset = Double(index) * 200 + Double(index * (3 + (day + index) % 31))
          builder.append(
            date: firstDay.addingTimeInterval(
              Double(day) * 86_400 + Double(hour) * 3_600 + Double(day % 7) * 300 + offset),
            song: song, plays: 1, snapshot: snapshots.count - 1)
        }
      }
    }
    return builder.finish()
  }

  private func reader() async -> StubReader {
    let reader = StubReader()
    await reader.set(history(first), for: first)
    return reader
  }

  @Test func showsTheEndsOfTheSubject() async throws {
    let model = DayEndsModel(store: ListeningHistoryStore(reader: await reader()))
    await model.load(policy: first, counts: nil, subject: .album, now: now)
    let ends = try #require(model.ends)
    #expect(ends.subject == .album && ends.daysPlayed == 60)
    #expect(ends.items(by: .first, limit: 5).map(\.title) == ["A0"])
    #expect(ends.items(by: .last, limit: 5).map(\.title) == ["A2"])
    #expect(model.failure == nil)
  }

  @Test func theEndsOfAnotherPolicyAreNotShownWhileItIsRead() async throws {
    let reader = await reader()
    let model = DayEndsModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, subject: .artist, now: now)
    let gate = Gate()
    await reader.hold(second, at: gate)
    let load = Task { await model.load(policy: second, counts: nil, subject: .artist, now: now) }
    await gate.waitForArrival()
    #expect(model.ends == nil)
    await gate.open()
    await load.value
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = DayEndsModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, subject: .artist, now: now)
    #expect(model.failure != nil && model.ends == nil)
  }
}

private func ends(
  subject: RankingSubject = .album, pickedUp: Int = 12, unsureFirsts: Int = 0,
  undatedShare: Double = 0
) -> DayEnds {
  let album = subject == .album
  func item(_ id: Int, _ name: String, firsts: Int, lasts: Int) -> DayEndItem {
    DayEndItem(
      id: id, title: album ? "A\(id)" : name, artist: album ? name : nil, daysPlayed: 40,
      firsts: firsts, lasts: lasts, expectedFirsts: 7.5, expectedLasts: 10)
  }
  return DayEnds(
    subject: subject,
    window: DateInterval(start: firstDay, end: firstDay.addingTimeInterval(89 * 86_400)),
    days: 89, split: true, daysPlayed: 70, unsureFirsts: unsureFirsts, pickedUp: pickedUp,
    firstStart: 9 * 3_600 + 14 * 60, lastEnd: 24 * 3_600 + 20 * 60,
    items: [
      item(0, "X", firsts: 24, lasts: 3), item(1, "Y", firsts: 9, lasts: 20),
      item(2, "Z", firsts: 3, lasts: 12),
    ], undatedShare: undatedShare)
}

struct DayEndsWordingTests {
  private let locale = Locale(identifier: "en_US")

  @Test func theTitleAndTheSummaries() {
    #expect(
      DayEndsWording.title(of: ends(), timeZone: .gmt, locale: locale)
        == "Albums that start and end the day, Jan 2\u{2009}–\u{2009}Mar 31, 2022")
    #expect(
      DayEndsWording.title(of: ends(subject: .artist), timeZone: .gmt, locale: locale)
        == "Artists that start and end the day, Jan 2\u{2009}–\u{2009}Mar 31, 2022")
    #expect(
      DayEndsWording.summaries(of: ends(), locale: locale) == [
        "70 of 89 days had music.",
        "Typically the first song of a day started at 9:14\u{202F}AM, and the last ended at 12:20\u{202F}AM.",
        "12 days started with the album that ended the day before.",
      ])
    #expect(
      DayEndsWording.summaries(of: ends(subject: .artist, pickedUp: 1), locale: locale)[2]
        == "1 day started with the artist that ended the day before.")
    #expect(DayEndsWording.summaries(of: ends(pickedUp: 0), locale: locale).count == 2)
    #expect(
      DayEndsWording.summaries(of: DayEnds(subject: .album, window: nil), locale: locale).isEmpty)
  }

  @Test func theListsAndTheRows() {
    let all = ends()
    // Z is last on 12 days against 10, and first on only 3 against 7.5.
    #expect(all.items(by: .first, limit: 10).map(\.title) == ["A0", "A1"])
    #expect(all.items(by: .last, limit: 10).map(\.title) == ["A1", "A2"])
    let one = all.items[0]
    #expect(DayEndsWording.headline(of: one, kind: .first, locale: locale) == "First on 24 days")
    #expect(DayEndsWording.headline(of: one, kind: .last, locale: locale) == "Last on 3 days")
    #expect(
      DayEndsWording.detail(of: one, kind: .first, locale: locale)
        == "3.2 times as often as chance")
    #expect(
      DayEndsWording.accessibilityValue(for: one, kind: .first, locale: locale)
        == "First on 24 days, 3.2 times as often as chance.")
    #expect(
      DayEndsWording.noItems(locale: locale)
        == "None was here on at least 3 days and more often than chance.")
    #expect(DayEndsWording.more(2, subject: .artist, locale: locale) == "…and 2 more artists.")
    #expect(DayEndsWording.more(1, subject: .album, locale: locale) == "…and 1 more album.")
    #expect(DayEndsWording.more(1, subject: .artist, locale: locale) == "…and 1 more artist.")
    #expect(DayEndsWording.more(0, subject: .album, locale: locale) == nil)
  }

  @Test func theNotesAndTheWarning() {
    #expect(DayEndsWording.notes(for: ends(), locale: locale).count == 3)
    let unsure = DayEndsWording.notes(for: ends(unsureFirsts: 2), locale: locale)
    #expect(
      unsure.last
        == "Left out of the firsts: 2 days whose first song has plays with no time, which may have been earlier."
    )
    let some = DayEndsWording.notes(for: ends(undatedShare: 0.1), locale: locale)
    #expect(some.count == 5)
    #expect(DayEndsWording.warning(for: ends(undatedShare: 0.1), locale: locale) == nil)
    #expect(DayEndsWording.warning(for: ends(undatedShare: 0.3), locale: locale) != nil)
  }
}

struct DayEndsMarkdownTests {
  @Test func theSummariesATableOfEachKindAndTheNotes() {
    let markdown = DayEndsMarkdown(limit: 1, timeZone: .gmt, locale: Locale(identifier: "en_US"))
      .format(ends())
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(
      lines.first == "# Albums that start and end the day, Jan 2\u{2009}–\u{2009}Mar 31, 2022")
    #expect(lines.contains("- 70 of 89 days had music."))
    #expect(lines.contains("## First") && lines.contains("## Last"))
    #expect(
      lines.contains {
        $0.contains("Days") && $0.contains("Days Played") && $0.contains("Against Chance")
      })
    #expect(
      lines.contains {
        $0.contains("A0 (X)") && $0.contains("24") && $0.contains("3.2 times as often as chance")
      })
    // The limit is 1, so each table that has more says so.
    #expect(lines.filter { $0 == "…and 1 more album." }.count == 2)
    #expect(lines.last?.hasPrefix("- ") == true)
  }

  @Test func anEmptyListSaysSo() {
    var none = ends()
    none.items = []
    let markdown = DayEndsMarkdown(limit: 20, timeZone: .gmt, locale: Locale(identifier: "en_US"))
      .format(none)
    #expect(
      markdown.components(
        separatedBy: "None was here on at least 3 days and more often than chance."
      )
      .count == 3)
  }
}
