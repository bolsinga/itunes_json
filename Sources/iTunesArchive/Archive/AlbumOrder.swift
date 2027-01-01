//
//  AlbumOrder.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

/// Which albums are played in order and which are shuffled (RFC 0008, Step 6). A run is three
/// songs or more of one album played one after another in a session.
package struct AlbumOrder: Sendable, Hashable {
  /// What the albums are listed by.
  package enum Kind: String, Sendable, Hashable, CaseIterable {
    /// The most of their runs in order.
    case inOrder
    /// The most of their runs shuffled.
    case shuffled
    /// The most runs through most of the album.
    case whole
  }

  /// The days whose plays have times, or nil when there are none.
  package var window: DateInterval?
  /// The days in the window.
  package var days: Int
  /// Whether the gaps were split into sessions. Without sessions there are no runs.
  package var split: Bool
  /// The songs played in the sessions.
  package var songs: Int
  /// The runs, and those in order, shuffled, and in order through most of the album.
  package var runs: Int
  package var inOrder: Int
  package var shuffled: Int
  package var whole: Int
  /// The runs that went on after a pause: a session ended in them and the next picked the album
  /// up where it stopped.
  package var resumed: Int
  /// The songs played in the runs in order and in the shuffled runs.
  package var inOrderSongs: Int
  package var shuffledSongs: Int
  /// The share, 0 to 1, of the runs that would be in order if each were in a random order of its
  /// album's songs.
  package var chanceInOrder: Double
  /// The runs left out because their album's songs have no order: no track numbers, or two songs
  /// with the same one.
  package var unnumbered: Int
  /// The albums with at least `ListeningHistory.albumOrderMinimumRuns` runs.
  package var albums: [AlbumRuns]
  /// Every run that played an album through, of every album, in the order they started.
  package var playThroughs: [AlbumPlayThrough]
  /// The share, 0 to 1, of the plays of the window that have no time of their own.
  package var undatedShare: Double

  package init(
    window: DateInterval?, days: Int = 0, split: Bool = false, songs: Int = 0, runs: Int = 0,
    inOrder: Int = 0, shuffled: Int = 0, whole: Int = 0, resumed: Int = 0, inOrderSongs: Int = 0,
    shuffledSongs: Int = 0, chanceInOrder: Double = 0, unnumbered: Int = 0,
    albums: [AlbumRuns] = [], playThroughs: [AlbumPlayThrough] = [], undatedShare: Double = 0
  ) {
    self.window = window
    self.days = days
    self.split = split
    self.songs = songs
    self.runs = runs
    self.inOrder = inOrder
    self.shuffled = shuffled
    self.whole = whole
    self.resumed = resumed
    self.inOrderSongs = inOrderSongs
    self.shuffledSongs = shuffledSongs
    self.chanceInOrder = chanceInOrder
    self.unnumbered = unnumbered
    self.albums = albums
    self.playThroughs = playThroughs
    self.undatedShare = undatedShare
  }

  /// The `limit` albums with the most of `kind`, by share and then by runs, and none with no runs
  /// of that kind.
  package func albums(by kind: Kind, limit: Int) -> [AlbumRuns] {
    let ranked: [AlbumRuns]
    switch kind {
    case .inOrder:
      ranked = albums.filter { $0.inOrder > 0 }.sorted {
        ($0.inOrderShare, $0.runs, $1.title) > ($1.inOrderShare, $1.runs, $0.title)
      }
    case .shuffled:
      ranked = albums.filter { $0.shuffled > 0 }.sorted {
        ($0.shuffledShare, $0.runs, $1.title) > ($1.shuffledShare, $1.runs, $0.title)
      }
    case .whole:
      ranked = albums.filter { $0.whole > 0 }.sorted {
        ($0.whole, $0.runs, $1.title) > ($1.whole, $1.runs, $0.title)
      }
    }
    return Array(ranked.prefix(limit))
  }

  /// The `limit` albums played through the most times, of the runs that started in `period`, a
  /// year in `timeZone`. `plays` is the times each was played through. Ties go to the album played
  /// through latest, then by title, so the order is the same every time. The rank is the position.
  package func mostPlayedThrough(in period: PlayPeriod, timeZone: TimeZone, limit: Int) throws
    -> [RankedItem]
  {
    let runs: [AlbumPlayThrough]
    switch period {
    case .allTime:
      runs = playThroughs
    case .year(let year):
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = timeZone
      guard let start = calendar.date(from: DateComponents(year: year)),
        let end = calendar.date(byAdding: .year, value: 1, to: start)
      else { throw ArchiveReadError.invalidYear(year) }
      runs = playThroughs.filter { $0.start >= start && $0.start < end }
    }
    let byAlbum = Dictionary(grouping: runs, by: \.album)
    let ranked = byAlbum.compactMap { album, runs -> (run: AlbumPlayThrough, times: Int)? in
      guard let latest = runs.max(by: { $0.start < $1.start }) else { return nil }
      return (latest, runs.count)
    }.sorted {
      ($0.times, $0.run.start, $1.run.title, $1.run.album)
        > ($1.times, $1.run.start, $0.run.title, $0.run.album)
    }
    return ranked.prefix(max(limit, 0)).enumerated().map { index, item in
      RankedItem(
        id: item.run.album, rank: index + 1, title: item.run.title, artist: item.run.artist,
        plays: item.times)
    }
  }
}
