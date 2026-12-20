//
//  ListeningHistory+Additions.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// The songs added in a year (RFC 0008, Step 7), and the albums and artists that came with them.
public struct YearAdditions: Sendable, Hashable, Identifiable {
  public var year: Int
  public var songs: Int
  /// The albums whose first song was added in the year.
  public var albums: Int
  /// The artists whose first song was added in the year.
  public var newArtists: Int
  /// The length of the songs added, in milliseconds.
  public var duration: Int

  public var id: Int { year }

  public init(year: Int, songs: Int, albums: Int, newArtists: Int, duration: Int) {
    self.year = year
    self.songs = songs
    self.albums = albums
    self.newArtists = newArtists
    self.duration = duration
  }
}

/// The songs added this year so far, and in the same days of the year before.
public struct AdditionsSoFar: Sendable, Hashable {
  /// The year of `now`.
  public var year: Int
  /// The songs added from January 1 until `now`.
  public var songs: Int
  /// The songs added from January 1 of the year before until the same time of it.
  public var lastYearSongs: Int

  public init(year: Int, songs: Int, lastYearSongs: Int) {
    self.year = year
    self.songs = songs
    self.lastYearSongs = lastYearSongs
  }
}

extension ListeningHistory {
  /// The songs added in each year, from the year of the first to the year of the last, oldest
  /// first. A year with none is 0. A year is in the time zone of the policy. Each row of a history
  /// of `ListeningMeasure.additions` is a song.
  public func yearsAdded() -> [YearAdditions] {
    guard let first = dates.first, let last = dates.last else { return [] }
    let calendar = calendar
    let firstYear = calendar.component(.year, from: first)
    let lastYear = calendar.component(.year, from: last)
    var seenAlbums = Set<Int>()
    var seenArtists = Set<Int>()
    var row = 0
    return (firstYear...lastYear).map { year in
      let end = firstRow(notBefore: startOfYear(year + 1, in: calendar), from: row)
      var albums = 0
      var newArtists = 0
      var duration = 0
      for index in row..<end {
        let song = songs[songIndices[index]]
        duration += song.duration
        if seenAlbums.insert(song.album).inserted { albums += 1 }
        if seenArtists.insert(song.artist).inserted { newArtists += 1 }
      }
      defer { row = end }
      return YearAdditions(
        year: year, songs: end - row, albums: albums, newArtists: newArtists, duration: duration)
    }
  }

  /// The songs added from January 1 until `now`, and from January 1 of the year before until the
  /// same time of it (February 28 for February 29), in the time zone of the policy. It is nil when
  /// nothing was added before `now`.
  public func addedSoFar(now: Date = .now) -> AdditionsSoFar? {
    guard let first = dates.first, first <= now else { return nil }
    let calendar = calendar
    let year = calendar.component(.year, from: now)
    let thisYear = startOfYear(year, in: calendar)
    let lastYear = startOfYear(year - 1, in: calendar)
    let then = calendar.date(byAdding: .year, value: -1, to: now) ?? lastYear
    return AdditionsSoFar(
      year: year, songs: firstRow(notBefore: now) - firstRow(notBefore: thisYear),
      lastYearSongs: firstRow(notBefore: then) - firstRow(notBefore: lastYear))
  }
}
