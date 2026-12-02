//
//  ArchiveQueryCommandsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation
import Testing
import iTunesArchive

@testable import iTunes

struct ArchiveQueryCommandsTests {
  @Test func aRankedItemPrintsItsArtistAndAlbum() {
    #expect(RankedItem(id: 1, rank: 1, title: "Song", plays: 3).text == "1. Song (3 play(s))")
    #expect(
      RankedItem(id: 1, rank: 2, title: "Song", artist: "A", album: "B", plays: 1).text
        == "2. Song — A — B (1 play(s))")
  }

  @Test func countsPrintEveryNumber() {
    #expect(
      ArchiveCounts(artists: 1, songs: 2, albums: 3, plays: 4).text
        == "1 artist(s), 3 album(s), 2 song(s), 4 play(s).")
  }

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
