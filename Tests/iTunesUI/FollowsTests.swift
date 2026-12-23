//
//  FollowsTests.swift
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
struct FollowsModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2016)
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  /// Daily snapshots through March 2022, and a session of artists X, Y, X, Z, X, Y each morning
  /// and evening.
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
        for (index, song) in [0, 1, 0, 2, 0, 1].enumerated() {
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

  @Test func showsThePairsOfTheSubject() async throws {
    let model = FollowsModel(store: ListeningHistoryStore(reader: await reader()))
    await model.load(policy: first, counts: nil, subject: .album, now: now)
    let follows = try #require(model.follows)
    #expect(follows.subject == .album && follows.steps == 719)
    #expect(follows.pairs.first?.fromArtist != nil)
    #expect(model.failure == nil)
  }

  @Test func thePairsOfAnotherPolicyAreNotShownWhileItIsRead() async throws {
    let reader = await reader()
    let model = FollowsModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, subject: .artist, now: now)
    let gate = Gate()
    await reader.hold(second, at: gate)
    let load = Task { await model.load(policy: second, counts: nil, subject: .artist, now: now) }
    await gate.waitForArrival()
    #expect(model.follows == nil)
    await gate.open()
    await load.value
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = FollowsModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, subject: .artist, now: now)
    #expect(model.failure != nil && model.follows == nil)
  }
}

private func follows(subject: RankingSubject = .artist, undatedShare: Double = 0) -> WhatFollows {
  let album = subject == .album
  return WhatFollows(
    subject: subject,
    window: DateInterval(start: firstDay, end: firstDay.addingTimeInterval(89 * 86_400)),
    days: 89, split: true, steps: 1_200, same: 900, afterPause: 120,
    pairs: [
      FollowPair(
        from: 0, to: 1, fromTitle: album ? "A0" : "X", fromArtist: album ? "X" : nil,
        toTitle: album ? "A1" : "Y", toArtist: album ? "Y" : nil, count: 24, expected: 7.5),
      FollowPair(from: 1, to: 2, fromTitle: "Y", toTitle: "Z", count: 1, expected: 0.5),
    ], undatedShare: undatedShare)
}

struct FollowsWordingTests {
  private let locale = Locale(identifier: "en_US")

  @Test func theTitleAndTheSummaries() {
    #expect(
      FollowsWording.title(of: follows(), timeZone: .gmt, locale: locale)
        == "Artist after artist, Jan 2\u{2009}–\u{2009}Mar 31, 2022")
    #expect(
      FollowsWording.title(of: follows(subject: .album), timeZone: .gmt, locale: locale)
        == "Album after album, Jan 2\u{2009}–\u{2009}Mar 31, 2022")
    #expect(
      FollowsWording.summaries(of: follows(), locale: locale) == [
        "Of 1,200 songs followed by another, 75% were followed by a song of the same artist and 25% by one of another.",
        "40% of the changes came after a pause between sessions.",
        "2 pairs came up at least 3 times and more often than chance.",
      ])
    var one = follows()
    one.pairs.removeLast()
    #expect(
      FollowsWording.summaries(of: one, locale: locale)[2]
        == "1 pair came up at least 3 times and more often than chance.")
    #expect(
      FollowsWording.summaries(of: WhatFollows(subject: .artist, window: nil), locale: locale)
        .isEmpty)
    var compilations = follows()
    compilations.withinAlbum = 60
    #expect(
      FollowsWording.summaries(of: compilations, locale: locale)[0]
        == "Of 1,200 songs followed by another, 75% were followed by a song of the same artist, 5% by another artist of the same album, and 20% by one of another."
    )
  }

  @Test func theRows() {
    let pair = follows(subject: .album).pairs[0]
    #expect(FollowsWording.headline(of: pair, locale: locale) == "24 times")
    #expect(FollowsWording.detail(of: pair, locale: locale) == "3.2 times as often as chance")
    #expect(FollowsWording.pair(pair, locale: locale) == "A0 (X), then A1 (Y)")
    #expect(
      FollowsWording.accessibilityLabel(of: pair, place: 1, locale: locale)
        == "1. A0 (X), then A1 (Y)")
    #expect(
      FollowsWording.accessibilityValue(for: pair, locale: locale)
        == "24 times, 3.2 times as often as chance.")
    #expect(
      FollowsWording.noPairs(locale: locale)
        == "No pair came up at least 3 times and more often than chance.")
  }

  @Test func theNotesAndTheWarning() {
    // Artists have a note about the songs of one album, and albums do not.
    let artists = FollowsWording.notes(for: follows(), locale: locale)
    #expect(artists.count == 4)
    #expect(
      artists[1]
        == "A song followed by another artist of the same album, as on a compilation, is not a pair, since the album chose who came next."
    )
    #expect(FollowsWording.notes(for: follows(subject: .album), locale: locale).count == 3)
    let some = FollowsWording.notes(for: follows(undatedShare: 0.1), locale: locale)
    #expect(some.count == 6)
    #expect(some.contains { $0.hasPrefix("10% of the plays of these days have no time") })
    #expect(FollowsWording.warning(for: follows(undatedShare: 0.1), locale: locale) == nil)
    #expect(FollowsWording.warning(for: follows(undatedShare: 0.3), locale: locale) != nil)
  }
}

struct FollowsMarkdownTests {
  @Test func theSummariesATableAndTheNotes() {
    let markdown = FollowsMarkdown(limit: 1, timeZone: .gmt, locale: Locale(identifier: "en_US"))
      .format(follows(subject: .album))
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines.first == "# Album after album, Jan 2\u{2009}–\u{2009}Mar 31, 2022")
    #expect(lines.contains { $0.hasPrefix("- Of 1,200 songs") })
    #expect(
      lines.contains {
        $0.contains("First") && $0.contains("Next") && $0.contains("Times")
          && $0.contains("Against Chance")
      })
    #expect(
      lines.contains {
        $0.contains("A0 (X)") && $0.contains("A1 (Y)") && $0.contains("24")
          && $0.contains("3.2 times as often as chance")
      })
    // The limit is 1, so the second pair is not in the table.
    #expect(!lines.contains { $0.contains("| Y") })
    #expect(lines.last?.hasPrefix("- ") == true)
  }

  @Test func withNoPairsTheSentencesStayAndSaySo() {
    var none = follows()
    none.pairs = []
    let markdown = FollowsMarkdown(limit: 20, timeZone: .gmt, locale: Locale(identifier: "en_US"))
      .format(none)
    #expect(markdown.contains("- Of 1,200 songs followed by another"))
    #expect(markdown.contains("No pair came up at least 3 times and more often than chance."))
  }
}
