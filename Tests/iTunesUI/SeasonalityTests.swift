//
//  SeasonalityTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/23/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

private func monthStart(_ year: Int, _ month: Int) -> Date {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  return calendar.date(from: DateComponents(year: year, month: month)) ?? .now
}

private func seasonality(_ indices: [Double?]) -> Seasonality {
  Seasonality(
    months: indices.enumerated().map { offset, index in
      SeasonalMonth(
        month: offset + 1, index: index, years: index == nil ? 1 : 9,
        low: index.map { _ in 0.6 }, high: index.map { _ in 1.35 })
    }, first: monthStart(2015, 8), last: monthStart(2026, 5), measuredMonths: 116)
}

private let indices: [Double?] = [
  0.97, 0.83, 1.04, 1.14, 0.97, 0.96, 1.01, 0.78, 1.27, 1.27, 0.89, 0.87,
]

@MainActor
struct SeasonalityModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  /// A snapshot at the start of each month of 2020 through 2023, and in each month ten plays,
  /// or twenty in December.
  private func history(_ policy: ListeningPolicy) -> ListeningHistory {
    let snapshots = (0...48).map { monthStart(2020 + $0 / 12, $0 % 12 + 1) }
    var builder = ListeningHistory.Builder(
      policy: policy,
      songs: [ListeningHistory.Song(id: "0", name: "s", duration: 1000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)],
      artists: ["Artist"], snapshotDates: snapshots)
    for offset in 0..<48 {
      for play in 0..<(offset % 12 == 11 ? 20 : 10) {
        builder.append(
          date: snapshots[offset].addingTimeInterval(Double(play) * 86_400 + 43_200), song: 0,
          plays: 1, snapshot: offset + 1)
      }
    }
    return builder.finish()
  }

  @Test func showsTheTypicalYearOfAllTheHistory() async throws {
    // The typical year has the estimate, so they read all the history, whatever the start.
    let all = ListeningPolicy.all(timeZone: .gmt)
    let reader = StubReader()
    await reader.set(history(all), for: all)
    let model = SeasonalityModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    let seasons = try #require(model.seasonality)
    #expect(seasons.busiest?.month == 12 && seasons.isComplete)
    #expect(model.failure == nil)
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = SeasonalityModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    #expect(model.failure != nil && model.seasonality == nil)
  }
}

struct SeasonalityWordingTests {
  private let locale = Locale(identifier: "en_US")

  @Test func theTitleAndTheSummary() {
    let seasons = seasonality(indices)
    #expect(
      SeasonalityWording.title(of: seasons, timeZone: .gmt, locale: locale)
        == "Typical Year, Aug 2015\u{2009}–\u{2009}May 2026")
    #expect(
      SeasonalityWording.summary(of: seasons, locale: locale)
        == "September is the busiest month, 27% above the trend, and August the quietest, 22% below it."
    )
    #expect(SeasonalityWording.summary(of: seasonality(Array(repeating: nil, count: 12))) == nil)
  }

  @Test func aMonthAgainstTheTrend() {
    #expect(SeasonalityWording.difference(1.27, locale: locale) == "+27%")
    #expect(SeasonalityWording.difference(0.78, locale: locale) == "-22%")
    #expect(SeasonalityWording.againstTrend(1.27, locale: locale) == "27% above the trend")
    #expect(SeasonalityWording.againstTrend(0.78, locale: locale) == "22% below the trend")
    let month = seasonality(indices).months[8]
    #expect(SeasonalityWording.range(of: month, locale: locale) == "9 years, from -40% to +35%")
    let tooltip = SeasonalityContent.tooltip(
      for: "Sep", in: seasonality(indices), locale: locale)
    #expect(tooltip?.title == "September")
    #expect(tooltip?.lines == ["27% above the trend", "9 years, from -40% to +35%"])
  }

  @Test func theNotes() {
    #expect(SeasonalityWording.notes(of: seasonality(indices), locale: locale).count == 2)
    var some = indices
    some[11] = nil
    some[0] = nil
    let notes = SeasonalityWording.notes(of: seasonality(some), locale: locale)
    #expect(
      notes.last == "No bar for January and December: they are measured in fewer than 2 years.")
    #expect(
      notes[1].hasPrefix(
        "Only 116 months are measured: those with snapshots no more than 35 days apart"))
  }

  @Test func theAxisIsTheSameAboveAndBelow() {
    #expect(abs(SeasonalityContent.axisEnd(of: seasonality(indices)) - 0.3) < 1e-9)
    #expect(SeasonalityContent.axisEnd(of: seasonality(Array(repeating: 1, count: 12))) == 0.1)
  }
}

struct SeasonalityMarkdownTests {
  @Test func theTitleTheTableAndTheNotes() {
    let markdown = SeasonalityMarkdown(timeZone: .gmt, locale: Locale(identifier: "en_US"))
      .format(seasonality(indices))
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines.first == "# Typical Year, Aug 2015\u{2009}–\u{2009}May 2026")
    #expect(lines.contains { $0.contains("Against Trend") && $0.contains("Years") })
    #expect(
      lines.contains {
        $0.contains("September") && $0.contains("+27%") && $0.contains("9")
          && $0.contains("-40%") && $0.contains("+35%")
      })
    #expect(lines.last?.hasPrefix("- ") == true)
  }

  @Test func noTypicalYearSaysWhy() {
    let markdown = SeasonalityMarkdown(timeZone: .gmt, locale: Locale(identifier: "en_US"))
      .format(seasonality(Array(repeating: nil, count: 12)))
    #expect(!markdown.contains("|"))
    #expect(markdown.contains("A month of the year needs the twelve months around it"))
  }
}
