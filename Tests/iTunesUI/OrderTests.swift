//
//  OrderTests.swift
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
struct OrderModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2016)
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  /// Daily snapshots through March 2022, and an album of 6 tracks played in order each morning and
  /// evening.
  private func history(_ policy: ListeningPolicy) -> ListeningHistory {
    let snapshots = (-1..<89).map { firstDay.addingTimeInterval(Double($0) * 86_400) }
    var builder = ListeningHistory.Builder(
      policy: policy,
      songs: (1...6).map {
        ListeningHistory.Song(
          id: "\($0)", name: "S\($0)", duration: 200_000, artist: 0, album: 0, disc: 1, track: $0)
      },
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false, trackCount: 6)],
      artists: ["Artist"], snapshotDates: snapshots)
    for day in 0..<60 {
      for hour in [9, 21] {
        for song in 0..<6 {
          // Gaps of 3 to 33 seconds inside a session.
          let offset = Double(song) * 200 + Double(song * (3 + (day + song) % 31))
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

  @Test func showsTheRunsOfTheAlbums() async throws {
    let model = OrderModel(store: ListeningHistoryStore(reader: await reader()))
    await model.load(policy: first, counts: nil, now: now)
    let order = try #require(model.order)
    #expect(order.runs == 120 && order.inOrder == 120 && order.whole == 120)
    #expect(order.albums.first?.title == "A")
    #expect(model.failure == nil)
  }

  @Test func theRunsOfAnotherPolicyAreNotShownWhileItIsRead() async throws {
    let reader = await reader()
    let model = OrderModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    let gate = Gate()
    await reader.hold(second, at: gate)
    let load = Task { await model.load(policy: second, counts: nil, now: now) }
    await gate.waitForArrival()
    #expect(model.order == nil)
    await gate.open()
    await load.value
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = OrderModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    #expect(model.failure != nil && model.order == nil)
  }
}

private func album(_ id: Int, _ title: String, runs: Int, inOrder: Int, whole: Int) -> AlbumRuns {
  AlbumRuns(
    id: id, title: title, artist: id == 3 ? nil : "Artist", trackCount: 10, runs: runs,
    inOrder: inOrder, shuffled: runs - inOrder, whole: whole, songs: runs * 5,
    latest: firstDay.addingTimeInterval(Double(id) * 86_400))
}

private func order(unnumbered: Int = 0, resumed: Int = 0, undatedShare: Double = 0) -> AlbumOrder {
  AlbumOrder(
    window: DateInterval(start: firstDay, end: firstDay.addingTimeInterval(89 * 86_400)),
    days: 89, split: true, songs: 1_200, runs: 200, inOrder: 150, shuffled: 50, whole: 40,
    resumed: resumed,
    inOrderSongs: 600, shuffledSongs: 120, chanceInOrder: 0.021, unnumbered: unnumbered,
    albums: [
      album(1, "One", runs: 10, inOrder: 10, whole: 4),
      album(2, "Two", runs: 20, inOrder: 5, whole: 0),
      album(3, "Three", runs: 1, inOrder: 0, whole: 0),
    ], undatedShare: undatedShare)
}

struct OrderWordingTests {
  private let locale = Locale(identifier: "en_US")

  @Test func theSummaries() {
    #expect(
      OrderWording.summaries(of: order(), locale: locale) == [
        "You played 3 songs or more of one album one after another 200 times.",
        "75% of these runs were in the album’s order and 25% were shuffled. In a random order, about 2.1% would be in order.",
        "You played an album through in order 40 times.",
        "Of the 1,200 songs played in sessions, 50% were in runs in order, 10% in shuffled runs, and the rest among the songs of other albums.",
      ])
    #expect(OrderWording.summaries(of: AlbumOrder(window: nil), locale: locale).isEmpty)
    #expect(
      OrderWording.summaries(of: order(resumed: 12), locale: locale)[2]
        == "12 runs went on after a pause, with the next song played picking the album up where it stopped."
    )
    #expect(
      OrderWording.summaries(of: order(resumed: 1), locale: locale)[2]
        == "1 run went on after a pause, with the next song played picking the album up where it stopped."
    )
  }

  @Test func theRows() {
    let two = album(2, "Two", runs: 20, inOrder: 5, whole: 0)
    #expect(OrderWording.headline(of: two, kind: .inOrder, locale: locale) == "25% in order")
    #expect(OrderWording.headline(of: two, kind: .shuffled, locale: locale) == "75% shuffled")
    let one = album(1, "One", runs: 1, inOrder: 1, whole: 1)
    #expect(OrderWording.headline(of: one, kind: .whole, locale: locale) == "Played through 1 time")
    #expect(
      OrderWording.detail(of: two, timeZone: .gmt, locale: locale)
        == "20 runs, the latest Jan 4, 2022")
    #expect(
      OrderWording.detail(of: one, timeZone: .gmt, locale: locale)
        == "1 run, the latest Jan 3, 2022")
    #expect(
      OrderWording.accessibilityValue(for: two, kind: .inOrder, timeZone: .gmt, locale: locale)
        == "25% in order. 20 runs, the latest Jan 4, 2022.")
  }

  @Test func theTitleAndWhyThereAreNoRuns() {
    #expect(
      OrderWording.title(of: order(), timeZone: .gmt, locale: locale)
        == "Albums in sessions, Jan 2\u{2009}–\u{2009}Mar 31, 2022")
    #expect(
      OrderWording.noRuns(locale: locale)
        == "No session has 3 songs or more of one album one after another.")
    #expect(OrderWording.about(.whole, locale: locale).contains("80%"))
  }

  @Test func theNotesAndTheWarning() {
    #expect(OrderWording.notes(for: order(), locale: locale).count == 4)
    #expect(
      OrderWording.notes(for: order(), locale: locale).contains(
        "An album is listed when it has at least 3 runs."))
    let some = OrderWording.notes(for: order(unnumbered: 1, undatedShare: 0.1), locale: locale)
    #expect(some.count == 7)
    #expect(
      some.contains(
        "Left out: 1 run of albums whose songs have no track numbers, or share one."))
    #expect(OrderWording.warning(for: order(undatedShare: 0.1), locale: locale) == nil)
    #expect(OrderWording.warning(for: order(undatedShare: 0.3), locale: locale) != nil)
  }
}

struct OrderMarkdownTests {
  @Test func theSummariesATableOfEachKindAndTheNotes() {
    let markdown = OrderMarkdown(limit: 1, timeZone: .gmt, locale: Locale(identifier: "en_US"))
      .format(order())
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines.first == "# Albums in sessions, Jan 2\u{2009}–\u{2009}Mar 31, 2022")
    #expect(lines.contains("## In Order") && lines.contains("## Shuffled"))
    #expect(lines.contains("## Played Through"))
    #expect(
      lines.contains {
        $0.contains("Runs") && $0.contains("In Order") && $0.contains("Played Through")
          && $0.contains("Latest")
      })
    #expect(lines.contains { $0.contains("One") && $0.contains("100%") && $0.contains("0%") })
    // The limit is 1, so each table that has more albums says so.
    #expect(lines.contains("…and 1 more album."))
    #expect(lines.last?.hasPrefix("- ") == true)
  }
}
