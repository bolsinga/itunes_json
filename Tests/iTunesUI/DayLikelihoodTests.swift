//
//  DayLikelihoodTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

/// How much more likely than usual kinds of day are (RFC 0008, Step 4): the model, the words and
/// the Markdown.
@MainActor
struct DayLikelihoodTests {
  private let policy = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let english = Locale(identifier: "en_US")
  private let now = "2030-01-01T00:00:00Z".iso8601Date ?? .now

  /// Daily snapshots from January 1, 2022 for 120 days, after one a month before whose
  /// gap hides plays, and artist 0 played on every Saturday and every fifth other day.
  private func plays() throws -> ListeningHistory {
    let start = 1_640_995_200.0  // Saturday, January 1, 2022.
    let snapshots =
      [try #require("2021-12-01T12:00:00Z".iso8601Date)]
      + (0..<120).map { Date(timeIntervalSince1970: start + Double($0) * 86_400) }
    var builder = ListeningHistory.Builder(
      policy: policy,
      songs: [ListeningHistory.Song(id: "1", name: "S", duration: 1000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)], artists: ["X"],
      snapshotDates: snapshots)
    // The month's gap hides plays: the play in it was one of 3, so the days start after it.
    builder.append(
      date: try #require("2021-12-15T12:00:00Z".iso8601Date), song: 0, plays: 3, snapshot: 1)
    for day in 1..<120 where day % 7 == 0 || day % 5 == 0 {
      builder.append(
        date: Date(timeIntervalSince1970: start + Double(day) * 86_400 + 3_600), song: 0,
        plays: 1, snapshot: day)
    }
    return builder.finish()
  }

  private func factor(_ factor: DayFactor, _ ratio: Double, _ range: ClosedRange<Double>)
    -> FactorLikelihood
  {
    FactorLikelihood(factor: factor, days: 52, played: 20, ratio: ratio, range: range)
  }

  private var likelihood: DayLikelihood {
    DayLikelihood(
      subject: .album, id: 1, title: "Kind of Blue", artist: "Miles Davis",
      window: DateInterval(
        start: "2026-01-01T00:00:00Z".iso8601Date ?? .now,
        end: "2027-01-01T00:00:00Z".iso8601Date ?? .now),
      days: 365, played: 91, level: 0.99,
      weekdays: (1...7).map {
        $0 == 7 ? factor(.weekday(7), 1.8, 1.2...2.6) : factor(.weekday($0), 0.9, 0.6...1.3)
      },
      lately: [factor(.afterPlay, 2.6, 2...3.4), factor(.afterQuiet, 0.4, 0.2...0.7)],
      grid: [
        DayGridCell(weekday: 7, month: 3, days: 5, played: 2),
        DayGridCell(weekday: 7, month: 4, days: 4, played: 0),
        DayGridCell(weekday: 1, month: 3, days: 4, played: 1),
      ])
  }

  // MARK: The model

  @Test func fitsTheDaysOfAnArtist() async throws {
    let reader = StubReader()
    await reader.set(try plays(), for: policy)
    let model = DayLikelihoodModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil, subject: .artist, index: 0, days: nil, now: now)
    let likelihood = try #require(model.likelihood)
    #expect(likelihood.title == "X" && likelihood.days == 91)
    #expect(likelihood.isFitted && likelihood.months.isEmpty)
    #expect(model.failure == nil)
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = DayLikelihoodModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil, subject: .artist, index: 0, days: nil)
    #expect(model.failure != nil && model.likelihood == nil)
  }

  // MARK: The words

  @Test func theWordsSayHowLikelyAndTheRange() {
    let saturday = likelihood.weekdays[6]
    let monday = likelihood.weekdays[1]
    #expect(DayLikelihoodWording.likely(saturday, locale: english) == "About 1.8× as likely")
    #expect(
      DayLikelihoodWording.likely(likelihood.lately[1], locale: english) == "About 40% as likely")
    #expect(
      DayLikelihoodWording.likely(monday, locale: english) == "Not clearly different, about 90%")
    #expect(
      DayLikelihoodWording.range(of: monday, level: 0.99, locale: english)
        == "99% range 60% to 1.3×")
    #expect(DayLikelihoodWording.name(of: .weekday(7), locale: english) == "Saturday")
    #expect(DayLikelihoodWording.name(of: .month(12), locale: english) == "December")
    #expect(
      DayLikelihoodWording.name(of: .afterQuiet, locale: english)
        == "After none in the 28 days before")
    #expect(
      DayLikelihoodWording.usual(of: likelihood, locale: english)
        == "A usual day: About 1 day in 4. On 91 of 365 days.")
  }

  @Test func theWeekdaysAreInTheOrderOfTheWeek() {
    let monday = DayLikelihoodSection.weekdays.factors(of: likelihood, firstWeekday: 2)
    #expect(monday.first?.factor == .weekday(2) && monday.last?.factor == .weekday(1))
  }

  @Test func tooFewDaysSaySo() {
    var few = likelihood
    few.days = 30
    #expect(
      DayLikelihoodWording.unavailable(few, locale: english)
        == "Only 30 days can be counted, and this needs 56 days.")
    #expect(DayLikelihoodWording.unavailable(likelihood, locale: english) == nil)
  }

  @Test func theGridSaysEachCellAndAddsThemUp() {
    let cell = DayGridCell(weekday: 7, month: 3, days: 5, played: 2)
    #expect(
      DayLikelihoodWording.cellName(weekday: cell.weekday, month: cell.month, locale: english)
        == "Saturday, March")
    #expect(DayLikelihoodWording.share(cell.share, locale: english) == "40%")
    #expect(DayLikelihoodWording.share(0, locale: english) == "0%")
    let saturdays = DayLikelihoodWording.total(of: likelihood, weekday: 7)
    #expect(saturdays.days == 9 && saturdays.played == 2)
    let march = DayLikelihoodWording.total(of: likelihood, month: 3)
    #expect(march.days == 9 && march.played == 3)
    #expect(DayLikelihoodSection.weekdays(firstWeekday: 2) == [2, 3, 4, 5, 6, 7, 1])
  }

  // MARK: The Markdown

  @Test func theMarkdownHasATableForEachList() {
    let markdown = DayLikelihoodMarkdown(timeZone: .gmt, locale: english).format(likelihood)
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# Kind of Blue (Miles Davis), Jan 1\u{2009}–\u{2009}Dec 31, 2026")
    #expect(lines.contains("## Weekdays"))
    #expect(!lines.contains("## Months"))
    #expect(lines.contains("## The Days Before"))
    #expect(lines.contains { $0.hasPrefix("| Saturday | On 20 of 52 days | About 1.8× as likely") })
    #expect(lines.contains { $0.hasPrefix("- The months need 1,095 days") })
    #expect(lines.contains("## By Weekday and Month"))
    #expect(lines.contains { $0.hasPrefix("| Sat |  |  | 40% | 0% |") })
    #expect(lines.contains { $0.hasPrefix("| All Weekdays |  |  | 33% | 0% |") })
  }
}
