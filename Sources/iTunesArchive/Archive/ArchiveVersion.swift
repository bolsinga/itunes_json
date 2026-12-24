//
//  ArchiveVersion.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation

/// Which archive file was read, and when it was last written. A create renames a new file over the
/// old one, and an update writes to it, so either one makes a new version, even when the counts
/// stay the same.
package struct ArchiveVersion: Sendable, Hashable {
  let device: UInt64
  let inode: UInt64
  let modified: Date
  let size: UInt64

  init(device: UInt64, inode: UInt64, modified: Date, size: UInt64) {
    self.device = device
    self.inode = inode
    self.modified = modified
    self.size = size
  }

  /// The version of the file that is at `file` now. Throws when there is none.
  init(of file: URL) throws {
    let attributes: [FileAttributeKey: Any]
    do {
      attributes = try FileManager.default.attributesOfItem(atPath: file.path)
    } catch {
      throw ArchiveRunError.noArchive(path: file.path)
    }
    func number(_ key: FileAttributeKey) -> UInt64 {
      (attributes[key] as? NSNumber)?.uint64Value ?? 0
    }
    self.init(
      device: number(.systemNumber), inode: number(.systemFileNumber),
      modified: attributes[.modificationDate] as? Date ?? .distantPast, size: number(.size))
  }
}
