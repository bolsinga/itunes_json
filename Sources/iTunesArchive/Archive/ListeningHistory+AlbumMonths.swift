//
//  ListeningHistory+AlbumMonths.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation

/// The plays of each album in each complete month of the history (RFC 0008, Step 5), which how
/// fast albums fade and which albums are gone back to share.
struct AlbumMonths {
  /// The start of each month, and the end of the last.
  var buckets: EstimateBuckets
  /// The plays of each album in each month, dated and estimated.
  var plays: [[Double]]
  /// The plays of each album that are estimated.
  var estimated: [Double]
  /// The plays of the library in each month.
  var library: [Double]
  /// When each album's first song was added, or nil when none of its songs has a date.
  var added: [Date?]

  /// The number of months.
  var count: Int { buckets.count }
  /// From the start of the first month to the end of the last.
  var window: DateInterval {
    DateInterval(start: buckets.starts[0], end: buckets.starts[buckets.count])
  }
}

extension ListeningHistory {
  /// The plays of each album in the calendar months in the time zone of the policy, from the first
  /// that starts on or after the start of the history to the last that has ended by `now` and by
  /// the end of the day of the last snapshot. The undated plays are spread in, as the long run
  /// does. Nil when there are fewer than `minimum` months.
  func albumMonths(now: Date, minimum: Int) -> AlbumMonths? {
    let calendar = calendar
    let end = min(calendar.startOfDay(for: now), endOfLastSnapshot(in: calendar) ?? .distantFuture)
    guard let historyStart = policy.since == .distantPast ? dates.first : policy.since,
      historyStart < end
    else { return nil }
    var months = [Date]()
    var month = calendar.dateInterval(of: .month, for: historyStart)?.start ?? historyStart
    if month < historyStart, let next = calendar.date(byAdding: .month, value: 1, to: month) {
      month = next
    }
    while let next = calendar.date(byAdding: .month, value: 1, to: month), next <= end {
      months.append(month)
      month = next
    }
    guard let first = months.first, months.count >= max(minimum, 1) else { return nil }
    let last = month

    let albumCount = itemCount(of: .album)
    let buckets = EstimateBuckets(starts: months + [last], halfLife: undatedHalfLife)
    var plays = Array(repeating: [Double](repeating: 0, count: months.count), count: albumCount)
    var estimated = Array(repeating: 0.0, count: albumCount)
    var library = [Double](repeating: 0, count: months.count)
    let spans = spans(in: calendar)
    for row in firstRow(notBefore: first)..<count {
      let album = key(of: songIndices[row], by: .album)
      let inside = dates[row] < last
      if inside {
        let bucket = buckets.index(of: dates[row])
        plays[album][bucket] += 1
        library[bucket] += 1
      }
      let others = Double(self.plays[row] - 1)
      guard others > 0 else { continue }
      if let span = spans[row] {
        buckets.spread(others, over: span) { bucket, share in
          plays[album][bucket] += share
          library[bucket] += share
          estimated[album] += share
        }
      } else if inside {
        let bucket = buckets.index(of: dates[row])
        plays[album][bucket] += others
        library[bucket] += others
        estimated[album] += others
      }
    }

    var added = [Date?](repeating: nil, count: albumCount)
    for song in songs.indices {
      guard let date = songs[song].added else { continue }
      let album = key(of: song, by: .album)
      if added[album].map({ date < $0 }) ?? true { added[album] = date }
    }
    return AlbumMonths(
      buckets: buckets, plays: plays, estimated: estimated, library: library, added: added)
  }
}
