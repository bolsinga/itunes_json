//
//  GitArchive.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation
import iTunesArchive

/// The archive in one file, made from the snapshots in a git repository.
struct GitArchive: ArchiveMaintaining {
  let file: URL
  let repository: Repository

  private var engine: ArchiveEngine { ArchiveEngine(file: file) }

  func createArchive(progress: @escaping @Sendable (ArchiveProgress) -> Void = { _ in })
    async throws
    -> ArchiveRunSummary
  {
    try await engine.create(from: repository, progress: progress)
  }

  func updateArchive(progress: @escaping @Sendable (ArchiveProgress) -> Void = { _ in })
    async throws
    -> ArchiveRunSummary
  {
    try await engine.update(from: repository, progress: progress)
  }

  func verify() async throws -> ArchiveRunSummary {
    try await engine.verify(against: repository)
  }

  func create() -> AsyncThrowingStream<ArchiveProgress, any Error> {
    ArchiveProgress.stream { progress in try await createArchive(progress: progress) }
  }

  func update() -> AsyncThrowingStream<ArchiveProgress, any Error> {
    ArchiveProgress.stream { progress in try await updateArchive(progress: progress) }
  }
}
