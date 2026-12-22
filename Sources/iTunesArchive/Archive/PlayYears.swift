//
//  PlayYears.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

struct PlayYears: ArchiveQuery {
  private let timeZone: TimeZone

  init(timeZone: TimeZone = .current) {
    self.timeZone = timeZone
  }

  var sql: String { "SELECT MIN(date) AS first, MAX(date) AS last FROM plays" }

  var arguments: [String: Database.Value] { [:] }

  func decode(_ rows: [Database.Row]) throws -> [Int] {
    guard let row = rows.first,
      let first = try row.optionalString("first")?.iso8601Date,
      let last = try row.optionalString("last")?.iso8601Date
    else { return [] }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    return Array(calendar.component(.year, from: first)...calendar.component(.year, from: last))
  }
}
