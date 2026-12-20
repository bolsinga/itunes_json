//
//  ChangesModelTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

@MainActor
struct ChangesModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2020)
  /// 2027-01-15.
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  private func history(_ policy: ListeningPolicy, _ rows: [(String, Int)]) throws
    -> ListeningHistory
  {
    var builder = ListeningHistory.Builder(
      policy: policy,
      songs: [
        ListeningHistory.Song(id: "1", name: "S", duration: 1000, artist: 0, album: 0),
        ListeningHistory.Song(id: "2", name: "T", duration: 1000, artist: 1, album: 1),
      ],
      albums: [
        ListeningHistory.Album(name: "A", owner: 0, compilation: false),
        ListeningHistory.Album(name: "B", owner: 1, compilation: false),
      ], artists: ["Artist", "Other"], snapshotDates: [nil])
    for (time, song) in rows {
      builder.append(date: try #require(time.iso8601Date), song: song, plays: 1, snapshot: 0)
    }
    return builder.finish()
  }

  private let rows = [
    ("2020-06-01T10:00:00Z", 0), ("2026-09-01T10:00:00Z", 0), ("2026-12-20T10:00:00Z", 1),
    ("2027-01-10T10:00:00Z", 1),
  ]

  private func reader() async throws -> StubReader {
    let reader = StubReader()
    await reader.set(try history(first, rows), for: first)
    return reader
  }

  @Test func showsTheChangesOfTheWindows() async throws {
    let model = ChangesModel(store: ListeningHistoryStore(reader: try await reader()))
    await model.load(policy: first, counts: nil, subject: .artist, days: 90, now: now)
    let changes = try #require(model.changes)
    #expect(changes.subject == .artist)
    #expect(changes.lately.duration == 90 * 86_400)
    #expect(
      changes.lately.end
        == now.addingTimeInterval(
          -now.timeIntervalSince1970.truncatingRemainder(dividingBy: 86_400)))
    #expect(!changes.isTruncated)
    #expect(changes.beforePlays == 1 && changes.latelyPlays == 2)
    #expect(model.failure == nil)
  }

  @Test func theWindowsCanEndWithAYear() async throws {
    let model = ChangesModel(store: ListeningHistoryStore(reader: try await reader()))
    let ending = ChangesContent.ending(ofYear: 2026, timeZone: .gmt)
    await model.load(
      policy: first, counts: nil, subject: .artist, days: 30, ending: ending, now: now)
    #expect(model.changes?.lately.end == "2027-01-01T00:00:00Z".iso8601Date)
    #expect(model.years == [2020, 2026, 2027])
  }

  @Test func theBaselineCanBeAYearEarlier() async throws {
    let model = ChangesModel(store: ListeningHistoryStore(reader: try await reader()))
    await model.load(
      policy: first, counts: nil, subject: .artist, days: 30, against: .yearEarlier, now: now)
    let changes = try #require(model.changes)
    #expect(changes.baseline == .yearEarlier)
    #expect(changes.before.end == "2026-01-15T00:00:00Z".iso8601Date)
  }

  @Test func windowsBeforeTheStartOfTheHistoryAreTruncated() async throws {
    let reader = StubReader()
    let late = ListeningPolicy(timeZone: .gmt, sinceYear: 2026)
    await reader.set(try history(late, rows), for: late)
    let model = ChangesModel(store: ListeningHistoryStore(reader: reader))
    // The windows go back 600 days, to before 2026.
    await model.load(policy: late, counts: nil, subject: .artist, days: 300, now: now)
    #expect(model.changes?.isTruncated == true)
  }

  @Test func anotherSubjectOrWindowIsWorkedOutFromTheHistoryThatIsThere() async throws {
    let reader = try await reader()
    let model = ChangesModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, subject: .artist, days: 90, now: now)
    await model.load(policy: first, counts: nil, subject: .album, days: 30, now: now)
    #expect(model.changes?.subject == .album && model.changes?.lately.duration == 30 * 86_400)
    #expect(await reader.asked == [first])
    await model.load(policy: second, counts: nil, subject: .album, days: 30, now: now)
    #expect(await reader.asked == [first, second])
  }

  @Test func theChangesOfAnotherPolicyAreNotShownWhileItIsRead() async throws {
    let reader = try await reader()
    let model = ChangesModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, subject: .artist, days: 90, now: now)
    let gate = Gate()
    await reader.hold(second, at: gate)
    let load = Task {
      await model.load(policy: second, counts: nil, subject: .artist, days: 90, now: now)
    }
    await gate.waitForArrival()
    #expect(model.changes == nil)
    await gate.open()
    await load.value
  }

  @Test func aLoadThatIsNotTheLastDoesNotShowItsResult() async throws {
    let reader = try await reader()
    await reader.set(try history(second, rows), for: second)
    let gate = Gate()
    await reader.hold(first, at: gate)
    let model = ChangesModel(store: ListeningHistoryStore(reader: reader))
    let stale = Task {
      await model.load(policy: first, counts: nil, subject: .artist, days: 90, now: now)
    }
    await gate.waitForArrival()
    await model.load(policy: second, counts: nil, subject: .album, days: 30, now: now)
    #expect(model.changes?.subject == .album)
    await gate.open()
    await stale.value
    #expect(model.changes?.subject == .album)
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = ChangesModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, subject: .artist, days: 90, now: now)
    #expect(model.failure != nil && model.changes == nil)
  }
}

private func change(
  _ title: String, artist: String? = nil, _ before: Double, _ lately: Double,
  _ ratio: Double, _ range: ClosedRange<Double>
) -> ItemChange {
  ItemChange(
    id: title.hashValue, title: title, artist: artist, before: before, lately: lately,
    ratio: ratio, range: range)
}

private func changes(
  rising: [ItemChange] = [], falling: [ItemChange] = [], estimatedShare: Double = 0,
  unsure: (Int, Int) = (0, 0)
) -> RisingAndFalling {
  // 2026-09-20 to 2026-12-19, against 2026-06-22 to 2026-09-20.
  let end = Date(timeIntervalSince1970: 1_797_638_400)
  return RisingAndFalling(
    subject: .album,
    before: DateInterval(start: end.addingTimeInterval(-180 * 86_400), duration: 90 * 86_400),
    lately: DateInterval(start: end.addingTimeInterval(-90 * 86_400), duration: 90 * 86_400),
    beforePlays: 100, latelyPlays: 100, estimatedShare: estimatedShare,
    prior: GammaPrior(shape: 1, rate: 1), level: 0.99, rising: rising, falling: falling,
    unsureRising: unsure.0, unsureFalling: unsure.1)
}

struct ChangesWordingTests {
  private let locale = Locale(identifier: "en_US")

  @Test func timesHaveOneDecimalBelowTen() {
    let times = RatioFormatStyle(locale: locale)
    #expect(1.42.formatted(times) == "1.4×")
    #expect(9.94.formatted(times) == "9.9×")
    #expect(12.4.formatted(times) == "12×")
    #expect(Double.infinity.formatted(times) == "no upper end")
  }

  @Test func aFallIsAPercent() {
    let percent = RoughPercentFormatStyle(locale: locale)
    #expect(0.4.formatted(percent) == "40%")
    #expect(0.004.formatted(percent) == "<1%")
  }

  @Test func playsAreWholeAndAFewAreNotHidden() {
    let plays = ApproximateCountFormatStyle(locale: locale)
    #expect(0.0.formatted(plays) == "0")
    #expect(0.3.formatted(plays) == "<1")
    #expect(0.6.formatted(plays) == "1")
    #expect(1_204.4.formatted(plays) == "1,204")
  }

  @Test func aRiseSaysAtLeast() {
    let words = ChangesWording.words(
      for: change("A", 10, 30, 2.1, 1.4...3.5), level: 0.99, locale: locale)
    #expect(words == "At least 1.4× as much, likely about 2.1× (99% range 1.4× to 3.5×)")
  }

  @Test func aRiseWithNoUpperEndSaysAndUp() {
    let words = ChangesWording.words(
      for: change("A", 0, 30, 20, 3...Double.infinity), level: 0.99, locale: locale)
    #expect(words == "At least 3.0× as much, likely about 20× (99% range 3.0× and up)")
  }

  @Test func aFallSaysAtMost() {
    let words = ChangesWording.words(
      for: change("A", 30, 10, 0.4, 0.2...0.6), level: 0.99, locale: locale)
    #expect(words == "At most 60% as much, likely about 40% (99% range 20% to 60%)")
  }

  @Test func theTitleNamesTheDaysOfBothWindows() {
    #expect(
      ChangesWording.title(of: changes(), timeZone: .gmt, locale: locale)
        == "Albums, Sep 20\u{2009}–\u{2009}Dec 18, 2026, against Jun 22\u{2009}–\u{2009}Sep 19, 2026"
    )
  }

  @Test func theEstimatedPlaysAreANoteOrAWarning() {
    let few = changes(estimatedShare: 0.02)
    #expect(ChangesWording.warning(for: few, locale: locale) == nil)
    #expect(!ChangesWording.notes(for: few, locale: locale).contains { $0.contains("estimated") })
    let some = changes(estimatedShare: 0.1)
    #expect(ChangesWording.warning(for: some, locale: locale) == nil)
    #expect(
      ChangesWording.notes(for: some, locale: locale).last?.hasPrefix("10% of these plays") == true)
    let many = changes(estimatedShare: 0.4)
    #expect(
      ChangesWording.warning(for: many, locale: locale)?.hasPrefix("40% of these plays") == true)
    #expect(!ChangesWording.notes(for: many, locale: locale).contains { $0.contains("estimated") })
  }

  @Test func theUnsureAreCountedOnlyWhenThereAreSome() {
    #expect(
      !ChangesWording.notes(for: changes(), locale: locale).contains {
        $0.contains("too few plays")
      }
    )
    #expect(
      ChangesWording.notes(for: changes(unsure: (3, 4)), locale: locale).contains {
        $0 == "3 more were played more, and 4 less, but with too few plays to be sure."
      })
  }

  @Test func theRestOfACutListIsCounted() {
    #expect(ChangesWording.more(0, rising: true, locale: locale) == nil)
    #expect(
      ChangesWording.more(5, rising: false, locale: locale)
        == "…and 5 more were clearly played less.")
  }

  @Test func germanFormatsTheNumbersAndDays() {
    let german = Locale(identifier: "de_DE")
    #expect(1.42.formatted(RatioFormatStyle(locale: german)).hasPrefix("1,4"))
    #expect(1_204.4.formatted(ApproximateCountFormatStyle(locale: german)) == "1.204")
    #expect(ChangesWording.title(of: changes(), timeZone: .gmt, locale: german).contains("Sept."))
  }
}

struct ChangeScaleTests {
  @Test func oneIsInTheMiddleAndTheEndsAreAnEighthAndEight() {
    #expect(ChangeScale.position(of: 1) == 0.5)
    #expect(ChangeScale.position(of: 0.125) == 0)
    #expect(ChangeScale.position(of: 8) == 1)
    #expect(abs(ChangeScale.position(of: 2) - (1 - ChangeScale.position(of: 0.5))) < 1e-12)
  }

  @Test func aRatioPastAnEndIsAtIt() {
    #expect(ChangeScale.position(of: 0) == 0)
    #expect(ChangeScale.position(of: 0.01) == 0)
    #expect(ChangeScale.position(of: 100) == 1)
    #expect(ChangeScale.position(of: .infinity) == 1)
  }

  @Test func theEndsAreDrawnInFromTheSides() {
    #expect(ChangeScale.x(of: 0.125, in: 220) == 10)
    #expect(ChangeScale.x(of: 1, in: 220) == 110)
    #expect(ChangeScale.x(of: 8, in: 220) == 210)
  }

  @Test func aRangePastAnEndIsClipped() {
    #expect(ChangeScale.clipped(0.5...2) == (false, false))
    #expect(ChangeScale.clipped(0.1...2) == (true, false))
    #expect(ChangeScale.clipped(2...Double.infinity) == (false, true))
  }
}

@MainActor
struct ChangesContentTests {
  @Test func storedValuesAreOnesThatAreOffered() {
    #expect(ChangesContent.validSubject("album") == .album)
    #expect(ChangesContent.validSubject("song") == .artist)
    #expect(ChangesContent.validDays(30) == 30)
    #expect(ChangesContent.validDays(7) == 90)
    #expect(ChangesContent.validLimit(40) == 40)
    #expect(ChangesContent.validLimit(5) == 10)
    #expect(ChangesContent.validBaseline("yearEarlier") == .yearEarlier)
    #expect(ChangesContent.validBaseline("week") == .daysBefore)
  }

  /// 2027-01-15.
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  @Test func theYearsToEndWithAreOverAndNewestFirst() {
    #expect(
      ChangesContent.endingYears(of: [2015, 2020, 2026, 2027], timeZone: .gmt, now: now)
        == [2026, 2020, 2015])
  }

  @Test func aStoredYearThatCannotBeChosenIsToday() {
    #expect(ChangesContent.validEndingYear(2020, among: [2026, 2020], timeZone: .gmt) == 2020)
    #expect(ChangesContent.validEndingYear(2019, among: [2026, 2020], timeZone: .gmt) == 0)
    // Before the history is read, a year that is over is kept, so it is not read as today first.
    #expect(ChangesContent.validEndingYear(2019, among: nil, timeZone: .gmt, now: now) == 2019)
    #expect(ChangesContent.validEndingYear(2027, among: nil, timeZone: .gmt, now: now) == 0)
    #expect(ChangesContent.validEndingYear(0, among: nil, timeZone: .gmt, now: now) == 0)
  }

  @Test func aYearEndsAtTheStartOfTheNext() {
    #expect(ChangesContent.ending(ofYear: 0, timeZone: .gmt) == nil)
    #expect(
      ChangesContent.ending(ofYear: 2025, timeZone: .gmt) == "2026-01-01T00:00:00Z".iso8601Date)
  }
}

struct ChangesMarkdownTests {
  @Test func eachListIsATableCutAtTheLimit() {
    let rising = [
      change("A", artist: "Band", 10, 30, 2.1, 1.4...3.5), change("B", 5, 20, 3, 1.2...7),
    ]
    let lines = ChangesMarkdown(limit: 1, timeZone: .gmt, locale: Locale(identifier: "en_US"))
      .format(changes(rising: rising))
      .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(
      lines[0]
        == "# Albums, Sep 20\u{2009}–\u{2009}Dec 18, 2026, against Jun 22\u{2009}–\u{2009}Sep 19, 2026"
    )
    #expect(lines[2] == "## Played More")
    #expect(lines[4] == "| # | Name | Before | Lately | Change |")
    #expect(
      lines[6]
        == "| 1 | A (Band) | 10 | 30 | At least 1.4× as much, likely about 2.1× (99% range 1.4× to 3.5×) |"
    )
    #expect(lines[8] == "…and 1 more were clearly played more.")
    #expect(lines[10] == "## Played Less")
    #expect(lines[12] == "Nothing was clearly played less.")
    #expect(lines[14].hasPrefix("- Plays are compared as a share of all your listening"))
  }

  @Test func aWarningIsUnderTheHeading() {
    let lines = ChangesMarkdown(limit: 10, timeZone: .gmt, locale: Locale(identifier: "en_US"))
      .format(changes(estimatedShare: 0.5))
      .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[2].hasPrefix("**50% of these plays have no time"))
  }
}
