//
//  ArchiveMaintaining.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

/// Creates and updates an archive from snapshots that come from somewhere the archive does not
/// know. Cancelling the task that reads a stream, or ending the stream, cancels the run.
public protocol ArchiveMaintaining: Sendable {
  /// Builds the archive again from every snapshot. The archive that is there stays as it is until
  /// the new one is complete, and a failed or cancelled create leaves it.
  func create() -> AsyncThrowingStream<ArchiveProgress, any Error>
  /// Applies the snapshots after the newest one the archive has.
  func update() -> AsyncThrowingStream<ArchiveProgress, any Error>
}
