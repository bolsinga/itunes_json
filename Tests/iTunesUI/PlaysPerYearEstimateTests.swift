//
//  PlaysPerYearEstimateTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

@MainActor
struct PlaysPerYearEstimateTests {
  private let all = ListeningPolicy.all(timeZone: .gmt)

  /// A history with song added in 2004 whose first snapshot, in 2006, has 5 plays, the last of
  /// them in 2006, and one dated play in 2007.
  private func history() throws -> ListeningHistory {
    var builder = ListeningHistory.Builder(
      policy: all,
      songs: [
        ListeningHistory.Song(
          id: "1", name: "S", duration: 1000, artist: 0, album: 0,
          added: "2004-07-01T00:00:00Z".iso8601Date)
      ],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)],
      artists: ["Artist"],
      snapshotDates: ["2006-03-10T00:00:00Z".iso8601Date, "2007-03-10T00:00:00Z".iso8601Date])
    builder.append(
      date: try #require("2006-03-09T12:00:00Z".iso8601Date), song: 0, plays: 5, snapshot: 0)
    builder.append(
      date: try #require("2007-02-01T12:00:00Z".iso8601Date), song: 0, plays: 1, snapshot: 1)
    return builder.finish()
  }

  private func reader() async throws -> StubReader {
    let reader = StubReader()
    await reader.set(try history(), for: all)
    return reader
  }

  @Test func withoutTheEstimateTheYearsAreThoseOfTheArchive() async throws {
    let reader = try await reader()
    let model = PlaysPerYearModel(reader: reader)
    await model.load(timeZone: .gmt)
    #expect(model.estimates.isEmpty)
    // The stub has no plays per year, and the history is not read.
    #expect(model.years.isEmpty)
    #expect(await reader.asked.isEmpty)
  }

  @Test func theEstimateAddsTheYearsThatItSpreadsPlaysOverAndKeepsEveryPlay() async throws {
    let reader = try await reader()
    let model = PlaysPerYearModel(reader: reader)
    await model.load(timeZone: .gmt, estimate: true)
    #expect(model.years.map(\.year) == [2004, 2005, 2006, 2007])
    #expect(Set(model.estimates.keys) == [2004, 2005, 2006, 2007])
    let total = model.estimates.values.reduce(0.0) { $0 + $1.totalPlays }
    #expect(abs(total - 6) < 1e-9)
    #expect(model.estimates[2007]?.datedPlays == 1 && model.estimates[2006]?.datedPlays == 1)
    #expect(model.failure == nil)
  }

  @Test func theHistoryIsReadOnceForTheSameArchive() async throws {
    let reader = try await reader()
    let model = PlaysPerYearModel(reader: reader)
    await model.load(timeZone: .gmt, estimate: true)
    await model.load(timeZone: .gmt, estimate: true)
    #expect(await reader.asked == [all])
  }

  @Test func aFailureOfTheHistoryIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = PlaysPerYearModel(reader: reader)
    await model.load(timeZone: .gmt, estimate: true)
    #expect(model.failure != nil)
  }

  @Test func theYearsOfTheArchiveAndOfTheEstimateAreMergedOldestFirst() {
    let years = PlaysPerYearModel.merged(
      [YearPlays(year: 2006, plays: 4, playTime: 400, snapshots: 2)],
      with: [
        YearEstimate(
          year: 2005, datedPlays: 0, estimatedPlays: 1, datedPlayTime: 0, estimatedPlayTime: 10),
        YearEstimate(
          year: 2006, datedPlays: 1, estimatedPlays: 3, datedPlayTime: 100, estimatedPlayTime: 300),
      ])
    #expect(years.map(\.year) == [2005, 2006])
    #expect(years[0].plays == 0 && years[1].snapshots == 2)
  }

  private let estimates: [Int: YearEstimate] = [
    2005: YearEstimate(
      year: 2005, datedPlays: 60, estimatedPlays: 2100.4, datedPlayTime: 60_000,
      estimatedPlayTime: 2_100_400)
  ]
  private let english = Locale(identifier: "en_US")

  @Test func theTooltipOfAYearHasTheDatedAndTheEstimatedPlays() {
    let years = [YearPlays(year: 2005, plays: 5000, playTime: 1, snapshots: 1)]
    let tooltip = PlaysPerYearContent.playsTooltip(for: "2005", in: years, estimates: estimates)
    #expect(tooltip?.lines.prefix(2) == ["2,160 plays", "60 dated + 2,100 estimated"])
    #expect(tooltip?.lines.last?.hasPrefix("Play time: ") == true)
    // Without the estimate it is as it was.
    #expect(
      PlaysPerYearContent.playsTooltip(for: "2005", in: years)?.lines.first == "5,000 plays")
  }

  @Test func theMarkdownHasTheDatedAndTheEstimatedPlaysAndSaysItIsAnEstimate() {
    let years = [
      YearPlays(year: 2005, plays: 5000, playTime: 1, snapshots: 1),
      YearPlays(year: 2006, plays: 7, playTime: 7000, snapshots: 12),
    ]
    let text = years.formatted(
      .markdown(
        title: "Plays per year", locale: english, showsSnapshots: false, estimates: estimates))
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[2] == "| Year | Plays | Dated | Estimated | Play time |")
    #expect(lines[4].hasPrefix("| 2005 | 2,160 | 60 | 2,100 |"))
    // A year with no estimate has its plays as dated.
    #expect(lines[5].hasPrefix("| 2006 | 7 | 7 | 0 |"))
    #expect(lines.last?.hasPrefix("Estimated plays have no time: when a song is played") == true)
  }

  @Test func theEstimateIsOffToBeginWith() {
    #expect(ListeningSettings.defaultEstimatePlays == false)
    #expect(ListeningSettings.estimatePlaysKey == "reports.estimatePlays")
  }
}
