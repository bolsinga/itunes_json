//
//  ArchiveEngine.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

#if canImport(os)
  import os
#endif

extension Logger {
  fileprivate static let archiveEngine = Logger(category: "archiveEngine")
}

/// How far a create or an update is.
public struct ArchiveProgress: Sendable, Equatable {
  /// The snapshots applied so far.
  public var applied: Int
  /// The snapshots this run applies.
  public var total: Int

  public init(applied: Int, total: Int) {
    self.applied = applied
    self.total = total
  }
}

/// Creates and updates an archive from snapshots that come from somewhere the archive does not
/// know. Cancelling the task that reads a stream, or ending the stream, cancels the run.
public protocol ArchiveMaintaining: Sendable {
  /// Builds the archive again from every snapshot. The archive that is there stays as it is until
  /// the new one is complete, and a failed or cancelled create leaves it.
  func create() -> AsyncThrowingStream<ArchiveProgress, any Error>
  /// Applies the snapshots after the newest one the archive has.
  func update() -> AsyncThrowingStream<ArchiveProgress, any Error>
}

package enum ArchiveRunError: Error, CustomStringConvertible {
  /// A snapshot could not be read or decoded. The archive has every snapshot before it.
  case cannotRead(tag: String, error: any Error)
  /// A snapshot could not be applied. The archive has every snapshot before it.
  case cannotApply(tag: String, error: any Error)
  /// Another create or update of the archive is running.
  case locked(path: String)
  /// The lock file could not be opened.
  case cannotLock(path: String, code: Int32)
  /// The new archive could not be moved over the old one.
  case cannotReplace(path: String, code: Int32)
  /// SQLite found the new archive to be damaged.
  case integrity(String)
  case noArchive(path: String)
  case noSnapshots

  package var description: String {
    switch self {
    case .cannotRead(let tag, let error): "Cannot read \(tag): \(error)"
    case .cannotApply(let tag, let error): "Cannot apply \(tag): \(error)"
    case .locked(let path): "Another create or update of \(path) is running."
    case .cannotLock(let path, let code):
      "Cannot open the lock file of \(path): \(String(cString: strerror(code)))."
    case .cannotReplace(let path, let code):
      "Cannot replace \(path): \(String(cString: strerror(code)))."
    case .integrity(let message): "The new archive is damaged: \(message)"
    case .noArchive(let path): "There is no archive at \(path)."
    case .noSnapshots: "The archive has no snapshots."
    }
  }
}

/// What a run did.
package struct ArchiveRunSummary: Equatable, Sendable {
  /// The snapshots this run applied.
  package let applied: Int
  /// The tag of the newest snapshot in the archive, if there is one.
  package let lastTag: String?
  /// How many findings the whole archive has, by code.
  package let findings: [String: Int]

  package init(applied: Int, lastTag: String?, findings: [String: Int]) {
    self.applied = applied
    self.lastTag = lastTag
    self.findings = findings
  }

  package var text: String {
    let counts = findings.sorted { $0.key < $1.key }.map { "  \($0.key): \($0.value)" }
    return
      (["Applied \(applied) snapshot(s). Last tag: \(lastTag ?? "none")."]
      + (counts.isEmpty ? ["No findings."] : ["Findings:"] + counts)).joined(separator: "\n")
  }
}

/// The snapshots a run applies, in tag order, and how many there are.
package struct ArchivePlan<Snapshots: AsyncSequence<Tag<[Track]>, any Error> & Sendable> {
  package let total: Int
  package let snapshots: Snapshots

  package init(total: Int, snapshots: Snapshots) {
    self.total = total
    self.snapshots = snapshots
  }
}

/// Where the snapshots come from.
package protocol ArchiveSnapshotSource: Sendable {
  associatedtype Snapshots: AsyncSequence<Tag<[Track]>, any Error> & Sendable

  /// The snapshots after the tag, if there is one, up to the last, if there is one, in tag order.
  func snapshots(after tag: String?, through last: String?) async throws -> ArchivePlan<Snapshots>
}

/// Creates, updates and verifies the archive in one file.
package struct ArchiveEngine: Sendable {
  package let file: URL

  package init(file: URL) {
    self.file = file
  }

  private var path: String { file.path }

  /// Builds an archive of every snapshot beside the file, checks it, and moves it over the file.
  /// A run that fails or is cancelled leaves the file as it was.
  package func create(
    from source: some ArchiveSnapshotSource,
    progress: @escaping @Sendable (ArchiveProgress) -> Void = { _ in }
  ) async throws -> ArchiveRunSummary {
    try await withLock {
      let temporary = URL(fileURLWithPath: path + ".tmp")
      removeFiles(of: temporary)
      do {
        let summary = try await build(
          at: temporary, from: source, through: nil, progress: progress)
        // A journal that a crashed update left is for the old file, and not for the new one.
        try? FileManager.default.removeItem(atPath: path + "-journal")
        guard rename(temporary.path, path) == 0 else {
          throw ArchiveRunError.cannotReplace(path: path, code: errno)
        }
        return summary
      } catch {
        removeFiles(of: temporary)
        throw error
      }
    }
  }

  /// Applies the snapshots after the newest one the file has, one transaction each, and makes the
  /// file if it is not there. A run that is cancelled leaves the snapshots before the one it was
  /// applying.
  package func update(
    from source: some ArchiveSnapshotSource,
    progress: @escaping @Sendable (ArchiveProgress) -> Void = { _ in }
  ) async throws -> ArchiveRunSummary {
    try await withLock {
      let db = try Database(context: Database.Context(storage: .file(file), loggingToken: nil))
      do {
        try await db.prepareArchive()
        let plan = try await source.snapshots(after: try await db.archiveLastTag(), through: nil)
        let summary = try await db.archiveSnapshots(
          plan.snapshots, total: plan.total, progress: progress)
        await db.close()
        return summary
      } catch {
        await db.close()
        throw error
      }
    }
  }

  /// Rebuilds every snapshot up to the newest one the archive has into a temporary file, and
  /// compares the two. An update and a rebuild must give the same archive, so a difference is a
  /// bug in the rules or in the step. The summary is of the rebuild.
  package func verify(
    against source: some ArchiveSnapshotSource,
    progress: @escaping @Sendable (ArchiveProgress) -> Void = { _ in }
  ) async throws -> ArchiveRunSummary {
    guard FileManager.default.fileExists(atPath: path) else {
      throw ArchiveRunError.noArchive(path: path)
    }
    let archive = try Database(context: Database.Context(storage: .file(file), loggingToken: nil))
    let rebuiltFile = FileManager.default.temporaryDirectory.appending(
      path: "\(UUID().uuidString).db")
    defer { removeFiles(of: rebuiltFile) }
    do {
      guard let last = try await archive.archiveLastTag() else {
        throw ArchiveRunError.noSnapshots
      }
      let summary = try await build(
        at: rebuiltFile, from: source, through: last, progress: progress)
      let differences = try await archive.archiveDifferences(rebuiltAt: rebuiltFile.path)
      guard differences.isEmpty else { throw ArchiveVerifyError(differences: differences) }
      await archive.close()
      return summary
    } catch {
      await archive.close()
      throw error
    }
  }

  /// Applies every snapshot, up to `last` if there is one, to a new archive at `url`, and checks it.
  private func build(
    at url: URL, from source: some ArchiveSnapshotSource, through last: String?,
    progress: @escaping @Sendable (ArchiveProgress) -> Void
  ) async throws -> ArchiveRunSummary {
    let db = try Database(context: Database.Context(storage: .file(url), loggingToken: nil))
    do {
      let plan = try await source.snapshots(after: nil, through: last)
      let summary = try await db.archiveSnapshots(
        plan.snapshots, total: plan.total, progress: progress)
      try await db.checkIntegrity()
      await db.close()
      return summary
    } catch {
      await db.close()
      throw error
    }
  }

  private func removeFiles(of url: URL) {
    try? FileManager.default.removeItem(at: url)
    try? FileManager.default.removeItem(atPath: url.path + "-journal")
  }

  /// Runs `body` while this process holds the lock file next to the archive, so one create or
  /// update runs at a time. The lock is on the open file, so it is gone when the process ends,
  /// however it ends, and a lock file that is left over locks nothing.
  private func withLock<T>(_ body: () async throws -> T) async throws -> T {
    let lockPath = path + ".lock"
    let descriptor = open(lockPath, O_CREAT | O_RDWR, 0o644)
    guard descriptor >= 0 else { throw ArchiveRunError.cannotLock(path: path, code: errno) }
    defer { close(descriptor) }
    guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
      throw ArchiveRunError.locked(path: path)
    }
    return try await body()
  }
}

extension ArchiveProgress {
  /// A stream of the progress of `work`, which starts now. Ending the stream cancels `work`.
  package static func stream(
    running work:
      @escaping @Sendable (@escaping @Sendable (ArchiveProgress) -> Void) async throws ->
      ArchiveRunSummary
  ) -> AsyncThrowingStream<ArchiveProgress, any Error> {
    let (stream, continuation) = AsyncThrowingStream<ArchiveProgress, any Error>.makeStream()
    let task = Task.detached {
      do {
        _ = try await work { continuation.yield($0) }
        continuation.finish()
      } catch {
        continuation.finish(throwing: error)
      }
    }
    continuation.onTermination = { _ in task.cancel() }
    return stream
  }
}

extension Database {
  /// Applies each snapshot, which are given in tag order and are all newer than what the archive
  /// has, in one transaction each. The state comes from the archive, so an empty archive is a
  /// rebuild and an archive that has snapshots is an update. A cancelled task stops between two
  /// snapshots, and throws `CancellationError`.
  package func archiveSnapshots(
    _ snapshots: some AsyncSequence<Tag<[Track]>, any Error> & Sendable,
    total: Int = 0,
    progress: @escaping @Sendable (ArchiveProgress) -> Void = { _ in },
    isOrderedBefore: @escaping @Sendable (String, String) -> Bool = TagOrder.isOrderedBefore
  ) async throws -> ArchiveRunSummary {
    try prepareArchive()
    var state = try loadArchiveState()
    var applied = 0
    for try await snapshot in snapshots {
      try Task.checkCancellation()
      Logger.archiveEngine.info("\(snapshot.tag, privacy: .public)")
      do {
        try writeArchive(state.apply(snapshot), isOrderedBefore: isOrderedBefore)
      } catch {
        throw ArchiveRunError.cannotApply(tag: snapshot.tag, error: error)
      }
      applied += 1
      progress(ArchiveProgress(applied: applied, total: total))
    }
    return try archiveSummary(applied: applied)
  }

  /// Throws if SQLite finds the database to be damaged.
  package func checkIntegrity() throws {
    let results = try query("PRAGMA integrity_check").map { try $0.string("integrity_check") }
    guard results == ["ok"] else {
      throw ArchiveRunError.integrity(results.joined(separator: "; "))
    }
  }

  fileprivate func archiveSummary(applied: Int) throws -> ArchiveRunSummary {
    let counts =
      try execute(
        query: "SELECT code, COUNT(*) FROM findings GROUP BY code", arguments: []
      ).first ?? []
    var findings = [String: Int]()
    for row in counts {
      guard let code = row[0].value.string, let count = row[1].value.integer else { continue }
      findings[code] = Int(count)
    }
    return ArchiveRunSummary(applied: applied, lastTag: try archiveLastTag(), findings: findings)
  }
}
