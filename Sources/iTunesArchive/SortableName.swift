//
//  SortableName.swift
//
//
//  Created by Greg Bolsinga on 12/30/23.
//

import Foundation

package struct SortableName: Codable, Equatable, Hashable, Sendable {
  package let name: String
  package let sorted: String

  package init(name: String = "", sorted: String = "") {
    self.name = name
    self.sorted = (name != sorted) ? sorted : ""
  }
}

extension SortableName: Comparable {
  private var sort: String {
    !sorted.isEmpty ? sorted : name
  }

  package static func < (lhs: SortableName, rhs: SortableName) -> Bool {
    lhs.sort < rhs.sort
  }
}

extension SortableName: CustomStringConvertible {
  package var description: String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    guard let data = try? encoder.encode(self) else { return "" }
    return (try? data.asUTF8String()) ?? ""
  }
}
