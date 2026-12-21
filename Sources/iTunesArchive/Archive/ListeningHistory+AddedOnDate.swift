//
//  ListeningHistory+AddedOnDate.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// An album of the songs added on a date, and how many of its songs were (RFC 0008, Step 7).
public struct AddedAlbum: Sendable, Hashable, Identifiable {
  /// The index of the album in the albums of the history.
  public var id: Int
  public var title: String
  /// The artist of an album that is not a compilation.
  public var artist: String?
  public var songs: Int

  public init(id: Int, title: String, artist: String? = nil, songs: Int) {
    self.id = id
    self.title = title
    self.artist = artist
    self.songs = songs
  }
}

/// The songs added on a date of one year, and the albums they are on.
public struct DateAdditions: Sendable, Hashable, Identifiable {
  public var year: Int
  public var songs: Int
  /// How many albums the songs are on, which can be more than `albums` has.
  public var albumCount: Int
  /// The albums with the most songs added, the most first.
  public var albums: [AddedAlbum]
  /// Whether the date was a day added in bulk (`ListeningHistory.bulkDays()`).
  public var bulk: Bool

  public var id: Int { year }

  public init(year: Int, songs: Int, albumCount: Int, albums: [AddedAlbum], bulk: Bool = false) {
    self.year = year
    self.songs = songs
    self.albumCount = albumCount
    self.albums = albums
    self.bulk = bulk
  }
}

extension ListeningHistory {
  /// The songs added on a month and day in each year, oldest year first, for the years that added
  /// any on it. A day is in the time zone of the policy. Each row of a history of
  /// `ListeningMeasure.additions` is a song.
  /// - Parameter limit: How many albums a year has. Ties go to the title, then to the index, so
  ///   the order is the same every time.
  public func addedOn(month: Int, day: Int, limit: Int) -> [DateAdditions] {
    guard let first = years.first, let last = years.last else { return [] }
    let calendar = calendar
    let bulk = Set(bulkDays().map(\.day))
    return (first...last).compactMap { year in
      let components = DateComponents(year: year, month: month, day: day)
      // The calendar moves a date that does not exist to the next one, so it is checked.
      guard let start = calendar.date(from: components),
        calendar.dateComponents([.month, .day], from: start)
          == DateComponents(month: month, day: day),
        let end = calendar.date(byAdding: .day, value: 1, to: start)
      else { return nil }
      let rows = firstRow(notBefore: start)..<firstRow(notBefore: end)
      guard !rows.isEmpty else { return nil }
      var counts = [Int: Int]()
      for row in rows { counts[songs[songIndices[row]].album, default: 0] += 1 }
      let albums = counts.map { index, songs in
        let album = self.albums[index]
        return AddedAlbum(
          id: index, title: album.name, artist: album.compilation ? nil : artists[album.owner],
          songs: songs)
      }
      .sorted { ($1.songs, $0.title, $0.id) < ($0.songs, $1.title, $1.id) }
      return DateAdditions(
        year: year, songs: rows.count, albumCount: counts.count,
        albums: Array(albums.prefix(max(limit, 0))),
        bulk: bulk.contains(calendar.startOfDay(for: start)))
    }
  }
}
