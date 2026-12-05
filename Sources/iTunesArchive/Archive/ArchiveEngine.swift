//
//  ArchiveEngine.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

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
  /// file if it is not there. A run that is cancelled leaves the snapshots up to one tag, which is
  /// the one it was writing when it stopped, since the next one is worked out during the write.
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
