//
//  ListeningHistoryStoreTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

@MainActor
struct ListeningHistoryStoreTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2020)

  @Test func theHistoryIsReadOnceForTheSamePolicyAndArchive() async throws {
    let reader = StubReader()
    let store = ListeningHistoryStore(reader: reader)
    _ = try await store.history(policy: first, counts: nil)
    _ = try await store.history(policy: first, counts: nil)
    #expect(await reader.asked == [first])
  }

  @Test func anotherPolicyOrArchiveIsReadAgain() async throws {
    let reader = StubReader()
    let store = ListeningHistoryStore(reader: reader)
    let counts = ArchiveCounts(artists: 1, songs: 1, albums: 1, plays: 1)
    _ = try await store.history(policy: first, counts: nil)
    _ = try await store.history(policy: first, counts: counts)
    _ = try await store.history(policy: second, counts: counts)
    #expect(await reader.asked == [first, first, second])
  }

  @Test func anArchiveMadeAgainWithTheSameCountsIsReadAgain() async throws {
    let reader = StubReader()
    let store = ListeningHistoryStore(reader: reader)
    func counts(inode: UInt64) -> ArchiveCounts {
      ArchiveCounts(
        artists: 1, songs: 1, albums: 1, plays: 1,
        version: ArchiveVersion(device: 1, inode: inode, modified: .distantPast, size: 1))
    }
    _ = try await store.history(policy: first, counts: counts(inode: 1))
    _ = try await store.history(policy: first, counts: counts(inode: 1))
    _ = try await store.history(policy: first, counts: counts(inode: 2))
    #expect(await reader.asked == [first, first])
  }

  @Test func callersThatAskWhileItIsReadWaitForTheSameRead() async throws {
    let reader = StubReader()
    let gate = Gate()
    await reader.hold(first, at: gate)
    let store = ListeningHistoryStore(reader: reader)
    let one = Task { try await store.history(policy: first, counts: nil) }
    let other = Task { try await store.history(policy: first, counts: nil) }
    await gate.waitForArrival()
    await gate.open()
    _ = try await one.value
    _ = try await other.value
    #expect(await reader.asked == [first])
  }

  @Test func aCallerThatIsCancelledDoesNotStopTheReadForTheOthers() async throws {
    let reader = StubReader()
    let gate = Gate()
    await reader.hold(first, at: gate)
    let store = ListeningHistoryStore(reader: reader)
    let cancelled = Task { try await store.history(policy: first, counts: nil) }
    let kept = Task { try await store.history(policy: first, counts: nil) }
    await gate.waitForArrival()
    cancelled.cancel()
    await gate.open()
    _ = try await kept.value
    await #expect(throws: CancellationError.self) { try await cancelled.value }
    // The history that was read is kept.
    _ = try await store.history(policy: first, counts: nil)
    #expect(await reader.asked == [first])
  }

  @Test func aReadThatFailsIsNotKept() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let store = ListeningHistoryStore(reader: reader)
    await #expect(throws: DatabaseError.self) {
      try await store.history(policy: first, counts: nil)
    }
    await reader.succeed()
    _ = try await store.history(policy: first, counts: nil)
    #expect(await reader.asked == [first, first])
  }

  @Test func theHistoriesOfTheLastTwoPoliciesAreKept() async throws {
    let reader = StubReader()
    let third = ListeningPolicy(timeZone: .gmt, sinceYear: 2010)
    let store = ListeningHistoryStore(reader: reader)
    _ = try await store.history(policy: first, counts: nil)
    _ = try await store.history(policy: second, counts: nil)
    // Both are kept, so asking for the first again, and then the second, reads nothing.
    _ = try await store.history(policy: first, counts: nil)
    _ = try await store.history(policy: second, counts: nil)
    #expect(await reader.asked == [first, second])
    // A third lets go of the one asked for longest ago, which is the first.
    _ = try await store.history(policy: third, counts: nil)
    _ = try await store.history(policy: second, counts: nil)
    #expect(await reader.asked == [first, second, third])
    _ = try await store.history(policy: first, counts: nil)
    #expect(await reader.asked == [first, second, third, first])
  }
}
