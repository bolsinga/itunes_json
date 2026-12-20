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

private func trend(
  _ title: String, artist: String? = nil, _ perYear: Double, _ range: ClosedRange<Double>
) -> ItemTrend {
  ItemTrend(
    id: title.hashValue, title: title, artist: artist, first: year(2016), last: year(2025),
    periods: 10, plays: 1_234.4, perYear: perYear, range: range)
}

private func longRun(
  period: LongRunPeriod = .year, growing: [ItemTrend] = [], fading: [ItemTrend] = [],
  estimatedShare: Double = 0, unsure: (Int, Int) = (0, 0), tooFew: Int = 0, waitMonths: Int = 12
) -> LongRun {
  LongRun(
    subject: .artist, period: period, periods: (2015...2025).map(year), waitMonths: waitMonths,
    atLeast: 7, level: 0.99, estimatedShare: estimatedShare, growing: growing, fading: fading,
    unsureGrowing: unsure.0, unsureFading: unsure.1, tooFewPeriods: tooFew)
}

struct LongRunWordingTests {
  @Test func aGrowthSaysAtLeastSoMuchMore() {
    #expect(
      LongRunWording.words(for: trend("A", 1.3, 1.12...1.6), level: 0.99)
        == "At least 12% more each year, likely about 30% (99% range 12% to 60% more)")
    #expect(
      LongRunWording.words(for: trend("A", 1.3, 1.12...Double.infinity), level: 0.99)
        == "At least 12% more each year, likely about 30% (99% range 12% and up)")
  }

  @Test func aFadeSaysAtLeastSoMuchLess() {
    #expect(
      LongRunWording.words(for: trend("A", 0.7, 0.55...0.85), level: 0.99)
        == "At least 15% less each year, likely about 30% (99% range 15% to 45% less)")
  }

  @Test func theSpanIsYearsOrMonths() {
    #expect(LongRunWording.span(from: year(2016), to: year(2025), timeZone: .gmt) == "2016–2025")
    #expect(LongRunWording.span(from: year(2020), to: year(2020), timeZone: .gmt) == "2020")
    let july = DateInterval(
      start: "2016-07-01T00:00:00Z".iso8601Date ?? .now,
      end: "2017-01-01T00:00:00Z".iso8601Date ?? .now)
    let june = DateInterval(
      start: "2026-01-01T00:00:00Z".iso8601Date ?? .now,
      end: "2026-07-01T00:00:00Z".iso8601Date ?? .now)
    #expect(LongRunWording.span(from: july, to: june, timeZone: .gmt) == "Jul 2016 – Jun 2026")
  }

  @Test func theTitleNamesTheSubjectThePeriodAndTheYears() {
    #expect(LongRunWording.title(of: longRun(), timeZone: .gmt) == "Artists by year, 2015–2025")
  }

  @Test func theNotesCountTheUnsureAndTheTooFewOnlyWhenThereAreSome() {
    let none = LongRunWording.notes(for: longRun())
    #expect(!none.contains { $0.contains("not clearly enough") || $0.contains("to judge") })
    let some = LongRunWording.notes(for: longRun(unsure: (3, 4), tooFew: 5))
    #expect(some.contains("3 more grew, and 4 faded, but not clearly enough to be sure."))
    #expect(some.contains("5 more have fewer than 7 years to judge."))
  }

  @Test func theWaitIsSaid() {
    #expect(
      LongRunWording.wait(0, period: .year) == "the first full year after its first song was added")
    #expect(
      LongRunWording.wait(12, period: .halfYear).hasPrefix("the first half-year that starts a year")
    )
    #expect(LongRunWording.wait(24, period: .year).contains("2 years or more"))
    #expect(LongRunWording.wait(6, period: .year).contains("6 months or more"))
  }

  @Test func theEstimatedPlaysAreANoteOrAWarning() {
    #expect(LongRunWording.warning(for: longRun(estimatedShare: 0.1)) == nil)
    #expect(LongRunWording.notes(for: longRun(estimatedShare: 0.1)).last?.hasPrefix("10%") == true)
    #expect(LongRunWording.warning(for: longRun(estimatedShare: 0.4))?.hasPrefix("40%") == true)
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
      LongRunContent.waits.map(LongRunContent.name(ofWait:)) == [
        "None", "6 Months", "1 Year", "2 Years",
      ])
  }
}

struct LongRunMarkdownTests {
  @Test func eachListIsATableCutAtTheLimit() {
    let growing = [trend("A", artist: "Band", 1.3, 1.12...1.6), trend("B", 1.2, 1.05...1.4)]
    let lines = LongRunMarkdown(limit: 1, timeZone: .gmt).format(longRun(growing: growing))
      .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# Artists by year, 2015–2025")
    #expect(lines[2] == "## Grew")
    #expect(lines[4] == "| # | Name | Plays | From | Trend |")
    #expect(
      lines[6]
        == "| 1 | A (Band) | 1,234 | 2016–2025 | At least 12% more each year, likely about 30% (99% range 12% to 60% more) |"
    )
    #expect(lines[8] == "…and 1 more clearly grew.")
    #expect(lines[10] == "## Faded")
    #expect(lines[12] == "Nothing clearly faded.")
    #expect(
      lines[14]
        == "- Each year counts an artist's share of all your listening, so playing more music overall does not make everything grow."
    )
  }
}
