//
//  DatabaseStorage.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/10/24.
//

import Foundation

package enum DatabaseStorage: Sendable {
  case file(URL)
  case memory

  package var name: String {
    switch self {
    case .file(let url):
      url.absoluteString
    case .memory:
      ":memory:"
    }
  }

  package var url: URL? {
    switch self {
    case .file(let url):
      url
    case .memory:
      nil
    }
  }
}
