//
//  ListeningHistory+Returns.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation

extension ListeningHistory {
  /// The fewest months that an album is followed for its runs to be judged.
  package static let returnsMinimumMonths = 12
  /// How many times its usual share a month must be to be in a run.
  package static let returnsPeakFactor = 4.0
  /// The fewest plays of a month in a run, and of a month that is played through: those of its
  /// songs, and no fewer than this.
  package static let returnsMinimumPlays = 5.0
  /// The fewest quiet months between two runs. Runs closer than this are one.
  package static let returnsMinimumGap = 3
  /// The quiet months after an album's only run for it to have peaked once.
  package static let returnsQuietAfter = 12
  /// The part of its months that an album that stays is played through.
  static let returnsStaysShare = 0.5

  /// Which albums are gone back to again and again, which stay, and which peaked once and did not
  /// come back. Each album with plays is followed from the month it was added, or from the first
  /// month when it was added before. A run is months it is played far above its usual amount:
  /// at least `returnsPeakFactor` times its usual share of the library's plays, and at least a
  /// play of each of its songs (`returnsMinimumPlays` or more). Its usual share is the median of
  /// its months outside its runs.
  package func albumReturns(now: Date = .now) -> AlbumReturns {
    guard let counted = albumMonths(now: now, minimum: Self.returnsMinimumMonths) else {
      return AlbumReturns(window: nil)
    }
    let albumCount = counted.plays.count
    var songCounts = [Int](repeating: 0, count: albumCount)
    for song in songs.indices { songCounts[key(of: song, by: .album)] += 1 }

    var albums = [AlbumReturn.Kind: [AlbumReturn]]()
    var others = 0
    var tooFew = 0
    var followedPlays = 0.0
    var followedEstimated = 0.0
    for album in 0..<albumCount {
      let total = counted.plays[album].reduce(0, +)
      guard total > 0 else { continue }
      let from =
        counted.added[album].map {
          $0 < counted.window.start ? 0 : counted.buckets.index(of: $0)
        } ?? 0
      guard counted.added[album].map({ $0 < counted.window.end }) ?? true,
        counted.count - from >= Self.returnsMinimumMonths
      else {
        tooFew += 1
        continue
      }
      let plays = Array(counted.plays[album][from...])
      let library = Array(counted.library[from...])
      let minimum = max(Self.returnsMinimumPlays, Double(songCounts[album]))
      let found = Self.episodes(plays: plays, library: library, minimumPlays: minimum)
      let playedThrough = Double(plays.count { $0 >= minimum }) / Double(plays.count)
      let episodes = found.episodes.map { months in
        AlbumReturn.Episode(
          months: months,
          interval: DateInterval(
            start: counted.buckets.starts[from + months.lowerBound],
            end: counted.buckets.starts[from + months.upperBound]),
          plays: plays[months].reduce(0, +))
      }
      let kind: AlbumReturn.Kind
      if playedThrough >= Self.returnsStaysShare {
        kind = .stays
      } else if episodes.count >= 2 {
        kind = .comesBack
      } else if let only = episodes.first,
        plays.count - only.months.upperBound >= Self.returnsQuietAfter
      {
        kind = .peakedOnce
      } else {
        others += 1
        continue
      }
      followedPlays += plays.reduce(0, +)
      followedEstimated += counted.estimated[album]
      let shown = item(at: album, plays: 0, by: .album)
      albums[kind, default: []].append(
        AlbumReturn(
          id: album, title: shown.title, artist: shown.artist, kind: kind,
          from: counted.buckets.starts[from], months: plays.count, plays: plays.reduce(0, +),
          episodes: episodes, usual: found.usual, playedThrough: playedThrough,
          shares: zip(plays, library).map { $1 > 0 ? $0 / $1 : nil }))
    }
    for kind in albums.keys {
      albums[kind]?.sort {
        if kind == .comesBack, $0.episodes.count != $1.episodes.count {
          return $0.episodes.count > $1.episodes.count
        }
        if $0.plays != $1.plays { return $0.plays > $1.plays }
        if $0.title != $1.title { return $0.title < $1.title }
        return $0.id < $1.id
      }
    }
    let typicalReturn = AlbumReturn.median(
      (albums[.comesBack] ?? []).flatMap { album in
        let starts = album.episodes.map(\.months.lowerBound)
        return zip(starts.dropFirst(), starts).map { Double($0 - $1) }
      })
    return AlbumReturns(
      window: counted.window,
      estimatedShare: followedPlays > 0 ? followedEstimated / followedPlays : 0, albums: albums,
      typicalReturn: typicalReturn, others: others, tooFew: tooFew)
  }

  /// The runs of an album's months and its usual share. A month is high when it has at least
  /// `minimumPlays` and more than `returnsPeakFactor` times the usual share; high months with
  /// fewer than `returnsMinimumGap` quiet months between them are one run. The usual share is the
  /// median of the months outside the runs, so it is found again until the runs do not change.
  static func episodes(plays: [Double], library: [Double], minimumPlays: Double) -> (
    episodes: [Range<Int>], usual: Double
  ) {
    let shares = zip(plays, library).map { $1 > 0 ? $0 / $1 : nil as Double? }
    var inside = [Bool](repeating: false, count: plays.count)
    var usual = 0.0
    var runs = [Range<Int>]()
    for _ in 0..<10 {
      let outside = shares.indices.compactMap { inside[$0] ? nil : shares[$0] }
      usual = AlbumReturn.median(outside) ?? 0
      runs = []
      var start: Int?
      var lastHigh = 0
      for month in plays.indices {
        guard let share = shares[month], plays[month] >= minimumPlays,
          share > returnsPeakFactor * usual
        else { continue }
        if let begun = start, month - lastHigh - 1 < returnsMinimumGap {
          start = begun
        } else {
          if let begun = start { runs.append(begun..<(lastHigh + 1)) }
          start = month
        }
        lastHigh = month
      }
      if let begun = start { runs.append(begun..<(lastHigh + 1)) }
      var next = [Bool](repeating: false, count: plays.count)
      for run in runs { for month in run { next[month] = true } }
      if next == inside { break }
      inside = next
    }
    return (runs, usual)
  }
}
