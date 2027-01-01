//
//  ListeningTestSupport.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation

@testable import iTunesArchive

/// Lets a call wait until the test opens it, and lets the test wait until a call is there.
actor Gate {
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

/// Gives the history that it has for a policy, and the songs added, and records what it was asked.
actor StubReader: ArchiveReading {
  var histories: [ListeningPolicy: ListeningHistory] = [:]
  var gates: [ListeningPolicy: Gate] = [:]
  var failure: (any Error)?
  /// The years that `playYears` gives.
  var years: [Int] = []
  private(set) var asked: [ListeningPolicy] = []
  /// The history of the songs added, with a gate of its own that holds only the next read. A read
  /// gives the history that was set when it was asked for.
  var additions: ListeningHistory?
  var additionsGate: Gate?
  /// The time zones that the songs added were asked for in.
  private(set) var askedAdditions: [TimeZone] = []

  func set(_ history: ListeningHistory, for policy: ListeningPolicy) { histories[policy] = history }
  func setYears(_ years: [Int]) { self.years = years }
  func hold(_ policy: ListeningPolicy, at gate: Gate) { gates[policy] = gate }
  func setAdditions(_ history: ListeningHistory) { additions = history }
  func holdAdditions(at gate: Gate) { additionsGate = gate }
  func fail(with error: any Error) { failure = error }
  func succeed() { failure = nil }

  func counts() async throws -> ArchiveCounts {
    ArchiveCounts(artists: 0, songs: 0, albums: 0, plays: 0)
  }
  func top(
    _ subject: RankingSubject, by measure: RankingMeasure, in period: PlayPeriod, released: Int?,
    limit: Int
  ) async throws -> [RankedItem] { [] }
  func playYears() async throws -> [Int] { years }
  func playsPerYear() async throws -> [YearPlays] { [] }

  func listeningHistory(policy: ListeningPolicy) async throws -> ListeningHistory {
    asked.append(policy)
    if let failure { throw failure }
    if let gate = gates[policy] { await gate.wait() }
    return histories[policy] ?? ListeningHistory(policy: policy)
  }

  func additionsHistory(timeZone: TimeZone) async throws -> ListeningHistory {
    askedAdditions.append(timeZone)
    if let failure { throw failure }
    let history =
      additions ?? ListeningHistory(policy: .all(timeZone: timeZone), measure: .additions)
    if let gate = additionsGate {
      additionsGate = nil
      await gate.wait()
    }
    return history
  }
}
