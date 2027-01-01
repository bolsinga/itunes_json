//
//  ArchiveReadError.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

package enum ArchiveReadError: Error, CustomStringConvertible {
  case invalidYear(Int)
  /// A month that is not 1 to 12.
  case invalidMonth(Int)
  /// An update stopped in the middle and left a hot journal. A read-only connection cannot roll it
  /// back, and updating the archive does.
  case interruptedUpdate(path: String)
  /// The archive was written by another version of the schema. Only creating it again fixes that.
  case schemaVersion(found: String?, expected: String)

  package var description: String {
    switch self {
    case .invalidYear(let year): "\(year) is not a year."
    case .invalidMonth(let month): "\(month) is not a month. A month is 1 to 12."
    case .schemaVersion(let found, let expected):
      "The archive has schema version \(found ?? "none"), and this version needs \(expected). Create it again."
    case .interruptedUpdate(let path):
      "The archive at \(path) was left in the middle of an update. Updating the archive repairs it."
    }
  }
}
