//
//  ReturnsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

@MainActor
struct ReturnsModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2016)
  /// 2027-01-15.
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  /// An album added in March 2015 that is played a lot each March, and another played the same
  /// each month from before.
  private func history(_ policy: ListeningPolicy) throws -> ListeningHistory {
    let added = try #require("2015-03-05T00:00:00Z".iso8601Date)
    let before = try #require("2014-01-01T00:00:00Z".iso8601Date)
    var builder = ListeningHistory.Builder(
      policy: policy,
      songs: [
        ListeningHistory.Song(
          id: "1", name: "S", duration: 1000, artist: 0, album: 0, added: added),
        ListeningHistory.Song(
          id: "2", name: "T", duration: 1000, artist: 1, album: 1, added: before),
      ],
      albums: [
        ListeningHistory.Album(name: "A", owner: 0, compilation: false),
        ListeningHistory.Album(name: "B", owner: 1, compilation: false),
      ], artists: ["Artist", "Other"], snapshotDates: [nil])
    var plays = [(String, Int)]()
    for year in 2015...2026 {
      for month in 1...12 {
        for day in 1...10 {
          plays.append((String(format: "%04d-%02d-%02dT10:00:00Z", year, month, day), 1))
        }
        guard month == 3 else { continue }
        for day in 11...30 {
          plays.append((String(format: "%04d-%02d-%02dT11:00:00Z", year, month, day), 0))
        }
      }
    }
    plays.sort { $0.0 < $1.0 }
    for (time, song) in plays {
      builder.append(date: try #require(time.iso8601Date), song: song, plays: 1, snapshot: 0)
    }
    return builder.finish()
  }

  private func reader() async throws -> StubReader {
    let reader = StubReader()
    await reader.set(try history(first), for: first)
    return reader
  }

  @Test func showsTheAlbumsOfEachKind() async throws {
    let model = ReturnsModel(store: ListeningHistoryStore(reader: try await reader()))
    await model.load(policy: first, counts: nil, now: now)
    let returns = try #require(model.returns)
    #expect(returns.albums(.comesBack).map(\.title) == ["A"])
    #expect(returns.albums(.stays).map(\.title) == ["B"])
    #expect(returns.typicalReturn == 12)
    #expect(model.failure == nil)
  }

  @Test func theAlbumsOfAnotherPolicyAreNotShownWhileItIsRead() async throws {
    let reader = try await reader()
    let model = ReturnsModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    let gate = Gate()
    await reader.hold(second, at: gate)
    let load = Task { await model.load(policy: second, counts: nil, now: now) }
    await gate.waitForArrival()
    #expect(model.returns == nil)
    await gate.open()
    await load.value
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = ReturnsModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    #expect(model.failure != nil && model.returns == nil)
  }
}

private func month(_ year: Int, _ month: Int) -> Date {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  return calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? .now
}

/// An album followed from January 2020 for 36 months, with runs of those months.
private func album(
  _ title: String, artist: String? = nil, kind: AlbumReturn.Kind, runs: [Range<Int>] = [],
  playedThrough: Double = 0.1
) -> AlbumReturn {
  AlbumReturn(
    id: title.hashValue, title: title, artist: artist, kind: kind, from: month(2020, 1),
    months: 36, plays: 1_234.4,
    episodes: runs.map {
      AlbumReturn.Episode(
        months: $0,
        interval: DateInterval(
          start: month(2020, 1 + $0.lowerBound), end: month(2020, 1 + $0.upperBound)),
        plays: 50)
    }, playedThrough: playedThrough)
}

private func returns(
  estimatedShare: Double = 0, others: Int = 0, tooFew: Int = 0,
  albums: [AlbumReturn.Kind: [AlbumReturn]] = [
    .comesBack: [album("A", artist: "X", kind: .comesBack, runs: [0..<2, 14..<15, 26..<27])]
  ]
) -> AlbumReturns {
  AlbumReturns(
    window: DateInterval(start: month(2020, 1), end: month(2022, 7)),
    estimatedShare: estimatedShare, albums: albums, typicalReturn: 13, others: others,
    tooFew: tooFew)
}

struct ReturnsWordingTests {
  private let locale = Locale(identifier: "en_US")

  @Test func anAlbumThatComesBack() {
    let back = album("A", kind: .comesBack, runs: [0..<2, 14..<15, 26..<27])
    #expect(
      ReturnsWording.headline(of: back, timeZone: .gmt, locale: locale)
        == "Back 2 times, about every 13 months")
    #expect(
      ReturnsWording.detail(of: back, timeZone: .gmt, locale: locale) == "Latest run from Mar 2022")
    let once = album("A", kind: .comesBack, runs: [0..<1, 12..<13])
    #expect(
      ReturnsWording.headline(of: once, timeZone: .gmt, locale: locale)
        == "Back 1 time, about every 12 months")
    #expect(
      ReturnsWording.accessibilityValue(for: back, timeZone: .gmt, locale: locale)
        == "Back 2 times, about every 13 months. Latest run from Mar 2022. 1,234 plays since Jan 2020."
    )
  }

  @Test func anAlbumThatStays() {
    let stays = album("A", kind: .stays, playedThrough: 0.8)
    #expect(
      ReturnsWording.headline(of: stays, timeZone: .gmt, locale: locale)
        == "Played through in 80% of its months")
    #expect(ReturnsWording.detail(of: stays, timeZone: .gmt, locale: locale) == nil)
    #expect(
      ReturnsWording.accessibilityValue(for: stays, timeZone: .gmt, locale: locale)
        == "Played through in 80% of its months. 1,234 plays since Jan 2020.")
  }

  @Test func anAlbumThatPeakedOnce() {
    let peaked = album("A", kind: .peakedOnce, runs: [3..<6])
    #expect(
      ReturnsWording.headline(of: peaked, timeZone: .gmt, locale: locale)
        == "Peaked in Apr 2020 for 3 months")
    #expect(
      ReturnsWording.detail(of: peaked, timeZone: .gmt, locale: locale)
        == "Quiet for 30 months since")
  }

  @Test func theTitleAndTheTypicalReturn() {
    #expect(
      ReturnsWording.title(of: returns(), timeZone: .gmt, locale: locale)
        == "Albums played Jan 2020\u{2009}–\u{2009}Jun 2022")
    #expect(
      ReturnsWording.typical(of: returns(), locale: locale)
        == "An album you go back to returns about every 13 months.")
    #expect(ReturnsWording.typical(of: AlbumReturns(window: nil), locale: locale) == nil)
  }

  @Test func theNotesSayWhatARunIsAndWhatIsLeftOut() {
    let notes = ReturnsWording.notes(
      for: returns(estimatedShare: 0.1, others: 1, tooFew: 12), locale: locale)
    #expect(notes.first?.contains("more than 4 times its usual share") == true)
    #expect(notes.first?.contains("Runs less than 3 months apart are one.") == true)
    #expect(
      notes.contains(
        "1 more album is played now and then without a run, or had its one run too lately to tell.")
    )
    #expect(notes.contains("12 more albums are followed for fewer than 12 months."))
    #expect(notes.contains { $0.hasPrefix("10% of these plays have no time") })
    #expect(ReturnsWording.notes(for: returns(), locale: locale).count == 2)
    #expect(ReturnsWording.warning(for: returns(estimatedShare: 0.1), locale: locale) == nil)
    #expect(ReturnsWording.warning(for: returns(estimatedShare: 0.3), locale: locale) != nil)
  }

  @Test func tooShortSaysTheFewestMonths() {
    #expect(
      ReturnsWording.tooShort(locale: locale)
        == "Finding the albums you go back to needs at least 12 months in full. Choose an earlier start in the settings."
    )
  }
}

struct ReturnsMarkdownTests {
  @Test func aTableOfEachKindAndTheNotes() {
    let markdown = ReturnsMarkdown(limit: 1, timeZone: .gmt, locale: Locale(identifier: "en_US"))
      .format(
        returns(albums: [
          .comesBack: [
            album("A", artist: "X", kind: .comesBack, runs: [0..<2, 14..<15]),
            album("B", kind: .comesBack, runs: [0..<1, 20..<21]),
          ],
          .peakedOnce: [album("C", kind: .peakedOnce, runs: [3..<6])],
        ]))
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines.first == "# Albums played Jan 2020\u{2009}–\u{2009}Jun 2022")
    #expect(lines.contains("## Comes Back") && lines.contains("## Stays"))
    #expect(lines.contains("## Peaked Once"))
    #expect(lines.contains { $0.contains("| Runs") && $0.contains("Lately") })
    #expect(
      lines.contains {
        $0.contains("A") && $0.contains("1,234") && $0.contains("Jan 2020")
          && $0.contains("Back 1 time, about every 14 months")
          && $0.contains("Latest run from Mar 2021")
      })
    #expect(
      lines.contains { $0.contains("Peaked in Apr 2020 for 3 months") && $0.contains("Quiet for") })
    #expect(lines.contains("…and 1 more album."))
    #expect(lines.last?.hasPrefix("- ") == true)
  }
}
