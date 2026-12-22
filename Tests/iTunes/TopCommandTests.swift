//
//  TopCommandTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation
import Testing

@testable import iTunes
@testable import iTunesArchive

struct TopCommandTests {
  @Test func topTakesASubjectAYearAndALimit() throws {
    let command = try #require(
      try TopCommand.parseAsRoot(["song", "--year", "2025", "--limit", "3", "--file", "a.db"])
        as? TopCommand)
    #expect(command.subject == .song)
    #expect(command.year == 2025)
    #expect(command.limit == 3)
    #expect(command.archive.file == "a.db")
  }

  @Test func topRejectsAnUnknownSubjectAndALimitOfZero() {
    #expect(throws: (any Error).self) { try TopCommand.parseAsRoot(["genre"]) }
    #expect(throws: (any Error).self) { try TopCommand.parseAsRoot(["song", "--limit", "0"]) }
  }
}
