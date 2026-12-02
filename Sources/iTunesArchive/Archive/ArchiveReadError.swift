//
//  ArchiveReadError.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

package enum ArchiveReadError: Error, CustomStringConvertible {
  case invalidYear(Int)
  /// An update stopped in the middle and left a hot journal. A read-only connection cannot roll it
  /// back, and updating the archive does.
  case interruptedUpdate(path: String)

  package var description: String {
    switch self {
    case .invalidYear(let year): "\(year) is not a year."
    case .interruptedUpdate(let path):
      "The archive at \(path) was left in the middle of an update. Updating the archive repairs it."
    }
  }
}
