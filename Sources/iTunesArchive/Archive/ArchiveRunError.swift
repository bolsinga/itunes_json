//
//  ArchiveRunError.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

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
