//
//  ListeningHistory+WhatFollows.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

extension ListeningHistory {
  /// The fewest times a pair is played to be listed.
  package static let followMinimumCount = 3

  /// What artist or album comes right after another, over the days whose plays have times
  /// (`sessionSplit(now:)`). A step is a song and the next one played, in the same session or
  /// after a pause between sessions, however long, since what is played after a pause is still
  /// what came next. A step to a row with plays that have no time is not counted, since those
  /// plays may be between them. A step to the same artist or album is counted apart, and so is a
  /// step of artists to another artist of the same album, as on a compilation, since the album
  /// chose who came next. For the
  /// steps to another, chance would have `to` after `from` as often as `from` changes, times the
  /// part of the changes that go to `to` among those that could, which leaves out `from` itself.
  /// A pair is listed when it is played at least `followMinimumCount` times and more often than
  /// chance, the most above chance first.
  package func whatFollows(by subject: RankingSubject, now: Date = .now) -> WhatFollows {
    guard let split = sessionSplit(now: now) else {
      return WhatFollows(subject: subject, window: nil)
    }
    var follows = WhatFollows(
      subject: subject, window: split.window, days: split.days, split: split.fit != nil,
      undatedShare: split.undatedShare)
    guard split.fit != nil else { return follows }

    struct Pair: Hashable {
      let from: Int
      let to: Int
    }
    var counts = [Pair: Int]()
    var out = [Int: Int]()
    var into = [Int: Int]()
    var changes = 0
    let sessionStarts = Set(split.sessions.dropFirst().map(\.lowerBound))
    for row in split.rows where row > split.rows.lowerBound && plays[row] == 1 {
      follows.steps += 1
      let from = key(of: songIndices[row - 1], by: subject)
      let to = key(of: songIndices[row], by: subject)
      guard from != to else {
        follows.same += 1
        continue
      }
      if subject == .artist && songs[songIndices[row - 1]].album == songs[songIndices[row]].album {
        follows.withinAlbum += 1
        continue
      }
      if sessionStarts.contains(row) { follows.afterPause += 1 }
      counts[Pair(from: from, to: to), default: 0] += 1
      out[from, default: 0] += 1
      into[to, default: 0] += 1
      changes += 1
    }

    follows.pairs = counts.compactMap { pair, count -> FollowPair? in
      guard count >= Self.followMinimumCount else { return nil }
      // The changes that could go to `to` from `from`: all but those into `from` itself.
      let others = changes - (into[pair.from] ?? 0)
      guard others > 0 else { return nil }
      let expected =
        Double(out[pair.from] ?? 0) * Double(into[pair.to] ?? 0) / Double(others)
      guard Double(count) > expected else { return nil }
      let from = item(at: pair.from, plays: 0, by: subject)
      let to = item(at: pair.to, plays: 0, by: subject)
      return FollowPair(
        from: pair.from, to: pair.to, fromTitle: from.title, fromArtist: from.artist,
        toTitle: to.title, toArtist: to.artist, count: count, expected: expected)
    }.sorted {
      let (left, right) = (Double($0.count) - $0.expected, Double($1.count) - $1.expected)
      return left != right ? left > right : ($0.from, $0.to) < ($1.from, $1.to)
    }
    return follows
  }
}
