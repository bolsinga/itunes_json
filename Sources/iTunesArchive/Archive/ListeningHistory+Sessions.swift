//
//  ListeningHistory+Sessions.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

extension ListeningHistory {
  /// The fewest gaps that the two groups are fitted to.
  package static let sessionMinimumGaps = 100
  /// A gap shorter than a second, or below none when a song was skipped, is a second, so that it
  /// has a logarithm.
  static let sessionShortestGap: TimeInterval = 1
  /// The step of the bars of the gaps, on the log of their seconds, and the longest gap that has a
  /// bar of its own: a longer one is in the last.
  static let sessionBinWidth = 0.5
  static let sessionLongestBinnedGap: TimeInterval = 30 * 86_400
  /// The ends of the bars of the lengths of the sessions, in seconds: 15 minutes to 4 hours, and
  /// a last bar with no end.
  package static let sessionLengthEnds: [TimeInterval] = [15, 30, 60, 120, 240].map { $0 * 60 }
  /// How many of the longest sessions are listed.
  package static let sessionLongestCount = 10

  /// The gaps between songs, where a session ends, and the sessions over the days whose plays have
  /// times (`daysWithTimes(in:now:)`). A gap is the time from the end of a song, its time and its
  /// length, to the time of the next. A gap that ends at a row with plays that have no time is
  /// not fitted, since those plays are inside it. The log of the seconds of the gaps is fitted to
  /// two normal groups, and a gap longer than where they cross ends a session.
  package func sessions(now: Date = .now) -> ListeningSessions {
    let calendar = calendar
    guard let window = daysWithTimes(in: calendar, now: now) else {
      return ListeningSessions(window: nil)
    }
    let days = Int((window.duration / 86_400).rounded())
    let rows = firstRow(notBefore: window.start)..<firstRow(notBefore: window.end)
    var dated = 0
    var undated = 0
    for row in rows {
      dated += 1
      undated += plays[row] - 1
    }
    let undatedShare = dated + undated > 0 ? Double(undated) / Double(dated + undated) : 0

    // The gap after each row but the last.
    var gaps = [TimeInterval]()
    var logs = [Double]()
    for row in rows.dropLast() {
      let end = dates[row].addingTimeInterval(Double(songs[songIndices[row]].duration) / 1000)
      let gap = dates[row + 1].timeIntervalSince(end)
      gaps.append(gap)
      if plays[row + 1] == 1 { logs.append(log(max(gap, Self.sessionShortestGap))) }
    }
    guard logs.count >= Self.sessionMinimumGaps, let found = NormalMixture.fit(logs) else {
      return ListeningSessions(
        window: window, days: days, gaps: logs.count, bins: Self.gapBins(logs, fit: nil),
        undatedShare: undatedShare)
    }
    let fit = SessionGapFit(
      insideMean: found.low.mean, insideDeviation: found.low.deviation,
      insideWeight: found.low.weight, betweenMean: found.high.mean,
      betweenDeviation: found.high.deviation, crossing: found.crossing, overlap: found.overlap)

    var sessions = [ListeningSession]()
    var first = rows.lowerBound
    var artists = [Int: Int]()
    func close(through last: Int) {
      let end = dates[last].addingTimeInterval(Double(songs[songIndices[last]].duration) / 1000)
      let top = artists.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }?.key
      sessions.append(
        ListeningSession(
          start: dates[first], end: end, songs: last - first + 1,
          artist: top.map { item(at: $0, plays: 0, by: .artist).title }))
      artists = [:]
    }
    for row in rows {
      if row > first, gaps[row - 1 - rows.lowerBound] > fit.limit {
        close(through: row - 1)
        first = row
      }
      artists[key(of: songIndices[row], by: .artist), default: 0] += 1
    }
    if !rows.isEmpty { close(through: rows.upperBound - 1) }

    let lengths = sessions.map(\.length).sorted()
    let songCounts = sessions.map(\.songs).sorted()
    var bins = Self.sessionLengthEnds.map { ListeningSessions.LengthBin(upTo: $0, sessions: 0) }
    bins.append(ListeningSessions.LengthBin(upTo: nil, sessions: 0))
    for length in lengths {
      let index = Self.sessionLengthEnds.firstIndex { length <= $0 } ?? Self.sessionLengthEnds.count
      bins[index].sessions += 1
    }
    let longest = sessions.sorted {
      $0.length != $1.length ? $0.length > $1.length : $0.start < $1.start
    }
    return ListeningSessions(
      window: window, days: days,
      daysPlayed: Set(sessions.map { calendar.startOfDay(for: $0.start) }).count,
      gaps: logs.count, fit: fit, bins: Self.gapBins(logs, fit: fit), sessions: sessions.count,
      medianLength: lengths.isEmpty ? nil : lengths[lengths.count / 2],
      medianSongs: songCounts.isEmpty ? nil : songCounts[songCounts.count / 2], lengths: bins,
      longest: Array(longest.prefix(Self.sessionLongestCount)), undatedShare: undatedShare)
  }

  /// The bars of the logs of the gaps, from a second to `sessionLongestBinnedGap`, with what the
  /// groups of the fit expect in each.
  static func gapBins(_ logs: [Double], fit: SessionGapFit?) -> [ListeningSessions.GapBin] {
    let top = log(sessionLongestBinnedGap)
    let count = Int((top / sessionBinWidth).rounded(.up))
    var bins = (0..<count).map {
      ListeningSessions.GapBin(
        lower: Double($0) * sessionBinWidth, upper: Double($0 + 1) * sessionBinWidth, count: 0)
    }
    guard !bins.isEmpty else { return [] }
    for value in logs {
      bins[min(bins.count - 1, max(0, Int(value / sessionBinWidth)))].count += 1
    }
    if let fit {
      for index in bins.indices {
        let expected = fit.expected(
          from: bins[index].lower, to: bins[index].upper, count: logs.count)
        bins[index].inside = expected.inside
        bins[index].between = expected.between
      }
    }
    return bins
  }
}
