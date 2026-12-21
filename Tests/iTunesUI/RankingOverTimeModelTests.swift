//
//  RankingOverTimeModelTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

@MainActor
struct RankingOverTimeModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2020)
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
    ("2023-12-06T10:00:00Z", 0), ("2023-12-06T11:00:00Z", 0), ("2023-12-07T11:00:00Z", 1),
    ("2025-12-06T10:00:00Z", 1),
  ]

  private func reader() async throws -> StubReader {
    let reader = StubReader()
    await reader.set(try history(first, rows), for: first)
    return reader
  }

  @Test func showsTheRankingOfTheMostPlayed() async throws {
    let model = RankingOverTimeModel(store: ListeningHistoryStore(reader: try await reader()))
    await model.load(policy: first, counts: nil, subject: .artist, limit: 5, now: now)
    let ranking = try #require(model.ranking)
    // Both have 2 plays, so the title orders them.
    #expect(ranking.items.map(\.title) == ["Artist", "Other"])
    #expect(ranking.periods.map(\.year) == [2023, 2024, 2025])
    #expect(model.failure == nil)
  }

  @Test func theMonthsOfAYearAreRankedAmongThePlaysOfEachMonth() async throws {
    let model = RankingOverTimeModel(store: ListeningHistoryStore(reader: try await reader()))
    await model.load(
      policy: first, counts: nil, subject: .artist, limit: 5, scope: .months(year: 2023), now: now)
    let ranking = try #require(model.ranking)
    #expect(ranking.scope == .months(year: 2023))
    #expect(ranking.periods.map(\.month) == (1...12).map { $0 })
    #expect(model.years == [2023, 2025])
    // Artist has 2 of the 3 plays of December, and Other 1.
    #expect(ranking.items.map(\.title) == ["Artist", "Other"])
    #expect(ranking.items[0].ranks.last?.rank == 1)
    #expect(ranking.items[1].ranks.last?.rank == 2)
  }

  @Test func aYearWithNoPlaysShowsTheNewestYearThatHasThem() async throws {
    let model = RankingOverTimeModel(store: ListeningHistoryStore(reader: try await reader()))
    await model.load(
      policy: first, counts: nil, subject: .artist, limit: 5, scope: .months(year: 2024), now: now)
    #expect(model.ranking?.scope == .months(year: 2025))
  }

  @Test func noPlaysShowNoItems() async throws {
    let model = RankingOverTimeModel(store: ListeningHistoryStore(reader: StubReader()))
    await model.load(policy: first, counts: nil, subject: .artist, limit: 5, now: now)
    #expect(model.ranking?.items.isEmpty == true && model.years.isEmpty && model.failure == nil)
  }

  @Test func anotherSubjectOrLimitIsWorkedOutFromTheHistoryThatIsThere() async throws {
    let reader = try await reader()
    let model = RankingOverTimeModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, subject: .artist, limit: 5, now: now)
    await model.load(policy: first, counts: nil, subject: .album, limit: 1, now: now)
    #expect(model.ranking?.subject == .album && model.ranking?.items.count == 1)
    #expect(await reader.asked == [first])
    await model.load(policy: second, counts: nil, subject: .album, limit: 1, now: now)
    #expect(await reader.asked == [first, second])
  }

  @Test func theRankingOfAnotherPolicyIsNotShownWhileItIsRead() async throws {
    let reader = try await reader()
    let model = RankingOverTimeModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, subject: .artist, limit: 5, now: now)
    let gate = Gate()
    await reader.hold(second, at: gate)
    let load = Task {
      await model.load(policy: second, counts: nil, subject: .artist, limit: 5, now: now)
    }
    await gate.waitForArrival()
    #expect(model.ranking == nil)
    await gate.open()
    await load.value
  }

  @Test func aLoadThatIsNotTheLastDoesNotShowItsResult() async throws {
    let reader = try await reader()
    await reader.set(try history(second, [("2021-12-06T10:00:00Z", 0)]), for: second)
    let gate = Gate()
    await reader.hold(first, at: gate)
    let model = RankingOverTimeModel(store: ListeningHistoryStore(reader: reader))
    let stale = Task {
      await model.load(policy: first, counts: nil, subject: .artist, limit: 5, now: now)
    }
    await gate.waitForArrival()
    await model.load(policy: second, counts: nil, subject: .artist, limit: 5, now: now)
    #expect(model.ranking?.periods.map(\.year) == [2021])
    await gate.open()
    await stale.value
    #expect(model.ranking?.periods.map(\.year) == [2021])
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = RankingOverTimeModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, subject: .artist, limit: 5, now: now)
    #expect(model.failure != nil && model.ranking == nil)
  }
}

@MainActor
struct OverTimeContentTests {
  @Test func aStoredSubjectIsArtistsOrAlbums() {
    #expect(OverTimeContent.validSubject("album") == .album)
    #expect(OverTimeContent.validSubject("artist") == .artist)
    #expect(OverTimeContent.validSubject("song") == .artist)
    #expect(OverTimeContent.validSubject("") == .artist)
  }

  @Test func aStoredLimitIsOneThatIsOffered() {
    #expect(OverTimeContent.validLimit(10) == 10)
    #expect(OverTimeContent.validLimit(7) == 5)
    #expect(OverTimeContent.validLimit(0) == 5)
  }

  @Test func thePointerIsOnTheNearestDotThatIsCloseEnough() {
    let dots = [CGPoint(x: 10, y: 10), CGPoint(x: 40, y: 10), CGPoint(x: 42, y: 12)]
    #expect(OverTimeContent.nearest(to: CGPoint(x: 12, y: 10), among: dots, within: 14) == 0)
    #expect(OverTimeContent.nearest(to: CGPoint(x: 41, y: 11), among: dots, within: 14) == 1)
    #expect(OverTimeContent.nearest(to: CGPoint(x: 43, y: 12), among: dots, within: 14) == 2)
    #expect(OverTimeContent.nearest(to: CGPoint(x: 100, y: 100), among: dots, within: 14) == nil)
    #expect(OverTimeContent.nearest(to: .zero, among: [], within: 14) == nil)
  }

  @Test func noTwoOfTheFirstTwentyFourLinesLookAlike() {
    let looks = (0..<24).map { OverTimeContent.look(at: $0) }
    #expect(Set(looks.map { [$0.colorSlot, $0.shapeSlot] }).count == 24)
    // The first eight have each their own color and shape, and are solid.
    #expect(Set(looks.prefix(8).map(\.colorSlot)).count == 8)
    #expect(Set(looks.prefix(8).map(\.shapeSlot)).count == 8)
    #expect(looks.prefix(8).allSatisfy { $0.dash.isEmpty })
    // Of 20 lines, the 8 after have a dashed line and the 4 after those a dotted one.
    #expect(Set(looks[8..<16].map(\.dash)).count == 1 && !looks[8].dash.isEmpty)
    #expect(looks[16].dash != looks[8].dash && !looks[16].dash.isEmpty)
  }

  @Test func aLineLooksTheSameWhateverTheLimitIs() {
    #expect(OverTimeContent.look(at: 3) == OverTimeContent.look(at: 3))
    #expect(OverTimeContent.look(at: 9).colorSlot == OverTimeContent.look(at: 1).colorSlot)
    #expect(OverTimeContent.look(at: 9).shapeSlot != OverTimeContent.look(at: 1).shapeSlot)
  }

  @Test func theLowestPlaceIsTwiceTheLimitAndAtLeastTen() {
    #expect(OverTimeContent.lowestPlace(for: 5) == 10)
    #expect(OverTimeContent.lowestPlace(for: 10) == 20)
    #expect(OverTimeContent.lowestPlace(for: 20) == 40)
  }

  @Test func theLegendSaysTheLowestPlaceOnlyWhenItIsBelowTheChart() {
    func item(_ ranks: [Int?]) -> RankedOverTime {
      RankedOverTime(
        id: 1, title: "A", artist: nil, totalPlays: 9,
        ranks: ranks.enumerated().map {
          PeriodRank(year: 2020 + $0.offset, rank: $0.element, plays: 1)
        })
    }
    // Five lines end at the tenth place.
    #expect(OverTimeContent.lowestPlaceBelowChart(of: item([1, 87, nil, 3]), limit: 5) == 87)
    #expect(OverTimeContent.lowestPlaceBelowChart(of: item([1, 10, nil]), limit: 5) == nil)
    #expect(OverTimeContent.lowestPlaceBelowChart(of: item([nil, nil]), limit: 5) == nil)
    #expect(OverTimeContent.lowestPlaceBelowChart(of: item([12, 3]), limit: 10) == nil)
  }

  @Test func theAxisHasEveryPlaceUpToTwentyAndThenEveryFifth() {
    #expect(OverTimeContent.axisPlaces(for: 5) == Array(1...10))
    #expect(OverTimeContent.axisPlaces(for: 10) == Array(1...20))
    #expect(OverTimeContent.axisPlaces(for: 20) == [1, 5, 10, 15, 20, 25, 30, 35, 40])
  }

  private func ranking(shares: [Double], partial: Int?) -> RankingOverTime {
    RankingOverTime(
      subject: .artist,
      periods: shares.enumerated().map {
        RankingPeriod(year: 2020 + $0.offset, undatedShare: $0.element)
      },
      items: [], partialPeriod: partial.map { RankingPeriod(year: $0, undatedShare: 0) })
  }

  @Test func theNotesNameTheYearsThatAreNotReliableAndTheYearThatIsNotOver() {
    let notes = OverTimeContent.notes(
      of: ranking(shares: [0.14, 0.01, 0.06, 0.049], partial: 2023))
    #expect(notes.count == 4)
    #expect(notes[1].hasPrefix("In 2020 and 2022, 5% or more"))
    #expect(notes[2].hasPrefix("When a song is played more than once between two snapshots"))
    #expect(notes[3] == "2023 is not over.")
  }

  @Test func aRangeWithNoUncertainYearAndNoPartialYearHasOnlyTheFirstNote() {
    #expect(OverTimeContent.notes(of: ranking(shares: [0.01, 0.02], partial: nil)).count == 1)
  }

  private func monthRanking(shares: [Double], partial: Int?) -> RankingOverTime {
    RankingOverTime(
      subject: .album, scope: .months(year: 2024),
      periods: shares.enumerated().map {
        RankingPeriod(year: 2024, month: $0.offset + 1, undatedShare: $0.element)
      },
      items: [],
      partialPeriod: partial.map { RankingPeriod(year: 2024, month: $0, undatedShare: 0) })
  }

  @Test func theNotesOfMonthsNameTheMonths() {
    let en = Locale(identifier: "en_US")
    let notes = OverTimeContent.notes(
      of: monthRanking(shares: [0.08, 0.01, 0.06], partial: 3), locale: en)
    #expect(notes[0].hasPrefix("Places are among all of the month"))
    #expect(notes[0].hasSuffix("most played of the year."))
    #expect(notes[1].hasPrefix("In January and March, 5% or more"))
    #expect(notes[3] == "March is not over.")
  }

  @Test func theTitleOfMonthsNamesTheYear() {
    let title = OverTimeContent.title(of: monthRanking(shares: [0], partial: nil), limit: 5)
    #expect(title == "The 5 most played albums of 2024, and where each stood in each month")
  }

  @Test func theTitleNamesTheSubjectTheLimitAndTheRange() {
    let title = OverTimeContent.title(of: ranking(shares: [0, 0, 0], partial: nil), limit: 10)
    #expect(
      title
        == "The 10 most played artists, 2020\u{2009}–\u{2009}2022, and where each stood in each year"
    )
  }
}

struct RankingMarkdownTests {
  @Test func eachItemIsARowWithItsPlaceAndPlaysInEachYear() {
    let ranking = RankingOverTime(
      subject: .artist,
      periods: [
        RankingPeriod(year: 2020, undatedShare: 0), RankingPeriod(year: 2021, undatedShare: 0),
      ],
      items: [
        RankedOverTime(
          id: 1, title: "Band", artist: nil, totalPlays: 12,
          ranks: [
            PeriodRank(year: 2020, rank: 1, plays: 9), PeriodRank(year: 2021, rank: nil, plays: 0),
          ]
        ),
        RankedOverTime(
          id: 2, title: "Album", artist: "Band", totalPlays: 3,
          ranks: [
            PeriodRank(year: 2020, rank: 4, plays: 1), PeriodRank(year: 2021, rank: 2, plays: 2),
          ]
        ),
      ], partialPeriod: nil)
    let lines = RankingMarkdown(title: "Most played").format(ranking)
      .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# Most played")
    #expect(lines[2].hasPrefix("Each year shows the place among all of the year"))
    #expect(lines[4] == "| Name | 2020 | 2021 | Total plays |")
    #expect(lines[5] == "|---|---:|---:|---:|")
    #expect(lines[6] == "| Band | #1 (9) | – | 12 |")
    #expect(lines[7] == "| Album (Band) | #4 (1) | #2 (2) | 3 |")
  }

  @Test func theColumnsOfMonthsAreTheNamesOfTheMonths() {
    let ranking = RankingOverTime(
      subject: .artist, scope: .months(year: 2024),
      periods: [
        RankingPeriod(year: 2024, month: 1, undatedShare: 0),
        RankingPeriod(year: 2024, month: 2, undatedShare: 0),
      ],
      items: [
        RankedOverTime(
          id: 1, title: "Band", artist: nil, totalPlays: 5,
          ranks: [
            PeriodRank(year: 2024, month: 1, rank: 2, plays: 5),
            PeriodRank(year: 2024, month: 2, rank: nil, plays: 0),
          ])
      ], partialPeriod: nil)
    let lines = RankingMarkdown(title: "T", locale: Locale(identifier: "en_US")).format(ranking)
      .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[2].hasPrefix("Each month shows the place among all of the month"))
    #expect(lines[4] == "| Name | January | February | Total plays |")
    #expect(lines[6] == "| Band | #2 (5) | – | 5 |")
  }

  @Test func noItemsIsOnlyTheHeading() {
    let empty = RankingOverTime(subject: .artist, periods: [], items: [], partialPeriod: nil)
    #expect(RankingMarkdown(title: "T").format(empty) == "# T")
  }
}
