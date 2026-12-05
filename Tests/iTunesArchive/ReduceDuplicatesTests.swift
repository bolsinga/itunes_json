//
//  ReduceDuplicatesTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/4/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ReduceDuplicatesTests {
  private func track(
    id: UInt, name: String, dateAdded: String? = "2020-01-01T00:00:00Z", size: UInt64? = 100
  ) -> Track {
    Track(
      album: "Album", artist: "Artist", dateAdded: dateAdded, name: name, persistentID: id,
      size: size)
  }

  private func reduce(_ tracks: [Track]) -> (tracks: [Track], findings: [CatalogFinding]) {
    var findings = [CatalogFinding]()
    let kept = CatalogReduction.reduceDuplicates(tracks, findings: &findings)
    return (kept, findings)
  }

  // MARK: Examples

  @Test func noEntriesAreNoEntries() {
    let result = reduce([])
    #expect(result.tracks.isEmpty)
    #expect(result.findings.isEmpty)
  }

  @Test func entriesWithDifferentIDsAreOrderedByIDAndNothingIsFound() {
    let result = reduce([
      track(id: 30, name: "c"), track(id: 10, name: "a"), track(id: 20, name: "b"),
    ])
    #expect(result.tracks.map(\.name) == ["a", "b", "c"])
    #expect(result.findings.isEmpty)
  }

  @Test func theEarliestDateAddedWinsThenTheSmallestSizeThenTheFirst() {
    let early = track(id: 1, name: "early", dateAdded: "2019-01-01T00:00:00Z", size: 500)
    let late = track(id: 1, name: "late", dateAdded: "2021-01-01T00:00:00Z", size: 1)
    #expect(reduce([late, early]).tracks.map(\.name) == ["early"])
    #expect(reduce([early, late]).tracks.map(\.name) == ["early"])

    let small = track(id: 2, name: "small", size: 10)
    let large = track(id: 2, name: "large", size: 20)
    #expect(reduce([large, small]).tracks.map(\.name) == ["small"])

    let first = track(id: 3, name: "first")
    let second = track(id: 3, name: "second")
    #expect(reduce([first, second]).tracks.map(\.name) == ["first"])
  }

  @Test func aMissingOrUnreadableDateOrSizeIsLaterOrLarger() {
    let missing = track(id: 1, name: "missing", dateAdded: nil)
    let unreadable = track(id: 1, name: "unreadable", dateAdded: "not a date")
    let real = track(id: 1, name: "real")
    #expect(reduce([missing, unreadable, real]).tracks.map(\.name) == ["real"])
    let noSize = track(id: 2, name: "none", size: nil)
    let withSize = track(id: 2, name: "some", size: 5000)
    #expect(reduce([noSize, withSize]).tracks.map(\.name) == ["some"])
    // A missing size and the largest size are the same, so the first one is kept.
    let largest = track(id: 3, name: "largest", size: UInt64.max)
    let none = track(id: 3, name: "none", size: nil)
    #expect(reduce([none, largest]).tracks.map(\.name) == ["none"])
  }

  @Test func eachDroppedEntryIsAFindingInTheOrderTheyWereMet() {
    let tracks = [
      track(id: 1, name: "a", size: 30), track(id: 2, name: "x"), track(id: 1, name: "b", size: 20),
      track(id: 1, name: "c", size: 10),
    ]
    let result = reduce(tracks)
    #expect(result.tracks.map(\.name) == ["c", "x"])
    #expect(
      result.findings.map(\.detail) == [
        "dropped \"a\" (added 2020-01-01T00:00:00Z, size 30), kept \"b\" (added 2020-01-01T00:00:00Z, size 20)",
        "dropped \"b\" (added 2020-01-01T00:00:00Z, size 20), kept \"c\" (added 2020-01-01T00:00:00Z, size 10)",
      ])
  }

  // MARK: Many cases

  /// A sequence that is always the same, so a failure can be run again.
  private struct Sequence {
    var state: UInt64
    mutating func next(_ bound: Int) -> Int {
      state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return Int((state >> 33) % UInt64(bound))
    }
  }

  @Test func eachIDIsKeptOnceInOrderAndEachDroppedEntryIsAFinding() {
    let dates: [String?] = [
      nil, "not a date", "2018-05-05T05:05:05Z", "2020-01-01T00:00:00Z", "2021-09-09T09:09:09Z",
    ]
    let sizes: [UInt64?] = [nil, 1, 100, 100, 5000]
    var random = Sequence(state: 42)
    for snapshot in 0..<200 {
      let count = 1 + random.next(120)
      // Few IDs, so most snapshots have an ID more than once, and some have it four times.
      let ids = max(1, count / 2)
      let tracks = (0..<count).map { index in
        track(
          id: UInt(random.next(ids)) * 7 + 3, name: "n\(snapshot)-\(index)",
          dateAdded: dates[random.next(dates.count)], size: sizes[random.next(sizes.count)])
      }
      let result = reduce(tracks)
      let unique = Set(tracks.map(\.persistentID))
      #expect(result.tracks.map(\.persistentID) == unique.sorted(), "snapshot \(snapshot)")
      #expect(result.findings.count == tracks.count - unique.count, "snapshot \(snapshot)")
      // The entry that is kept is one of the entries of that ID.
      let names = Dictionary(grouping: tracks, by: \.persistentID).mapValues { Set($0.map(\.name)) }
      for kept in result.tracks { #expect(names[kept.persistentID]?.contains(kept.name) == true) }
    }
  }

  @Test func aWholeReductionStillGivesTheEntriesInOrderOfID() {
    let tracks = [
      track(id: 5, name: "e"), track(id: 2, name: "b"), track(id: 5, name: "dup", size: 999),
      track(id: 1, name: "a"),
    ]
    let reduction = CatalogReduction(Tag(tag: "t", item: tracks))
    #expect(reduction.entries.map(\.persistentID) == [1, 2, 5])
    #expect(reduction.entries.map(\.name) == ["a", "b", "e"])
    #expect(reduction.findings.filter { $0.code == .duplicatePersistentID }.count == 1)
  }
}
