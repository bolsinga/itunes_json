//
//  Logger+Token.swift
//
//
//  Created by Greg Bolsinga on 2/18/24.
//

#if canImport(os)
  import os
#endif

extension Logger {
  package init(type: String, category: String, token: String?) {
    let prefix = token != nil ? "\(token!): " : ""
    self.init(subsystem: "\(prefix)\(type)", category: category)
  }
}
