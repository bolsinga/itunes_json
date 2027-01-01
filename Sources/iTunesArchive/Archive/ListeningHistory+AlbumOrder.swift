//
//  ListeningHistory+AlbumOrder.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

extension ListeningHistory {
  /// The fewest different songs of a run.
  package static let albumOrderRunSongs = 3
  /// The fewest runs of a listed album.
  package static let albumOrderMinimumRuns = 3
  /// The most tracks that a step in order may skip: 1 lets a song be left out.
  package static let albumOrderSkip = 1
  /// The part of an album's tracks that a run in order plays for the album to be played through.
  package static let albumOrderWhole = 0.8

  /// The place of a song on its album: its disc, then its track.
  private struct Place: Hashable, Comparable {
    let disc: Int
    let track: Int

    static func < (lhs: Place, rhs: Place) -> Bool {
      (lhs.disc, lhs.track) < (rhs.disc, rhs.track)
    }

    /// Whether `next` follows this one in order: a later track on the same disc, skipping at most
    /// `albumOrderSkip`, or one of the first tracks of the next disc.
    func isFollowed(by next: Place) -> Bool {
      let most = 1 + ListeningHistory.albumOrderSkip
      if next.disc == disc { return (1...most).contains(next.track - track) }
      return next.disc == disc + 1 && (1...most).contains(next.track)
    }
  }

  /// Which albums are played in order and which are shuffled, over the sessions of the days whose
  /// plays have times (`sessionSplit(now:)`). A run is the songs of one album played one after
  /// another, at least `albumOrderRunSongs` of them different. It ends at a song of another album
  /// and before a row with plays that have no time, since those plays are inside its gap. It also
  /// ends where a session does, unless the next session picks the album up again: its first song
  /// is of the same album and follows the last one played, however long the pause. A run is in
  /// order when each song follows the one before on the album, skipping at most
  /// `albumOrderSkip` tracks, and shuffled otherwise. A run in order that plays at least
  /// `albumOrderWhole` of the album's tracks plays it through, and is kept in `playThroughs`.
  package func albumOrder(now: Date = .now) -> AlbumOrder {
    guard let split = sessionSplit(now: now) else { return AlbumOrder(window: nil) }
    var order = AlbumOrder(
      window: split.window, days: split.days, split: split.fit != nil,
      undatedShare: split.undatedShare)
    guard split.fit != nil else { return order }

    var albumRuns = [Int: AlbumRuns]()
    var chance = 0.0
    func close(_ run: Range<Int>, resumed: Bool) {
      guard let first = run.first else { return }
      let album = songs[songIndices[first]].album
      let distinct = Set(run.map { songIndices[$0] })
      guard distinct.count >= Self.albumOrderRunSongs else { return }
      let places = run.map {
        Place(disc: songs[songIndices[$0]].disc, track: songs[songIndices[$0]].track)
      }
      // Two different songs in one place, or a song with no place, leave no order to follow.
      let placed = Set(distinct.map { Place(disc: songs[$0].disc, track: songs[$0].track) })
      guard placed.count == distinct.count, places.allSatisfy({ $0.disc > 0 && $0.track > 0 })
      else {
        order.unnumbered += 1
        return
      }
      let trackCount = albums[album].trackCount
      let inOrder = zip(places, places.dropFirst()).allSatisfy { $0.isFollowed(by: $1) }
      let whole =
        inOrder && trackCount >= Self.albumOrderRunSongs
        && Double(distinct.count) >= Self.albumOrderWhole * Double(trackCount)
      let tracks = max(trackCount, run.count, places.map(\.track).max() ?? 0)
      chance += Self.chanceInOrder(songs: run.count, of: tracks)

      order.runs += 1
      if resumed { order.resumed += 1 }
      if inOrder {
        order.inOrder += 1
        order.inOrderSongs += run.count
      } else {
        order.shuffled += 1
        order.shuffledSongs += run.count
      }
      let item = item(at: album, plays: 0, by: .album)
      if whole {
        order.whole += 1
        order.playThroughs.append(
          AlbumPlayThrough(
            album: album, title: item.title, artist: item.artist, start: dates[first],
            year: Self.year(of: distinct.map { songs[$0].year })))
      }
      var runs =
        albumRuns[album]
        ?? AlbumRuns(
          id: album, title: item.title, artist: item.artist, trackCount: trackCount, runs: 0,
          inOrder: 0, shuffled: 0, whole: 0, songs: 0, latest: dates[first])
      runs.runs += 1
      if inOrder { runs.inOrder += 1 } else { runs.shuffled += 1 }
      if whole { runs.whole += 1 }
      runs.songs += run.count
      runs.latest = max(runs.latest, dates[first])
      albumRuns[album] = runs
    }

    // The sessions are one after another, so their rows are one range.
    guard let first = split.sessions.first, let last = split.sessions.last else { return order }
    let rows = first.lowerBound..<(last.upperBound + 1)
    let sessionStarts = Set(split.sessions.dropFirst().map(\.lowerBound))
    order.songs = rows.count
    var start = rows.lowerBound
    var resumed = false
    for row in rows where row > start {
      let song = songs[songIndices[row]]
      let before = songs[songIndices[row - 1]]
      var ends = song.album != before.album || plays[row] > 1
      if !ends && sessionStarts.contains(row) {
        // A new session goes on with the run only when it picks up where the album stopped.
        let picksUp =
          before.disc > 0 && before.track > 0
          && Place(disc: before.disc, track: before.track).isFollowed(
            by: Place(disc: song.disc, track: song.track))
        if picksUp { resumed = true } else { ends = true }
      }
      if ends {
        close(start..<row, resumed: resumed)
        start = row
        resumed = false
      }
    }
    close(start..<rows.upperBound, resumed: resumed)
    order.chanceInOrder = order.runs > 0 ? chance / Double(order.runs) : 0
    order.albums = albumRuns.values.filter { $0.runs >= Self.albumOrderMinimumRuns }.sorted {
      $0.id < $1.id
    }
    return order
  }

  /// The year that most of `years` are, the latest of the ones tied, or nil when none is known
  /// (0). An album played through counts for the year of most of its songs, so a reissue with a
  /// few new songs is still of its own year.
  static func year(of years: [Int]) -> Int? {
    let counts = Dictionary(grouping: years.filter { $0 > 0 }, by: { $0 }).mapValues(\.count)
    return counts.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key
  }

  /// The chance that `songs` different songs of an album of `tracks` tracks, in a random order,
  /// are in order: each a later track than the one before, skipping at most `albumOrderSkip`. It
  /// counts the runs in order with the tracks as one list, and divides by the ordered choices of
  /// `songs` of the `tracks`.
  static func chanceInOrder(songs: Int, of tracks: Int) -> Double {
    guard songs > 0, tracks >= songs else { return 0 }
    let most = 1 + albumOrderSkip
    // ways[j] is the runs in order of the length so far that end at track j.
    var ways = [Double](repeating: 1, count: tracks)
    for _ in 1..<songs {
      var next = [Double](repeating: 0, count: tracks)
      for j in 0..<tracks {
        for step in 1...most where j - step >= 0 { next[j] += ways[j - step] }
      }
      ways = next
    }
    var choices = 1.0
    for k in 0..<songs { choices *= Double(tracks - k) }
    return ways.reduce(0, +) / choices
  }
}
