//
//  FadingTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

@MainActor
struct FadingModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2016)
  /// 2027-01-15.
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  /// An album added in March 2015 that is played less each month, and another played the same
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
        let age = (year - 2015) * 12 + month - 3
        for day in 1...10 {
          plays.append((String(format: "%04d-%02d-%02dT10:00:00Z", year, month, day), 1))
        }
        guard age >= 0 else { continue }
        let count = Int((20 * pow(0.5, Double(age) / 3)).rounded()) + 1
        for day in 0..<count {
          plays.append((String(format: "%04d-%02d-%02dT11:00:00Z", year, month, 1 + day % 28), 0))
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

  @Test func showsTheAlbumsAddedDuringTheMonths() async throws {
    let model = FadingModel(store: ListeningHistoryStore(reader: try await reader()))
    await model.load(policy: first, counts: nil, now: now)
    let fading = try #require(model.fading)
    #expect(fading.albums.map(\.title) == ["A"])
    #expect(fading.addedBefore == 1)
    #expect(model.failure == nil)
  }

  @Test func theFadingOfAnotherPolicyIsNotShownWhileItIsRead() async throws {
    let reader = try await reader()
    let model = FadingModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    let gate = Gate()
    await reader.hold(second, at: gate)
    let load = Task { await model.load(policy: second, counts: nil, now: now) }
    await gate.waitForArrival()
    #expect(model.fading == nil)
    await gate.open()
    await load.value
  }

  @Test func aLoadThatIsNotTheLastDoesNotShowItsResult() async throws {
    let reader = try await reader()
    await reader.set(try history(second), for: second)
    let gate = Gate()
    await reader.hold(first, at: gate)
    let model = FadingModel(store: ListeningHistoryStore(reader: reader))
    let stale = Task { await model.load(policy: first, counts: nil, now: now) }
    await gate.waitForArrival()
    await model.load(policy: second, counts: nil, now: now)
    let start = try #require("2016-01-01T00:00:00Z".iso8601Date)
    #expect(model.fading?.window?.start == start)
    await gate.open()
    await stale.value
    #expect(model.fading?.window?.start == start)
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = FadingModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    #expect(model.failure != nil && model.fading == nil)
  }
}

private func month(_ year: Int, _ month: Int) -> Date {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  return calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? .now
}

private func album(
  _ title: String, artist: String? = nil, halfLife: Double = 4.2,
  range: ClosedRange<Double> = 2.4...7.6, months: Int = 30, settles: Double = 0.2
) -> AlbumFade {
  AlbumFade(
    id: title.hashValue, title: title, artist: artist, added: month(2021, 3), months: months,
    plays: 1_234.4, halfLife: halfLife, range: range, settles: settles, shares: [0.03, 0.01],
    fitted: [0.03, 0.01])
}

private func fading(
  albums: [AlbumFade] = [album("A")], estimatedShare: Double = 0, addedBefore: Int = 0,
  tooFew: Int = 0
) -> AlbumFading {
  AlbumFading(
    window: DateInterval(start: month(2020, 1), end: month(2022, 7)), level: 0.95,
    typicalHalfLife: 3.6, estimatedShare: estimatedShare, albums: albums,
    addedBefore: addedBefore, tooFew: tooFew)
}

struct FadingWordingTests {
  private let locale = Locale(identifier: "en_US")

  @Test func monthsAreRoundedAndPlural() {
    #expect(FadingWording.months(0.4, locale: locale) == "less than a month")
    #expect(FadingWording.months(1.2, locale: locale) == "1 month")
    #expect(FadingWording.months(4.6, locale: locale) == "5 months")
  }

  @Test func aKnownHalfLifeHasItsRange() {
    #expect(FadingWording.halfLife(of: album("A"), locale: locale) == "Halfway in about 4 months")
    #expect(
      FadingWording.words(for: album("A"), level: 0.95, locale: locale)
        == "Halfway in about 4 months (95% range 2 months to 8 months)")
  }

  @Test func aWideOrLongRangeIsNotKnown() {
    let wide = album("A", halfLife: 5, range: 1...20)
    #expect(!wide.isKnown)
    #expect(FadingWording.halfLife(of: wide, locale: locale) == "Half-life not known")
    #expect(
      FadingWording.words(for: wide, level: 0.95, locale: locale)
        == "Half-life not known (95% range 1 month to 20 months)")
    // A range that ends after the months that the album is followed.
    #expect(!album("A", range: 2...12, months: 10).isKnown)
  }

  @Test func whereItSettles() {
    #expect(
      FadingWording.settles(album("A"), locale: locale) == "Settles at about 20% of its start")
    #expect(
      FadingWording.settles(album("A", settles: 0.001), locale: locale) == "Fades to almost nothing"
    )
  }

  @Test func theRowSaysItsPlaysAndWhenItWasAdded() {
    #expect(
      FadingWording.playsAndAdded(of: album("A"), timeZone: .gmt, locale: locale)
        == "1,234 plays since Mar 2021")
    #expect(
      FadingWording.accessibilityValue(for: album("A"), level: 0.95, timeZone: .gmt, locale: locale)
        == "Halfway in about 4 months (95% range 2 months to 8 months). Settles at about 20% of its start. 1,234 plays since Mar 2021."
    )
  }

  @Test func theTitleAndTheTypicalAlbum() {
    #expect(
      FadingWording.title(of: fading(), timeZone: .gmt, locale: locale)
        == "Albums added Jan 2020\u{2009}–\u{2009}Jun 2022")
    #expect(
      FadingWording.typical(of: fading(), locale: locale)
        == "A typical album’s share of your listening falls halfway to where it settles in about 4 months."
    )
    #expect(FadingWording.typical(of: fading(albums: []), locale: locale) == nil)
  }

  @Test func theNotesSayWhatIsLeftOut() {
    let notes = FadingWording.notes(
      for: fading(estimatedShare: 0.1, addedBefore: 1, tooFew: 12), locale: locale)
    #expect(notes.contains("1 more album was added before these months, so its start is not seen."))
    #expect(notes.contains("12 more albums have fewer than 6 months or too few plays to fit."))
    #expect(notes.contains { $0.hasPrefix("10% of these plays have no time") })
    #expect(notes.contains { $0.contains("95 times in 100") })
    #expect(FadingWording.notes(for: fading(), locale: locale).count == 4)
    #expect(FadingWording.warning(for: fading(estimatedShare: 0.1), locale: locale) == nil)
    #expect(FadingWording.warning(for: fading(estimatedShare: 0.3), locale: locale) != nil)
  }

  @Test func aListCutShortSaysHowManyMore() {
    #expect(FadingWording.more(0, locale: locale) == nil)
    #expect(FadingWording.more(1, locale: locale) == "…and 1 more album.")
    #expect(FadingWording.more(3, locale: locale) == "…and 3 more albums.")
  }

  @Test func tooShortSaysTheFewestMonths() {
    #expect(
      FadingWording.tooShort(locale: locale)
        == "Fitting how albums fade needs at least 6 months in full. Choose an earlier start in the settings."
    )
  }
}

struct FadingMarkdownTests {
  @Test func aTableOfTheAlbumsAndTheNotes() {
    let markdown = FadingMarkdown(limit: 1, timeZone: .gmt, locale: Locale(identifier: "en_US"))
      .format(fading(albums: [album("A", artist: "X"), album("B")]))
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines.first == "# Albums added Jan 2020\u{2009}–\u{2009}Jun 2022")
    #expect(lines.contains { $0.contains("| Half-Life") && $0.contains("Settles") })
    #expect(
      lines.contains {
        $0.contains("A") && $0.contains("1,234") && $0.contains("Mar 2021")
          && $0.contains("Halfway in about 4 months (95% range 2 months to 8 months)")
          && $0.contains("Settles at about 20% of its start")
      })
    #expect(lines.contains("…and 1 more album."))
    #expect(lines.last?.hasPrefix("- ") == true)
  }
}
