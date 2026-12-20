//
//  LongRunModelTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

@MainActor
struct LongRunModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2016)
  /// 2027-01-15.
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  /// Two artists, each played once on the first day of each month from 2015.
  private func history(_ policy: ListeningPolicy) throws -> ListeningHistory {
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
    for year in 2015...2026 {
      for month in 1...12 {
        for song in 0...1 {
          let time = String(format: "%04d-%02d-01T1%d:00:00Z", year, month, song)
          builder.append(date: try #require(time.iso8601Date), song: song, plays: 1, snapshot: 0)
        }
      }
    }
    return builder.finish()
  }

  private func reader() async throws -> StubReader {
    let reader = StubReader()
    await reader.set(try history(first), for: first)
    return reader
  }

  @Test func showsTheTrendsOfTheCompletePeriods() async throws {
    let model = LongRunModel(store: ListeningHistoryStore(reader: try await reader()))
    await model.load(
      policy: first, counts: nil, subject: .artist, period: .year, waitMonths: 0, atLeast: 7,
      now: now)
    let longRun = try #require(model.longRun)
    #expect(longRun.periods.count == 12 && !longRun.isTooShort)
    // Both are played the same each year, so neither grows or fades.
    #expect(longRun.growing.isEmpty && longRun.fading.isEmpty)
    #expect(model.failure == nil)
  }

  @Test func anotherPeriodOrWaitIsWorkedOutFromTheHistoryThatIsThere() async throws {
    let reader = try await reader()
    let model = LongRunModel(store: ListeningHistoryStore(reader: reader))
    await model.load(
      policy: first, counts: nil, subject: .artist, period: .year, waitMonths: 0, atLeast: 7,
      now: now)
    await model.load(
      policy: first, counts: nil, subject: .album, period: .halfYear, waitMonths: 6, atLeast: 10,
      now: now)
    #expect(model.longRun?.period == .halfYear && model.longRun?.atLeast == 10)
    #expect(model.longRun?.waitMonths == 6 && model.longRun?.subject == .album)
    #expect(await reader.asked == [first])
  }

  @Test func theTrendsOfAnotherPolicyAreNotShownWhileItIsRead() async throws {
    let reader = try await reader()
    let model = LongRunModel(store: ListeningHistoryStore(reader: reader))
    await model.load(
      policy: first, counts: nil, subject: .artist, period: .year, waitMonths: 0, atLeast: 7,
      now: now)
    let gate = Gate()
    await reader.hold(second, at: gate)
    let load = Task {
      await model.load(
        policy: second, counts: nil, subject: .artist, period: .year, waitMonths: 0, atLeast: 7,
        now: now)
    }
    await gate.waitForArrival()
    #expect(model.longRun == nil)
    await gate.open()
    await load.value
  }

  @Test func aLoadThatIsNotTheLastDoesNotShowItsResult() async throws {
    let reader = try await reader()
    await reader.set(try history(second), for: second)
    let gate = Gate()
    await reader.hold(first, at: gate)
    let model = LongRunModel(store: ListeningHistoryStore(reader: reader))
    let stale = Task {
      await model.load(
        policy: first, counts: nil, subject: .artist, period: .year, waitMonths: 0, atLeast: 7,
        now: now)
    }
    await gate.waitForArrival()
    await model.load(
      policy: second, counts: nil, subject: .album, period: .year, waitMonths: 0, atLeast: 7,
      now: now)
    #expect(model.longRun?.subject == .album)
    await gate.open()
    await stale.value
    #expect(model.longRun?.subject == .album)
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = LongRunModel(store: ListeningHistoryStore(reader: reader))
    await model.load(
      policy: first, counts: nil, subject: .artist, period: .year, waitMonths: 0, atLeast: 7,
      now: now)
    #expect(model.failure != nil && model.longRun == nil)
  }
}

private func year(_ year: Int) -> DateInterval {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? .now
  let end = calendar.date(from: DateComponents(year: year + 1, month: 1, day: 1)) ?? .now
  return DateInterval(start: start, end: end)
}

/// A trend from 2016 whose line goes from `from` to `to`.
private func trend(
  _ title: String, artist: String? = nil, _ perYear: Double, _ range: ClosedRange<Double>,
  from: Double = 0.1, to: Double = 0.035
) -> ItemTrend {
  ItemTrend(
    id: title.hashValue, title: title, artist: artist, first: year(2016), last: year(2025),
    periods: 10, plays: 1_234.4, perYear: perYear, range: range, shares: [nil, from, nil, to],
    fitted: [nil, from, nil, to])
}

private func longRun(
  period: LongRunPeriod = .year, growing: [ItemTrend] = [], fading: [ItemTrend] = [],
  estimatedShare: Double = 0, unsure: (Int, Int) = (0, 0), tooFew: Int = 0, waitMonths: Int = 12,
  alignment: LongRunAlignment = .month(1), tooSparse: Int = 0
) -> LongRun {
  LongRun(
    subject: .artist, period: period, alignment: alignment, periods: (2015...2025).map(year),
    waitMonths: waitMonths,
    atLeast: 7, level: 0.99, estimatedShare: estimatedShare, growing: growing, fading: fading,
    unsureGrowing: unsure.0, unsureFading: unsure.1, tooFewPeriods: tooFew, tooSparse: tooSparse)
}

struct LongRunWordingTests {
  private let locale = Locale(identifier: "en_US")

  @Test func aDriftAwaySaysHowMuchOfItsShareIsLeft() {
    #expect(
      LongRunWording.drift(for: trend("A", 0.7, 0.55...0.85), timeZone: .gmt, locale: locale)
        == "Down to about 35% of the share it had in 2016")
    #expect(
      LongRunWording.drift(
        for: trend("A", 0.3, 0.2...0.5, from: 0.5, to: 0.001), timeZone: .gmt, locale: locale)
        == "Down to about <1% of the share it had in 2016")
  }

  @Test func aDriftTowardSaysHowManyTimesItsShare() {
    #expect(
      LongRunWording.drift(
        for: trend("A", 1.3, 1.12...1.6, from: 0.01, to: 0.042), timeZone: .gmt, locale: locale)
        == "Up to about 4.2× the share it had in 2016")
    #expect(
      LongRunWording.drift(
        for: trend("A", 1.6, 1.3...2, from: 0.01, to: 0.15), timeZone: .gmt, locale: locale)
        == "Up to about 15× the share it had in 2016")
  }

  @Test func theDriftEachYearHasItsRange() {
    #expect(
      LongRunWording.words(for: trend("A", 1.3, 1.12...1.6), level: 0.99, locale: locale)
        == "About 30% more each year (99% range 12% to 60% more)")
    #expect(
      LongRunWording.words(
        for: trend("A", 1.3, 1.12...Double.infinity), level: 0.99, locale: locale)
        == "About 30% more each year (99% range 12% more and up)")
    #expect(
      LongRunWording.words(for: trend("A", 0.7, 0.55...0.85), level: 0.99, locale: locale)
        == "About 30% less each year (99% range 15% to 45% less)")
    #expect(
      LongRunWording.detail(
        for: trend("A", 0.7, 0.55...0.85), level: 0.99, timeZone: .gmt, locale: locale)
        == "Down to about 35% of the share it had in 2016 (about 30% less each year, 99% range 15% to 45% less)"
    )
  }

  @Test func theListsAreDriftedAwayAndToward() {
    #expect(LongRunWording.heading(growing: false, locale: locale) == "Drifted Away")
    #expect(LongRunWording.heading(growing: true, locale: locale) == "Drifted Toward")
    #expect(
      LongRunWording.nothing(growing: false, subject: .album, locale: locale)
        == "No album clearly drifted away.")
    #expect(
      LongRunWording.more(2, growing: true, locale: locale) == "…and 2 more clearly drifted toward."
    )
  }

  @Test func theSpanIsYearsOrMonths() {
    #expect(
      LongRunWording.span(from: year(2016), to: year(2025), timeZone: .gmt, locale: locale)
        == "2016\u{2009}–\u{2009}2025")
    #expect(
      LongRunWording.span(from: year(2020), to: year(2020), timeZone: .gmt, locale: locale)
        == "2020")
    let july = DateInterval(
      start: "2016-07-01T00:00:00Z".iso8601Date ?? .now,
      end: "2017-01-01T00:00:00Z".iso8601Date ?? .now)
    let june = DateInterval(
      start: "2026-01-01T00:00:00Z".iso8601Date ?? .now,
      end: "2026-07-01T00:00:00Z".iso8601Date ?? .now)
    #expect(
      LongRunWording.span(from: july, to: june, timeZone: .gmt, locale: locale)
        == "Jul 2016\u{2009}–\u{2009}Jun 2026")
    // Periods back from the latest show their days, and the last is the day before the end.
    let first = DateInterval(
      start: "2015-12-19T00:00:00Z".iso8601Date ?? .now,
      end: "2016-06-19T00:00:00Z".iso8601Date ?? .now)
    let last = DateInterval(
      start: "2026-06-19T00:00:00Z".iso8601Date ?? .now,
      end: "2026-12-19T00:00:00Z".iso8601Date ?? .now)
    #expect(
      LongRunWording.span(from: first, to: last, timeZone: .gmt, locale: locale)
        == "Dec 19, 2015\u{2009}–\u{2009}Dec 18, 2026")
  }

  @Test func periodsBackFromTheLatestAreANote() {
    let note =
      "The years are counted back from the latest snapshot, so your latest listening is in."
    #expect(LongRunWording.notes(for: longRun(alignment: .latest), locale: locale).contains(note))
    #expect(
      !LongRunWording.notes(for: longRun(alignment: .month(1)), locale: locale).contains(note))
  }

  @Test func theTitleNamesTheSubjectThePeriodAndTheYears() {
    #expect(
      LongRunWording.title(of: longRun(), timeZone: .gmt, locale: locale)
        == "Artists by year, 2015\u{2009}–\u{2009}2025")
  }

  @Test func theNotesCountTheUnsureAndTheTooFewOnlyWhenThereAreSome() {
    let none = LongRunWording.notes(for: longRun(), locale: locale)
    #expect(!none.contains { $0.contains("not clearly enough") || $0.contains("to judge") })
    let some = LongRunWording.notes(for: longRun(unsure: (3, 4), tooFew: 5), locale: locale)
    #expect(
      some.contains(
        "You drifted toward 3 more artists and away from 4, but not clearly enough to be sure."))
    #expect(some.contains("5 more have fewer than 7 years to judge."))
    #expect(!some.contains { $0.contains("too few of their") })
    #expect(
      LongRunWording.notes(for: longRun(tooSparse: 2), locale: locale).contains(
        "2 more were played in too few of their years to show a trend."))
  }

  @Test func theWaitIsSaid() {
    #expect(
      LongRunWording.wait(0, period: .year, locale: locale)
        == "the first full year after its first song was added")
    #expect(
      LongRunWording.wait(12, period: .halfYear, locale: locale).hasPrefix(
        "the first half-year that starts a year")
    )
    #expect(LongRunWording.wait(24, period: .year, locale: locale).contains("2 years or more"))
    #expect(LongRunWording.wait(6, period: .year, locale: locale).contains("6 months or more"))
  }

  @Test func theEstimatedPlaysAreANoteOrAWarning() {
    #expect(LongRunWording.warning(for: longRun(estimatedShare: 0.1), locale: locale) == nil)
    #expect(
      LongRunWording.notes(for: longRun(estimatedShare: 0.1), locale: locale).last?.hasPrefix("10%")
        == true)
    #expect(
      LongRunWording.warning(for: longRun(estimatedShare: 0.4), locale: locale)?.hasPrefix("40%")
        == true)
  }
}

@MainActor
struct LongRunContentTests {
  @Test func storedValuesAreOnesThatAreOffered() {
    #expect(LongRunContent.validPeriod("halfYear") == .halfYear)
    #expect(LongRunContent.validPeriod("decade") == .year)
    #expect(LongRunContent.validWait(6) == 6 && LongRunContent.validWait(3) == 12)
    #expect(LongRunContent.validAtLeast(10) == 10 && LongRunContent.validAtLeast(5) == 7)
    // A history of 11 years cannot have 12, so it has the most that fits.
    #expect(LongRunContent.validAtLeast(12, periods: 11) == 10)
    #expect(LongRunContent.validAtLeast(12, periods: 23) == 12)
    #expect(LongRunContent.validAtLeast(8, periods: 5) == 7)
    #expect(LongRunContent.atLeasts(fitting: 11) == [7, 8, 10])
    #expect(LongRunContent.atLeasts(fitting: 3) == [7])
    #expect(LongRunContent.atLeasts(fitting: nil) == [7, 8, 10, 12])
    #expect(LongRunContent.validLimit(40) == 40 && LongRunContent.validLimit(5) == 10)
  }

  @Test func theWaitsAreNamed() {
    #expect(
      LongRunContent.waits.map {
        LongRunContent.name(ofWait: $0, locale: Locale(identifier: "en_US"))
      } == [
        "None", "6 Months", "1 Year", "2 Years",
      ])
  }
}

struct LongRunMarkdownTests {
  @Test func eachListIsATableCutAtTheLimit() {
    let growing = [
      trend("A", artist: "Band", 1.3, 1.12...1.6, from: 0.01, to: 0.042),
      trend("B", 1.2, 1.05...1.4, from: 0.01, to: 0.02),
    ]
    let lines = LongRunMarkdown(limit: 1, timeZone: .gmt, locale: Locale(identifier: "en_US"))
      .format(longRun(growing: growing))
      .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# Artists by year, 2015\u{2009}–\u{2009}2025")
    #expect(lines[2] == "## Drifted Away")
    #expect(lines[4] == "No artist clearly drifted away.")
    #expect(lines[6] == "## Drifted Toward")
    #expect(lines[8] == "| # | Name | Plays | From | Drift |")
    #expect(
      lines[10]
        == "| 1 | A (Band) | 1,234 | 2016\u{2009}–\u{2009}2025 | Up to about 4.2× the share it had in 2016 (about 30% more each year, 99% range 12% to 60% more) |"
    )
    #expect(lines[12] == "…and 1 more clearly drifted toward.")
    #expect(
      lines[14]
        == "- Each year counts an artist’s share of all your listening, so playing more music overall is not drifting toward everything."
    )
  }
}

@MainActor
struct ShareSparklineTests {
  @Test func aLineBreaksWhereThereIsNoValue() {
    let runs = ShareSparkline.runs([nil, 1, 2, nil, 3, nil])
    #expect(runs.map { $0.map(\.index) } == [[1, 2], [4]])
    #expect(runs.map { $0.map(\.value) } == [[1, 2], [3]])
    #expect(ShareSparkline.runs([nil, nil]).isEmpty)
  }

  @Test func theTopIsTheHighestOfEitherLine() {
    #expect(ShareSparkline.top([0.1, nil, 0.3], [0.2, 0.4, nil]) == 0.4)
    #expect(ShareSparkline.top([nil], [nil]) == 0)
  }
}
