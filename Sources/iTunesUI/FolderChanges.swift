//
//  FolderChanges.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation

/// The changes to the entries of a folder, from the system. A create renames a new archive over
/// the old one, and an update makes and removes the journal of SQLite beside it, so either one
/// changes the entries of the folder of the archive.
enum FolderChanges {
  /// A change each time the entries of `folder` change, until the stream is let go of. A folder
  /// that cannot be opened has no changes.
  static func stream(of folder: URL) -> AsyncStream<Void> {
    AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
      let descriptor = open(folder.path, O_EVTONLY)
      guard descriptor >= 0 else {
        continuation.finish()
        return
      }
      let source = DispatchSource.makeFileSystemObjectSource(
        fileDescriptor: descriptor, eventMask: [.write, .rename, .delete],
        queue: .global(qos: .utility))
      source.setEventHandler { continuation.yield() }
      source.setCancelHandler { close(descriptor) }
      continuation.onTermination = { _ in source.cancel() }
      source.resume()
    }
  }
}
