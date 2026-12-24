//
//  ListeningHistoryEstimateTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ListeningHistoryEstimateTests {
  private static let tokyo = TimeZone(identifier: "Asia/Tokyo") ?? .gmt

  private struct Row {
    var time: String
    var plays: Int
    var snapshot: Int
    var song = 0
    var carried = false
  }

  /// A history of songs with the given dates added, the days of the snapshots and rows.
  private func make(
    added: [String?] = [nil], snapshots: [String?], rows: [Row], in zone: TimeZone = .gmt,
    duration: Int = 1000
  ) throws -> ListeningHistory {
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: zone),
      songs: added.enumerated().map {
        ListeningHistory.Song(
          id: String($0.offset), name: "s\($0.offset)", duration: duration, artist: 0, album: 0,
          added: $0.element.flatMap { $0.iso8601Date })
      },
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)],
      artists: ["Artist"], snapshotDates: snapshots.map { $0.flatMap { $0.iso8601Date } })
    for row in rows.sorted(by: { $0.time < $1.time }) {
      builder.append(
        date: try #require(row.time.iso8601Date), song: row.song, plays: row.plays,
        snapshot: row.snapshot, carried: row.carried)
    }
    // The spread is even, so the shares are the time in each part. The weights of the half-life
    // have tests of their own.
    var history = builder.finish()
    history.undatedHalfLife = nil
    return history
  }

  private func span(_ history: ListeningHistory, _ row: Int = 0) throws -> (String, String)? {
    history.undatedSpan(at: row).map {
      (
        $0.lowerBound.formatted(.iso8601), $0.upperBound.formatted(.iso8601)
      )
    }
  }

  @Test func theUndatedPlaysStartInTheMiddleOfTheDayOfTheSnapshotBefore() throws {
    let history = try make(
      snapshots: ["2020-01-10T00:00:00Z", "2020-03-10T00:00:00Z"],
      rows: [Row(time: "2020-03-09T12:00:00Z", plays: 3, snapshot: 1)])
    let result = try #require(try span(history))
    #expect(result.0 == "2020-01-10T12:00:00Z" && result.1 == "2020-03-09T12:00:00Z")
  }

  @Test func theLaterOfTheSnapshotAndTheDateAddedIsTheStart() throws {
    let rows = [Row(time: "2020-03-09T12:00:00Z", plays: 3, snapshot: 1)]
    let snapshots: [String?] = ["2020-01-10T00:00:00Z", "2020-03-10T00:00:00Z"]
    // Added after the snapshot before: the date added.
    let later = try make(added: ["2020-02-01T08:00:00Z"], snapshots: snapshots, rows: rows)
    #expect(try span(later)?.0 == "2020-02-01T08:00:00Z")
    // Added before it: the snapshot.
    let earlier = try make(added: ["2019-05-01T08:00:00Z"], snapshots: snapshots, rows: rows)
    #expect(try span(earlier)?.0 == "2020-01-10T12:00:00Z")
  }

  @Test func theFirstSnapshotStartsAtTheDateAddedAndHasNoSpanWithoutOne() throws {
    let rows = [Row(time: "2020-03-09T12:00:00Z", plays: 5, snapshot: 0)]
    let snapshots: [String?] = ["2020-03-10T00:00:00Z"]
    let added = try make(added: ["2015-06-01T00:00:00Z"], snapshots: snapshots, rows: rows)
    #expect(try span(added)?.0 == "2015-06-01T00:00:00Z")
    #expect(try span(make(snapshots: snapshots, rows: rows)) == nil)
  }

  @Test func aRowWithNoRoomCarriedOrSinglePlayHasNoSpan() throws {
    let snapshots: [String?] = ["2020-01-10T00:00:00Z", "2020-03-10T00:00:00Z"]
    // A play before the date added.
    let before = try make(
      added: ["2020-03-09T18:00:00Z"], snapshots: snapshots,
      rows: [Row(time: "2020-03-09T12:00:00Z", plays: 3, snapshot: 1)])
    #expect(try span(before) == nil)
    // A play before the middle of the day of the snapshot before it.
    let reset = try make(
      snapshots: snapshots, rows: [Row(time: "2020-01-10T06:00:00Z", plays: 3, snapshot: 1)])
    #expect(try span(reset) == nil)
    let carried = try make(
      snapshots: snapshots,
      rows: [Row(time: "2020-03-09T12:00:00Z", plays: 3, snapshot: 1, carried: true)])
    #expect(try span(carried) == nil)
    let one = try make(
      snapshots: snapshots, rows: [Row(time: "2020-03-09T12:00:00Z", plays: 1, snapshot: 1)])
    #expect(try span(one) == nil)
  }

  @Test func aSnapshotWithNoDateIsSkippedForTheOneBefore() throws {
    let history = try make(
      snapshots: ["2020-01-10T00:00:00Z", nil, "2020-03-10T00:00:00Z"],
      rows: [Row(time: "2020-03-09T12:00:00Z", plays: 3, snapshot: 2)])
    #expect(try span(history)?.0 == "2020-01-10T12:00:00Z")
  }

  @Test func theDaysOfSnapshotsAreTheDaysOfTheZoneOfThePolicy() throws {
    // The snapshot of January 10 is the middle of January 10 in Tokyo, which is 03:00 UTC.
    let history = try make(
      snapshots: ["2020-01-10T00:00:00Z", "2020-03-10T00:00:00Z"],
      rows: [Row(time: "2020-03-09T12:00:00Z", plays: 3, snapshot: 1)], in: Self.tokyo)
    #expect(try span(history)?.0 == "2020-01-10T03:00:00Z")
  }

  @Test func aRowSpreadsItsOtherPlaysOverTheYearsOfItsSpanInProportion() throws {
    // From December 1, 2019, 12:00 to January 31, 2020, 12:00 is 61 days, 30.5 of them in each
    // year, with 2 plays with no time and 1 with.
    let history = try make(
      snapshots: ["2019-12-01T00:00:00Z", "2020-02-01T00:00:00Z"],
      rows: [Row(time: "2020-01-31T12:00:00Z", plays: 3, snapshot: 1)])
    let years = history.estimatedYears()
    #expect(years.map(\.year) == [2019, 2020])
    #expect(years.map(\.datedPlays) == [0, 1])
    #expect(abs(years[0].estimatedPlays - 1) < 1e-9 && abs(years[1].estimatedPlays - 1) < 1e-9)
    // The play time has the duration of the song.
    #expect(abs(years[0].estimatedPlayTime - 1000) < 1e-6 && years[1].datedPlayTime == 1000)
  }

  @Test func aSongAddedInASpanIsPlayedMostSoonAfter() throws {
    // Added July 1, 2016, with 100 plays with no time by January 1, 2020, 12:00. With a half-life
    // of three months, about three quarters of them are in the half year after it was added.
    var history = try make(
      added: ["2016-07-01T00:00:00Z"],
      snapshots: ["2015-01-01T00:00:00Z", "2020-01-02T00:00:00Z"],
      rows: [Row(time: "2020-01-01T12:00:00Z", plays: 101, snapshot: 1)])
    history.undatedHalfLife = ListeningHistory.undatedHalfLife
    let years = history.estimatedYears()
    #expect(years.map(\.year) == [2016, 2017, 2018, 2019, 2020])
    let estimates = years.map(\.estimatedPlays)
    #expect(abs(estimates.reduce(0, +) - 100) < 1e-9)
    #expect(zip(estimates, estimates.dropFirst()).prefix(3).allSatisfy { $0 > $1 })
    // The share of 2016 is (1 - 2^(-x/h)) / (1 - 2^(-L/h)), with x its time in the span.
    let added = try #require("2016-07-01T00:00:00Z".iso8601Date)
    let end = try #require("2020-01-01T12:00:00Z".iso8601Date)
    let nextYear = try #require("2017-01-01T00:00:00Z".iso8601Date)
    let h = ListeningHistory.undatedHalfLife
    func weight(_ seconds: TimeInterval) -> Double { 1 - pow(2, -seconds / h) }
    let expected =
      100 * weight(nextYear.timeIntervalSince(added)) / weight(end.timeIntervalSince(added))
    #expect(abs(estimates[0] - expected) < 1e-6)
    #expect(estimates[0] > 70 && estimates[0] < 80)
  }

  @Test func theSpanOfTheFirstSnapshotIsSpreadEvenly() throws {
    // The first snapshot has none before it, so its span starts at the date added, which is the
    // start of the library and not when the song was new.
    var history = try make(
      added: ["2016-07-01T00:00:00Z"], snapshots: ["2020-01-02T00:00:00Z"],
      rows: [Row(time: "2020-01-01T12:00:00Z", plays: 101, snapshot: 0)])
    let even = history.estimatedYears()
    history.undatedHalfLife = ListeningHistory.undatedHalfLife
    #expect(history.estimatedYears() == even)
  }

  @Test func aSongAlreadyInTheLibraryIsSpreadEvenly() throws {
    // Added long before the snapshot before, so its span starts at that snapshot, and its plays
    // are spread evenly, with the half-life or without it.
    var history = try make(
      added: ["2010-01-01T00:00:00Z"],
      snapshots: ["2016-01-01T00:00:00Z", "2020-01-02T00:00:00Z"],
      rows: [Row(time: "2020-01-01T12:00:00Z", plays: 101, snapshot: 1)])
    let even = history.estimatedYears()
    history.undatedHalfLife = ListeningHistory.undatedHalfLife
    #expect(history.estimatedYears() == even)
  }

  @Test func theYearsStartWhereTheEarliestUndatedPlayStarts() throws {
    let history = try make(
      added: ["2017-06-01T00:00:00Z"], snapshots: ["2020-03-10T00:00:00Z"],
      rows: [Row(time: "2020-03-09T12:00:00Z", plays: 4, snapshot: 0)])
    let years = history.estimatedYears()
    #expect(years.map(\.year) == [2017, 2018, 2019, 2020])
    #expect(years.allSatisfy { $0.estimatedPlays > 0 })
    #expect(years.map(\.datedPlays) == [0, 0, 0, 1])
  }

  @Test func aRowWithNoSpanPutsItsOtherPlaysAtItsDatedPlay() throws {
    let history = try make(
      snapshots: ["2020-03-10T00:00:00Z"],
      rows: [Row(time: "2020-03-09T12:00:00Z", plays: 4, snapshot: 0)])
    let years = history.estimatedYears()
    #expect(years.map(\.year) == [2020])
    #expect(years[0].datedPlays == 1 && abs(years[0].estimatedPlays - 3) < 1e-9)
  }

  @Test func aYearStartsAtMidnightInTheZoneOfThePolicy() throws {
    // 16:00 UTC on December 31 is January 1 in Tokyo.
    let rows = [Row(time: "2019-12-31T16:00:00Z", plays: 1, snapshot: 0)]
    let utc = try make(snapshots: ["2020-01-05T00:00:00Z"], rows: rows).estimatedYears()
    #expect(utc.map(\.year) == [2019] && utc[0].datedPlays == 1)
    let tokyo = try make(snapshots: ["2020-01-05T00:00:00Z"], rows: rows, in: Self.tokyo)
      .estimatedYears()
    #expect(tokyo.map(\.year) == [2020] && tokyo[0].datedPlays == 1)
  }

  @Test func theWeightsOfAllTheRowsAddUpToTheirPlays() throws {
    let history = try make(
      added: ["2016-02-03T00:00:00Z", "2018-07-01T00:00:00Z", nil],
      snapshots: [
        "2018-12-31T00:00:00Z", "2019-06-15T00:00:00Z", nil, "2021-01-01T00:00:00Z",
      ],
      rows: [
        Row(time: "2018-12-30T10:00:00Z", plays: 40, snapshot: 0, song: 0),
        Row(time: "2018-12-30T11:00:00Z", plays: 7, snapshot: 0, song: 1),
        Row(time: "2018-12-30T12:00:00Z", plays: 9, snapshot: 0, song: 2),
        Row(time: "2019-06-10T10:00:00Z", plays: 5, snapshot: 1, song: 0),
        Row(time: "2020-12-01T10:00:00Z", plays: 12, snapshot: 3, song: 1),
        Row(time: "2020-12-02T10:00:00Z", plays: 3, snapshot: 3, song: 0, carried: true),
      ])
    let years = history.estimatedYears()
    let total = years.reduce(0.0) { $0 + $1.totalPlays }
    #expect(abs(total - Double(history.plays.reduce(0, +))) < 1e-9)
    #expect(years.reduce(0) { $0 + $1.datedPlays } == history.datedPlays)
  }

  @Test func theDatedPlaysDoNotMove() throws {
    let history = try make(
      added: ["2015-01-01T00:00:00Z"], snapshots: ["2020-01-05T00:00:00Z"],
      rows: [Row(time: "2020-01-04T10:00:00Z", plays: 100, snapshot: 0)])
    let years = history.estimatedYears()
    #expect(years.last?.year == 2020 && years.last?.datedPlays == 1)
    #expect(years.dropLast().allSatisfy { $0.datedPlays == 0 })
  }

  @Test func noPlaysHaveNoYears() {
    #expect(ListeningHistory(policy: .all(timeZone: .gmt)).estimatedYears().isEmpty)
  }
}
