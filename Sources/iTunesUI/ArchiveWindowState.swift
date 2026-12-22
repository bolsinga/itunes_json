//
//  ArchiveWindowState.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import iTunesArchive

/// What the archive window shows.
enum ArchiveWindowState: Equatable, Sendable {
  /// Nothing at the stored location yet.
  case noDatabase
  /// The archive is of another schema version, and only a create fixes that.
  case needsRecreate
  /// An update stopped in the middle (RFC 0006, "Hot journals"). Another update fixes that.
  case interruptedUpdate
  /// The database opens.
  case ready(ArchiveCounts)
  /// A create or an update is running.
  case working(ArchiveProgress, last: ArchiveCounts?)
  /// A run was asked to stop, and has not yet.
  case cancelling
  case failed(message: String)
}
