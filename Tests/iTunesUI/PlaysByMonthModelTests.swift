//
//  PlaysByMonthModelTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

/// Lets a call wait until the test opens it, and lets the test wait until a call is there.
private actor Gate {
  private var isOpen = false
  private var arrivals = 0
  private var waiting: [CheckedContinuation<Void, Never>] = []
  private var watching: [CheckedContinuation<Void, Never>] = []

  func wait() async {
    arrivals += 1
    for watcher in watching { watcher.resume() }
    watching = []
    if isOpen { return }
    await withCheckedContinuation { waiting.append($0) }
  }

  func waitForArrival() async {
    if arrivals > 0 { return }
    await withCheckedContinuation { watching.append($0) }
  }

  func open() {
    isOpen = true
    for continuation in waiting { continuation.resume() }
    waiting = []
  }
}

/// Gives the history that it has for a policy, and records what it was asked.
private actor StubReader: ArchiveReading {
  var histories: [ListeningPolicy: ListeningHistory] = [:]
  var gates: [ListeningPolicy: Gate] = [:]
  var failure: (any Error)?
  private(set) var asked: [ListeningPolicy] = []

  func set(_ history: ListeningHistory, for policy: ListeningPolicy) { histories[policy] = history }
  func hold(_ policy: ListeningPolicy, at gate: Gate) { gates[policy] = gate }
  func fail(with error: any Error) { failure = error }

  func counts() async throws -> ArchiveCounts {
    ArchiveCounts(artists: 0, songs: 0, albums: 0, plays: 0)
  }
  func top(_ subject: RankingSubject, by measure: RankingMeasure, in period: PlayPeriod, limit: Int)
    async throws -> [RankedItem]
  { [] }
  func playYears() async throws -> [Int] { [] }
  func playsPerYear() async throws -> [YearPlays] { [] }

  func listeningHistory(policy: ListeningPolicy) async throws -> ListeningHistory {
    asked.append(policy)
    if let failure { throw failure }
    if let gate = gates[policy] { await gate.wait() }
    return histories[policy] ?? ListeningHistory(policy: policy)
  }
}

@MainActor
struct PlaysByMonthModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2020)
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  private func history(_ policy: ListeningPolicy, _ rows: [(String, Int)]) throws
    -> ListeningHistory
  {
    var builder = ListeningHistory.Builder(
      policy: policy,
      songs: [ListeningHistory.Song(id: "1", name: "S", duration: 1000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)],
      artists: ["Artist"], snapshotDates: [nil])
    for (time, plays) in rows {
      builder.append(date: try #require(time.iso8601Date), song: 0, plays: plays, snapshot: 0)
    }
    return builder.finish()
  }

  private func reader(_ rows: [(String, Int)]) async throws -> StubReader {
    let reader = StubReader()
    await reader.set(try history(first, rows), for: first)
    return reader
  }

  private let rows = [
    ("2024-02-01T10:00:00Z", 1), ("2024-02-02T10:00:00Z", 3), ("2025-07-01T10:00:00Z", 1),
  ]

  @Test func showsTheMonthsOfTheYear() async throws {
    let model = PlaysByMonthModel(reader: try await reader(rows))
    let shown = await model.load(policy: first, counts: nil, year: 2024, now: now)
    #expect(shown == 2024)
    #expect(model.years == [2024, 2025])
    #expect(model.year?.months[1].plays == 2)
    #expect(model.year?.undated == 2)
    // The axis is of the busiest month of any year: February 2024 has 2, and July 2025 has 1.
    #expect(model.busiestMonth == 2)
    #expect(model.failure == nil)
  }

  @Test func aYearWithNoPlaysIsTheNewestYearThatHasThem() async throws {
    let model = PlaysByMonthModel(reader: try await reader(rows))
    #expect(await model.load(policy: first, counts: nil, year: 1999, now: now) == 2025)
    #expect(model.year?.year == 2025)
    #expect(await model.load(policy: first, counts: nil, year: 0, now: now) == 2025)
  }

  @Test func noPlaysShowNothing() async throws {
    let model = PlaysByMonthModel(reader: StubReader())
    #expect(await model.load(policy: first, counts: nil, year: 2024, now: now) == 0)
    #expect(model.year == nil && model.years.isEmpty && model.failure == nil)
  }

  @Test func theHistoryIsReadOncePerPolicyAndArchive() async throws {
    let reader = try await reader(rows)
    let model = PlaysByMonthModel(reader: reader)
    await model.load(policy: first, counts: nil, year: 2024, now: now)
    // Another year is worked out from the history that is there.
    await model.load(policy: first, counts: nil, year: 2025, now: now)
    #expect(model.year?.year == 2025)
    // The axis does not change with the year.
    #expect(model.busiestMonth == 2)
    #expect(await reader.asked == [first])
    // Another archive or another policy is read again.
    let counts = ArchiveCounts(artists: 1, songs: 1, albums: 1, plays: 1)
    await model.load(policy: first, counts: counts, year: 2025, now: now)
    await model.load(policy: second, counts: counts, year: 2025, now: now)
    #expect(await reader.asked == [first, first, second])
  }

  @Test func theMonthsOfAnotherPolicyAreNotShownWhileItIsRead() async throws {
    let reader = try await reader(rows)
    let model = PlaysByMonthModel(reader: reader)
    await model.load(policy: first, counts: nil, year: 2024, now: now)
    let gate = Gate()
    await reader.hold(second, at: gate)
    let load = Task { await model.load(policy: second, counts: nil, year: 2024, now: now) }
    await gate.waitForArrival()
    #expect(model.year == nil && model.years.isEmpty)
    await gate.open()
    _ = await load.value
  }

  @Test func aLoadThatIsNotTheLastDoesNotShowItsResult() async throws {
    let reader = try await reader(rows)
    await reader.set(try history(second, [("2021-05-01T10:00:00Z", 1)]), for: second)
    let gate = Gate()
    await reader.hold(first, at: gate)
    let model = PlaysByMonthModel(reader: reader)
    let stale = Task { await model.load(policy: first, counts: nil, year: 2024, now: now) }
    await gate.waitForArrival()
    await model.load(policy: second, counts: nil, year: 2021, now: now)
    #expect(model.years == [2021])
    // The first read finishes after the second, and is not shown.
    await gate.open()
    _ = await stale.value
    #expect(model.years == [2021] && model.year?.year == 2021)
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = PlaysByMonthModel(reader: reader)
    await model.load(policy: first, counts: nil, year: 2024, now: now)
    #expect(model.failure != nil && model.year == nil)
  }

  @Test func theMonthThatIsNotOverIsMarked() async throws {
    let model = PlaysByMonthModel(reader: try await reader(rows))
    let february = try #require("2024-02-20T00:00:00Z".iso8601Date)
    await model.load(policy: first, counts: nil, year: 2024, now: february)
    #expect(model.year?.partialMonth == 2)
  }
}

@MainActor
struct PlaysByMonthAxisTests {
  @Test func theAxisEndsJustAboveTheBusiestMonth() {
    #expect(PlaysByMonthContent.axisTop(for: 1617) == 1700)
    #expect(PlaysByMonthContent.axisTop(for: 1700) == 1700)
    #expect(PlaysByMonthContent.axisTop(for: 778) == 780)
    #expect(PlaysByMonthContent.axisTop(for: 85) == 85)
    #expect(PlaysByMonthContent.axisTop(for: 9) == 9)
    #expect(PlaysByMonthContent.axisTop(for: 12345) == 13000)
    #expect(PlaysByMonthContent.axisTop(for: 0) == 1)
  }
}
