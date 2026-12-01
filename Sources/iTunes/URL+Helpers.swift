//
//  URL+Helpers.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 3/16/25.
//

import Foundation
import iTunesArchive

extension URL {
  var filename: String {
    self.lastPathComponent
  }
}
