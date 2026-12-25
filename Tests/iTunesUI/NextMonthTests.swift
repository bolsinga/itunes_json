//
//  NextMonthTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

private func monthStart(_ offset: Int) -> Date {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  return calendar.date(from: DateComponents(year: 2020, month: 1 + offset)) ?? .now
}

private let bands = [
  MonthChanceBand(lower: 0, upper: 0.1, cases: 300, meanChance: 0.05, played: 0.04),
  MonthChanceBand(lower: 0.5, upper: 1, cases: 20, meanChance: 0.6, played: 0.5),
]

/// The chances of Dec 2026 of three albums, tested on 100 months.
private func sample(wins: Bool = true, subject: RankingSubject = .album) -> MonthChances {
  let album = subject == .album
  let items = [(0.62, 9), (0.3, 4), (0.08, 1)].enumerated().map { index, value in
    MonthChanceItem(
      id: index, title: album ? "A\(index)" : "X\(index)", artist: album ? "X\(index)" : nil,
      chance: value.0, monthsPlayed: value.1, lastMonth: monthStart(82 - index))
  }
  return MonthChances(
    subject: subject, month: monthStart(83), items: items,
    score: MonthChanceScore(
      months: 100, cases: 320, brier: wins ? 0.05 : 0.07, baseRateBrier: 0.07,
      lastMonthBrier: 0.065, yearShareBrier: 0.0625, bands: bands))
}

@MainActor
struct NextMonthModelTests {
  private let policy = ListeningPolicy.all(timeZone: .gmt)

  /// Album 0 is played in every month of 2020 through 2022.
  private func history() -> ListeningHistory {
    let snapshots = (0...36).map { monthStart($0) }
    var builder = ListeningHistory.Builder(
      policy: policy,
      songs: [ListeningHistory.Song(id: "0", name: "s", duration: 1000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)],
      artists: ["Artist"], snapshotDates: snapshots)
    for offset in 0..<36 {
      builder.append(
        date: snapshots[offset].addingTimeInterval(9 * 86_400), song: 0, plays: 1,
        snapshot: offset + 1)
    }
    return builder.finish()
  }

  @Test func showsTheChancesOfTheSubject() async throws {
    let reader = StubReader()
    await reader.set(history(), for: policy)
    let model = NextMonthModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil, subject: .album, now: monthStart(36))
    let chances = try #require(model.chances)
    #expect(chances.subject == .album && chances.month == monthStart(36))
    #expect(chances.items.map(\.title) == ["A"])
    #expect(model.failure == nil)
  }

  @Test func goingBackToASubjectShowsItsChancesAtOnce() async throws {
    let reader = StubReader()
    await reader.set(history(), for: policy)
    let model = NextMonthModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil, subject: .album, now: monthStart(36))
    let albums = try #require(model.chances)
    await model.load(policy: policy, counts: nil, subject: .artist, now: monthStart(36))
    #expect(model.chances?.subject == .artist)
    #expect(model.chances?.items.map(\.title) == ["Artist"])
    await model.load(policy: policy, counts: nil, subject: .album, now: monthStart(36))
    #expect(model.chances == albums)
  }

  @Test func theChancesOfAnotherPolicyAreNotShownWhileItIsRead() async throws {
    let reader = StubReader()
    await reader.set(history(), for: policy)
    let model = NextMonthModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil, subject: .album, now: monthStart(36))
    #expect(model.chances != nil)
    let other = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
    let gate = Gate()
    await reader.hold(other, at: gate)
    let load = Task {
      await model.load(policy: other, counts: nil, subject: .album, now: monthStart(36))
    }
    await gate.waitForArrival()
    #expect(model.chances == nil)
    await gate.open()
    await load.value
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = NextMonthModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil, subject: .artist, now: monthStart(36))
    #expect(model.failure != nil && model.chances == nil)
  }
}

struct NextMonthWordingTests {
  private let locale = Locale(identifier: "en_US")

  @Test func theTitleAndScoreSayTheMonthAndTheTest() {
    #expect(
      NextMonthWording.title(of: sample(), timeZone: .gmt, locale: locale)
        == "Albums likely to be played in Dec 2026")
    #expect(
      NextMonthWording.title(of: sample(subject: .artist), timeZone: .gmt, locale: locale)
        == "Artists likely to be played in Dec 2026")
    #expect(
      NextMonthWording.score(of: sample(), locale: locale)
        == "Tested month by month over 100 months of history, these chances scored 20% better than the best simple guess."
    )
    #expect(
      NextMonthWording.unavailable(for: sample(wins: false), locale: locale)
        == "Tested month by month over 100 months of history, these chances did no better than a simple guess, so they are not shown."
    )
  }

  @Test func anItemSaysItsChanceAndPlays() {
    let item = sample().items[0]
    #expect(NextMonthWording.chance(item.chance, locale: locale) == "62%")
    #expect(
      NextMonthWording.detail(of: item, timeZone: .gmt, locale: locale)
        == "Played in 9 of the last 12 months, the last in Nov 2026.")
    #expect(
      NextMonthWording.accessibilityValue(for: item, timeZone: .gmt, locale: locale)
        == "62% chance. Played in 9 of the last 12 months, the last in Nov 2026.")
  }

  @Test func theBandsSayHowOftenChancesCameTrue() {
    #expect(NextMonthWording.name(of: bands[0], locale: locale) == "Under 10%")
    #expect(NextMonthWording.name(of: bands[1], locale: locale) == "50% or more")
    #expect(
      NextMonthWording.name(
        of: MonthChanceBand(lower: 0.1, upper: 0.25, cases: 1, meanChance: 0.2, played: 0),
        locale: locale) == "10% to 25%")
    #expect(
      NextMonthWording.result(of: bands[1], locale: locale)
        == "Averaged 60%, and 50% were played.")
  }

  @Test func whyThereAreNoChances() {
    #expect(
      NextMonthWording.unavailable(
        for: MonthChances(subject: .album, month: nil), locale: locale)
        == "Chances need snapshots no more than 35 days apart in each of the 3 months before the month."
    )
    #expect(
      NextMonthWording.unavailable(
        for: MonthChances(subject: .album, month: monthStart(83)), locale: locale)
        == "Chances need at least 24 months, each with snapshots no more than 35 days apart in it and in the 3 months before it, to be tested."
    )
  }

  @Test func theMarkdownHasTheLikeliestAndTheBands() {
    let markdown = NextMonthMarkdown(limit: 2, timeZone: .gmt, locale: locale).format(sample())
    #expect(
      markdown.hasPrefix(
        "# Albums likely to be played in Dec 2026\n\nTested month by month over 100 months"))
    let rows = markdown.split(separator: "\n").filter { $0.hasPrefix("| ") }
    // The heading and two albums, then the heading and two bands.
    #expect(rows.count == 6)
    #expect(rows[0].contains("Chance") && rows[1].contains("62%") && rows[2].contains("30%"))
    #expect(markdown.contains("…and 1 more album."))
    #expect(markdown.contains("## How often earlier chances came true"))
    #expect(rows[4].contains("Under 10%") && rows[5].contains("50% or more"))
    #expect(markdown.contains("- A chance is of a dated play in the month"))
    let none = NextMonthMarkdown(limit: 2, timeZone: .gmt, locale: locale).format(
      sample(wins: false))
    #expect(
      none
        == "# Albums likely to be played in Dec 2026\n\n"
        + NextMonthWording.unavailable(for: sample(wins: false), locale: locale))
  }
}
