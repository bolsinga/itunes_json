//
//  ArchiveReadError.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

package enum ArchiveReadError: Error, CustomStringConvertible {
  case invalidYear(Int)

  package var description: String {
    switch self {
    case .invalidYear(let year): "\(year) is not a year."
    }
  }
}
