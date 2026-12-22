//
//  Logger+Category.swift
//
//
//  Created by Greg Bolsinga on 7/2/23.
//

import Foundation

#if canImport(os)
  import os
#endif

extension Logger {
  package init(category: String) {
    self.init(subsystem: "itunes-json.iTunes.resources", category: category)
  }
}
