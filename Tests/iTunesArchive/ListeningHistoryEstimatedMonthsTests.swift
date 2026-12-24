//
//  ListeningHistoryEstimatedMonthsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ListeningHistoryEstimatedMonthsTests {
  private static let pacific = TimeZone(identifier: "America/Los_Angeles") ?? .gmt
  private static let tokyo = TimeZone(identifier: "Asia/Tokyo") ?? .gmt

  private struct Row {
    var time: String
    var plays: Int
    var snapshot: Int
    var carried = false
  }

  private func make(
    added: String? = nil, snapshots: [String?], rows: [Row], in zone: TimeZone = .gmt
  ) throws -> ListeningHistory {
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: zone),
      songs: [
        ListeningHistory.Song(
          id: "0", name: "s", duration: 1000, artist: 0, album: 0,
          added: added.flatMap { $0.iso8601Date })
      ],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)],
      artists: ["Artist"], snapshotDates: snapshots.map { $0.flatMap { $0.iso8601Date } })
    for row in rows.sorted(by: { $0.time < $1.time }) {
      builder.append(
        date: try #require(row.time.iso8601Date), song: 0, plays: row.plays,
        snapshot: row.snapshot, carried: row.carried)
    }
    // The spread is even, so the shares are the time in each part. The weights of the half-life
    // have tests of their own.
    var history = builder.finish()
    history.undatedHalfLife = nil
    return history
  }

  private func estimates(_ year: YearMonths?) -> [Double] {
    year?.months.map(\.estimatedPlays) ?? []
  }

  @Test func aSpanInOneMonthPutsAllItsPlaysThere() throws {
    let history = try make(
      snapshots: ["2020-03-01T00:00:00Z", "2020-03-20T00:00:00Z"],
      rows: [Row(time: "2020-03-19T12:00:00Z", plays: 5, snapshot: 1)])
    let year = try #require(history.estimatedMonthsByYear().first)
    #expect(year.isEstimated && year.undated == 0)
    #expect(estimates(year)[2] == 4)
    #expect(year.months[2].plays == 1)
    #expect(estimates(year).reduce(0, +) == 4)
  }

  @Test func aSpanIsSpreadOverItsMonthsByTheTimeInEach() throws {
    // From the middle of January 31 to the middle of March 1: half a day of January, the 29 days of
    // February 2020 (a leap year) and half a day of March, 30 days in all.
    let history = try make(
      snapshots: ["2020-01-31T00:00:00Z", "2020-03-02T00:00:00Z"],
      rows: [Row(time: "2020-03-01T12:00:00Z", plays: 31, snapshot: 1)])
    let year = try #require(history.estimatedMonthsByYear().first)
    let values = estimates(year)
    #expect(abs(values[0] - 0.5) < 1e-9)
    #expect(abs(values[1] - 29) < 1e-9)
    #expect(abs(values[2] - 0.5) < 1e-9)
  }

  @Test func aSpanThatStartsInTheYearBeforeIsSplitAcrossTheYears() throws {
    let history = try make(
      snapshots: ["2019-12-21T00:00:00Z", "2020-01-11T00:00:00Z"],
      rows: [Row(time: "2020-01-10T12:00:00Z", plays: 21, snapshot: 1)])
    let years = history.estimatedMonthsByYear()
    #expect(years.map(\.year) == [2019, 2020])
    #expect(abs(estimates(years[0])[11] - 10.5) < 1e-9)
    #expect(abs(estimates(years[1])[0] - 9.5) < 1e-9)
  }

  @Test func aSpanThatEndsOnTheStartOfAMonthHasNothingInIt() throws {
    let history = try make(
      added: "2020-01-01T00:00:00Z", snapshots: ["2020-02-01T00:00:00Z"],
      rows: [Row(time: "2020-02-01T00:00:00Z", plays: 11, snapshot: 0)])
    let year = try #require(history.estimatedMonthsByYear().first)
    #expect(estimates(year)[0] == 10)
    #expect(estimates(year)[1] == 0 && year.months[1].plays == 1)
  }

  @Test func aRowWithNoSpanPutsItsPlaysInTheMonthOfItsDatedPlay() throws {
    let history = try make(
      snapshots: ["2020-05-01T00:00:00Z"],
      rows: [Row(time: "2020-04-10T00:00:00Z", plays: 4, snapshot: 0, carried: true)])
    let year = try #require(history.estimatedMonthsByYear().first)
    #expect(estimates(year)[3] == 3)
  }

  @Test func theMonthsOfEachYearAddUpToTheEstimateOfTheYear() throws {
    let history = try make(
      added: "2015-03-15T00:00:00Z",
      snapshots: ["2016-02-10T00:00:00Z", "2019-11-20T00:00:00Z", "2020-04-03T00:00:00Z"],
      rows: [
        Row(time: "2016-02-09T10:00:00Z", plays: 9, snapshot: 0),
        Row(time: "2019-11-19T10:00:00Z", plays: 400, snapshot: 1),
        Row(time: "2020-04-02T10:00:00Z", plays: 12, snapshot: 2),
      ], in: Self.pacific)
    let months = history.estimatedMonthsByYear()
    let years = history.estimatedYears().filter { $0.totalPlays > 0 }
    #expect(months.map(\.year) == years.map(\.year))
    for (month, year) in zip(months, years) {
      #expect(month.months.reduce(0) { $0 + $1.plays } == year.datedPlays)
      #expect(abs(month.estimatedPlays - year.estimatedPlays) < 1e-9 * max(1, year.estimatedPlays))
    }
    let total = months.reduce(0.0) {
      $0 + $1.estimatedPlays + Double($1.months.map(\.plays).reduce(0, +))
    }
    #expect(abs(total - Double(history.plays.reduce(0, +))) < 1e-9)
  }

  @Test func theMonthsFollowTheTimeZoneAndItsDaylightSaving() throws {
    // From February 29 at midnight in Los Angeles to April 1 at 7 in the morning. March has the
    // change to daylight saving, so it is 743 hours and not 744. With 774 hours and 774 undated
    // plays, each month has one play for each of its hours.
    let history = try make(
      added: "2020-02-29T08:00:00Z", snapshots: ["2020-04-02T00:00:00Z"],
      rows: [Row(time: "2020-04-01T14:00:00Z", plays: 775, snapshot: 0)], in: Self.pacific)
    let year = try #require(history.estimatedMonthsByYear().first)
    let values = estimates(year)
    #expect(abs(values[1] - 24) < 1e-9)
    #expect(abs(values[2] - 743) < 1e-9)
    #expect(abs(values[3] - 7) < 1e-9)
  }

  @Test func theMonthThatIsNotOverIsMarked() throws {
    let history = try make(
      snapshots: ["2026-03-01T00:00:00Z"],
      rows: [Row(time: "2026-03-01T00:00:00Z", plays: 1, snapshot: 0)])
    let now = try #require("2026-03-15T00:00:00Z".iso8601Date)
    let year = try #require(history.estimatedMonthsByYear(now: now).first)
    #expect(year.partialMonth == 3)
  }

  @Test func aHistoryWithNoPlaysHasNoMonths() {
    #expect(ListeningHistory(policy: .all(timeZone: .gmt)).estimatedMonthsByYear().isEmpty)
  }

  @Test func aMonthIsOfTheZoneOfThePolicy() throws {
    // 2020-01-31T20:00Z is February 1 in Tokyo.
    let history = try make(
      snapshots: ["2020-01-31T00:00:00Z"],
      rows: [Row(time: "2020-01-31T20:00:00Z", plays: 1, snapshot: 0)], in: Self.tokyo)
    let year = try #require(history.estimatedMonthsByYear().first)
    #expect(year.months[0].plays == 0 && year.months[1].plays == 1)
  }
}
