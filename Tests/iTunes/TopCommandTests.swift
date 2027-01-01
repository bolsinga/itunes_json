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

  @Test func onlyAlbumsAreRankedByThrough() throws {
    let command = try #require(
      try TopCommand.parseAsRoot(["album", "--by", "through"]) as? TopCommand)
    #expect(command.by == .through && command.by.ranking == nil)
    #expect(throws: (any Error).self) { try TopCommand.parseAsRoot(["song", "--by", "through"]) }
    #expect(throws: (any Error).self) {
      try TopCommand.parseAsRoot(["artist", "--by", "through"])
    }
  }

  @Test func theMeasuresOfTheArchiveAreKept() throws {
    #expect(TopMeasure.plays.ranking == .plays)
    #expect(TopMeasure.time.ranking == .playTime)
  }

  @Test func playedThroughPrintsTheDaysWithTimesAndTheAlbums() throws {
    let start = "2022-01-02T00:00:00Z".iso8601Date ?? .now
    let window = DateInterval(start: start, duration: 3 * 86_400)
    let order = AlbumOrder(
      window: window, split: true,
      playThroughs: [
        AlbumPlayThrough(album: 0, title: "First", artist: "X", start: start),
        AlbumPlayThrough(album: 0, title: "First", artist: "X", start: start + 86_400),
        AlbumPlayThrough(album: 1, title: "Mix", artist: nil, start: start),
      ])
    let locale = Locale(identifier: "en_US")
    let lines = try TopCommand.playedThroughLines(
      of: order, in: .allTime, timeZone: .gmt, limit: 10, locale: locale)
    #expect(
      lines == [
        "Albums played through in order, from the plays with times, Jan 2, 2022 to Jan 4, 2022.",
        "1. First — X (played through 2 time(s))",
        "2. Mix (played through 1 time(s))",
      ])
    let none = try TopCommand.playedThroughLines(
      of: order, in: .year(2021), timeZone: .gmt, limit: 10, locale: locale)
    #expect(none.last == "No albums played through.")
    let unsplit = try TopCommand.playedThroughLines(
      of: AlbumOrder(window: window), in: .allTime, timeZone: .gmt, limit: 10, locale: locale)
    #expect(unsplit.count == 1)
  }
}
