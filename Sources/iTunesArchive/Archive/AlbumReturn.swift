//
//  AlbumReturn.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation

/// How an album is gone back to (RFC 0008, Step 5): its runs of months played far above its usual
/// amount, and the kind that they make it.
package struct AlbumReturn: Sendable, Hashable, Identifiable {
  /// What the runs of an album make it.
  package enum Kind: String, Sendable, Hashable, CaseIterable {
    /// It has two runs or more, with quiet months between them.
    case comesBack
    /// It is played through in at least half of its months.
    case stays
    /// It has one run, and has been quiet for a year or more since.
    case peakedOnce
  }

  /// A run of months that an album is played far above its usual amount. A quiet month or two
  /// inside it do not end it.
  package struct Episode: Sendable, Hashable {
    /// The months of the run, counted from the first month the album is followed.
    package var months: Range<Int>
    /// From the start of its first month to the end of its last.
    package var interval: DateInterval
    /// Its plays in those months.
    package var plays: Double

    package init(months: Range<Int>, interval: DateInterval, plays: Double) {
      self.months = months
      self.interval = interval
      self.plays = plays
    }
  }

  /// The index of the album in the albums of the history.
  package var id: Int
  package var title: String
  /// For an album that is not a compilation.
  package var artist: String?
  package var kind: Kind
  /// The start of the first month it is followed: the month it was added, or the first month of
  /// the history when it was added before.
  package var from: Date
  /// The months it is followed.
  package var months: Int
  /// Its plays in them, dated and estimated.
  package var plays: Double
  /// Its runs, in order.
  package var episodes: [Episode]
  /// Its usual share of the plays of a month: the median of the months outside its runs.
  package var usual: Double
  /// The part, 0 to 1, of its months that it is played through.
  package var playedThrough: Double
  /// Its share of the plays of each month that it is followed, or nil for a month with no plays
  /// in the library.
  package var shares: [Double?]

  package init(
    id: Int, title: String, artist: String? = nil, kind: Kind, from: Date, months: Int,
    plays: Double, episodes: [Episode], usual: Double = 0, playedThrough: Double = 0,
    shares: [Double?] = []
  ) {
    self.id = id
    self.title = title
    self.artist = artist
    self.kind = kind
    self.from = from
    self.months = months
    self.plays = plays
    self.episodes = episodes
    self.usual = usual
    self.playedThrough = playedThrough
    self.shares = shares
  }

  /// The months from the start of one run to the start of the next, the middle of them, or nil
  /// with fewer than two runs.
  package var typicalReturn: Double? {
    let starts = episodes.map(\.months.lowerBound)
    return Self.median(zip(starts.dropFirst(), starts).map { Double($0 - $1) })
  }

  /// The months since its last run ended.
  package var quietSince: Int {
    episodes.last.map { months - $0.months.upperBound } ?? months
  }

  /// The middle of `values`, or nil when there are none.
  package static func median(_ values: [Double]) -> Double? {
    guard !values.isEmpty else { return nil }
    let sorted = values.sorted()
    let middle = sorted.count / 2
    return sorted.count % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
  }
}
