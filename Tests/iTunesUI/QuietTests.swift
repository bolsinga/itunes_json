//
//  QuietTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

@MainActor
struct QuietModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2016)
  /// 2027-01-15.
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  /// Twelve albums added in March 2015, album i played for i + 1 months, and one played the same
  /// each month from before.
  private func history(_ policy: ListeningPolicy) throws -> ListeningHistory {
    let added = try #require("2015-03-05T00:00:00Z".iso8601Date)
    let before = try #require("2014-01-01T00:00:00Z".iso8601Date)
    var songs = (0..<12).map {
      ListeningHistory.Song(
        id: String($0), name: "S\($0)", duration: 1000, artist: 0, album: $0, added: added)
    }
    songs.append(
      ListeningHistory.Song(id: "x", name: "T", duration: 1000, artist: 1, album: 12, added: before)
    )
    var builder = ListeningHistory.Builder(
      policy: policy, songs: songs,
      albums: (0...12).map { ListeningHistory.Album(name: "A\($0)", owner: 0, compilation: false) },
      artists: ["Artist", "Other"], snapshotDates: [nil])
    var plays = [(String, Int)]()
    for year in 2015...2026 {
      for month in 1...12 {
        plays.append((String(format: "%04d-%02d-01T10:00:00Z", year, month), 12))
        let age = (year - 2015) * 12 + month - 3
        for album in 0..<12 where age >= 0 && age <= album {
          plays.append((String(format: "%04d-%02d-%02dT11:00:00Z", year, month, 10 + album), album))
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

  @Test func showsTheCurvesOfTheAlbumsAddedDuringTheMonths() async throws {
    let model = QuietModel(store: ListeningHistoryStore(reader: try await reader()))
    await model.load(policy: first, counts: nil, now: now)
    let quiet = try #require(model.quiet)
    #expect(quiet.albums == 12 && quiet.addedBefore == 1)
    #expect(quiet.curves.first?.quiet == 12)
    #expect(model.failure == nil)
  }

  @Test func theCurvesOfAnotherPolicyAreNotShownWhileItIsRead() async throws {
    let reader = try await reader()
    let model = QuietModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    let gate = Gate()
    await reader.hold(second, at: gate)
    let load = Task { await model.load(policy: second, counts: nil, now: now) }
    await gate.waitForArrival()
    #expect(model.quiet == nil)
    await gate.open()
    await load.value
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = QuietModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    #expect(model.failure != nil && model.quiet == nil)
  }
}

private func month(_ year: Int, _ month: Int) -> Date {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  return calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? .now
}

/// A curve that falls by a tenth of what is left each month, for `months` months.
private func curve(
  _ quietMonths: Int, months: Int = 30, median: Int? = 7, lower: Int? = 6, upper: Int? = 9
) -> QuietCurve {
  QuietCurve(
    quietMonths: quietMonths,
    points: (0..<months).map {
      let share = pow(0.9, Double($0))
      return QuietCurve.Point(
        months: $0, share: share, range: (share * 0.9)...min(1, share * 1.1), albums: 100 - $0)
    }, quiet: 80, median: median, medianLower: lower, medianUpper: upper)
}

private func quiet(
  curves: [QuietCurve] = [curve(3), curve(12, months: 14, median: nil, lower: nil, upper: nil)],
  addedBefore: Int = 0, neverPlayed: Int = 0, estimatedShare: Double = 0
) -> AlbumQuiet {
  AlbumQuiet(
    window: DateInterval(start: month(2020, 1), end: month(2022, 7)), level: 0.95, curves: curves,
    albums: 200, addedBefore: addedBefore, neverPlayed: neverPlayed,
    estimatedShare: estimatedShare)
}

struct QuietWordingTests {
  private let locale = Locale(identifier: "en_US")

  @Test func theNameOfACurve() {
    #expect(QuietWording.name(of: curve(3), locale: locale) == "Quiet for 3 months")
  }

  @Test func whenHalfWentQuiet() {
    #expect(
      QuietWording.summary(of: curve(3), level: 0.95, locale: locale)
        == "Half of your albums go 3 months without a play within 7 months of being added (95% range 6 months to 9 months)."
    )
    #expect(
      QuietWording.summary(of: curve(6, upper: nil), level: 0.95, locale: locale)
        == "Half of your albums go 6 months without a play within 7 months of being added (95% range 6 months or more)."
    )
  }

  @Test func fewerThanHalfWentQuiet() {
    let long = curve(12, months: 14, median: nil, lower: nil, upper: nil)
    #expect(
      QuietWording.summary(of: long, level: 0.95, locale: locale)
        == "After 13 months, 25% of your albums have not yet gone 12 months without a play.")
    #expect(
      QuietWording.summary(of: curve(12, months: 0, median: nil), level: 0.95, locale: locale)
        == nil)
  }

  @Test func theTableStopsWhereTheCurvesDo() {
    #expect(QuietWording.rows(of: quiet()) == [1, 3, 6, 12, 24])
    let short = curve(12, months: 14, median: nil)
    #expect(QuietWording.cell(short, months: 12, locale: locale) == "28%")
    #expect(QuietWording.cell(short, months: 24, locale: locale) == "—")
  }

  @Test func theTitleAndTooShort() {
    #expect(
      QuietWording.title(of: quiet(), timeZone: .gmt, locale: locale)
        == "Albums added Jan 2020\u{2009}–\u{2009}Jun 2022")
    #expect(
      QuietWording.tooShort(locale: locale)
        == "Following albums until they go quiet needs at least 12 months in full. Choose an earlier start in the settings."
    )
  }

  @Test func theNotesSayWhatIsFollowedAndLeftOut() {
    let notes = QuietWording.notes(
      for: quiet(addedBefore: 1, neverPlayed: 3, estimatedShare: 0.1), locale: locale)
    #expect(notes.first?.hasPrefix("Each curve follows the 200 albums added") == true)
    #expect(
      notes.contains { $0.contains("95 times in 100") && $0.contains("fewer than 10 albums") })
    #expect(
      notes.contains(
        "1 more album was added before these months, so whether it was already quiet is not seen."))
    #expect(notes.contains("3 more albums added in these months were never played."))
    #expect(notes.contains { $0.hasPrefix("10% of these plays have no time") })
    #expect(QuietWording.notes(for: quiet(), locale: locale).count == 3)
    #expect(QuietWording.warning(for: quiet(estimatedShare: 0.1), locale: locale) == nil)
    #expect(QuietWording.warning(for: quiet(estimatedShare: 0.3), locale: locale) != nil)
  }
}

struct QuietMarkdownTests {
  @Test func theSummariesATableAndTheNotes() {
    let markdown = QuietMarkdown(timeZone: .gmt, locale: Locale(identifier: "en_US"))
      .format(quiet())
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines.first == "# Albums added Jan 2020\u{2009}–\u{2009}Jun 2022")
    #expect(lines.contains { $0.hasPrefix("- Half of your albums go 3 months") })
    #expect(
      lines.contains {
        $0.contains("Months after added") && $0.contains("Quiet for 3 months")
          && $0.contains("Quiet for 12 months")
      })
    #expect(lines.contains { $0.contains("24 months") && $0.contains("8%") && $0.contains("—") })
    #expect(lines.last?.hasPrefix("- ") == true)
  }
}
