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

  @Test func topTakesAReleasedYear() throws {
    let command = try #require(
      try TopCommand.parseAsRoot(["album", "--year", "2026", "--released", "2026"]) as? TopCommand)
    #expect(command.released == 2026 && command.year == 2026)
    #expect(throws: (any Error).self) {
      try TopCommand.parseAsRoot(["album", "--by", "through", "--released", "2026"])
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
    let year = try TopCommand.playedThroughLines(
      of: order, in: .year(2022), timeZone: .gmt, limit: 1, locale: locale)
    #expect(
      year == [
        "Albums played through in order, from the plays with times, Jan 2, 2022 to Jan 4, 2022.",
        "1. First — X (played through 2 time(s))",
      ])
    let none = try TopCommand.playedThroughLines(
      of: order, in: .year(2021), timeZone: .gmt, limit: 10, locale: locale)
    #expect(
      none == ["No plays with times in 2021, so the order they were played in is not known."])
    let unsplit = try TopCommand.playedThroughLines(
      of: AlbumOrder(window: window), in: .allTime, timeZone: .gmt, limit: 10, locale: locale)
    #expect(unsplit.count == 1)
  }

  @Test func aYearShowsOnlyItsDaysWithTimes() throws {
    let start = "2025-12-30T00:00:00Z".iso8601Date ?? .now
    let order = AlbumOrder(
      window: DateInterval(start: start, duration: 5 * 86_400), split: true,
      playThroughs: [
        AlbumPlayThrough(album: 0, title: "Old", artist: nil, start: start),
        AlbumPlayThrough(album: 1, title: "New", artist: nil, start: start + 3 * 86_400),
      ])
    let lines = try TopCommand.playedThroughLines(
      of: order, in: .year(2026), timeZone: .gmt, limit: 10, locale: Locale(identifier: "en_US"))
    #expect(
      lines == [
        "Albums played through in order, from the plays with times, Jan 1, 2026 to Jan 3, 2026.",
        "1. New (played through 1 time(s))",
      ])
  }
}
