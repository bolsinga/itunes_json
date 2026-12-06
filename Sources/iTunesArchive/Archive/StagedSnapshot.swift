//
//  StagedSnapshot.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/5/26.
//

import Foundation

/// What of a snapshot is worked out from the snapshot alone: the reduction of its music for the
/// catalog and its album findings. None of it reads the state, so it is worked out while the
/// snapshots before it are applied. `ArchiveState.prepare` takes it from there.
package struct StagedSnapshot: Sendable {
  let tag: String
  let reduction: CatalogReduction
  let albumFindings: [AlbumFinding]
  /// The music of the snapshot that lacks a required number. The state fills in a number that
  /// was valid in an earlier snapshot, and only for these.
  let incomplete: [Track]
  /// The snapshot, which `prepare` needs only if the state does fill in a number. It is kept only
  /// if there are tracks that lack one.
  let snapshot: Tag<[Track]>?

  /// The findings are worked out one after the other.
  package init(_ snapshot: Tag<[Track]>) {
    let (reduction, incomplete) = Self.reduce(snapshot)
    self.init(
      snapshot, reduction: reduction, incomplete: incomplete,
      albumFindings: reduction.tracks.albumFindings)
  }

  /// The findings are worked out at the same time as one another.
  package static func stage(_ snapshot: Tag<[Track]>, names: AlbumNameCache = AlbumNameCache())
    async -> StagedSnapshot
  {
    let (reduction, incomplete) = reduce(snapshot)
    return StagedSnapshot(
      snapshot, reduction: reduction, incomplete: incomplete,
      albumFindings: await AlbumIndex.albumFindings(of: reduction.tracks, names: names))
  }

  private init(
    _ snapshot: Tag<[Track]>, reduction: CatalogReduction, incomplete: [Track],
    albumFindings: [AlbumFinding]
  ) {
    self.tag = snapshot.tag
    self.reduction = reduction
    self.albumFindings = albumFindings
    self.incomplete = incomplete
    self.snapshot = incomplete.isEmpty ? nil : snapshot
  }

  /// Only music is archived, as for the flat databases: podcasts, voice memos, videos, books and
  /// the like are left out without a finding.
  private static func reduce(_ snapshot: Tag<[Track]>) -> (CatalogReduction, [Track]) {
    let music = snapshot.item.music
    return (
      CatalogReduction(Tag(tag: snapshot.tag, item: music)),
      music.filter { !$0.missingRequiredFields.isEmpty }
    )
  }
}

/// The snapshots of a sequence, staged a few ahead of the one that is being applied, and in the
/// same order. At most `ahead` are staged or waiting beyond the one the caller has, so the memory
/// does not grow with the number of snapshots. They share `names`. A failure ends the sequence after the snapshots
/// before it.
struct StagedSnapshots {
  private var staged: AsyncThrowingStream<Task<StagedSnapshot, Never>, any Error>.Iterator
  private let room: AsyncStream<Void>.Continuation
  private let pump: Task<Void, Never>

  init(
    _ snapshots: some AsyncSequence<Tag<[Track]>, any Error> & Sendable, ahead: Int,
    names: AlbumNameCache = AlbumNameCache()
  ) {
    let (staged, stagedContinuation) = AsyncThrowingStream.makeStream(
      of: Task<StagedSnapshot, Never>.self, throwing: (any Error).self)
    let (roomStream, room) = AsyncStream.makeStream(of: Void.self)
    for _ in 0..<Swift.max(ahead, 1) { room.yield() }
    self.staged = staged.makeAsyncIterator()
    self.room = room
    // The snapshots are pulled here one at a time, and each is staged on its own.
    self.pump = Task.detached {
      do {
        var iterator = snapshots.makeAsyncIterator()
        for await _ in roomStream {
          guard let snapshot = try await iterator.next() else { break }
          stagedContinuation.yield(
            Task.detached { await StagedSnapshot.stage(snapshot, names: names) })
        }
        stagedContinuation.finish()
      } catch {
        stagedContinuation.finish(throwing: error)
      }
    }
  }

  mutating func next() async throws -> StagedSnapshot? {
    guard let task = try await staged.next() else {
      // A stream that is cancelled ends, which is not the end of the snapshots.
      try Task.checkCancellation()
      return nil
    }
    let snapshot = await task.value
    room.yield()
    return snapshot
  }

  /// Stops pulling snapshots, which cancels the ones that are being read.
  func cancel() {
    pump.cancel()
    room.finish()
  }
}
