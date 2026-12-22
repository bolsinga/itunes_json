//
//  ListeningHistory+Quiet.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

extension ListeningHistory {
  /// The probability that the range of a share holds it.
  static let quietLevel = 0.95
  /// The fewest complete months in the history for the curves.
  package static let quietMinimumMonths = 12
  /// The lengths of quiet, in months with no plays, that a curve is drawn for.
  package static let quietLengths = [3, 6, 12]
  /// The fewest albums still followed in a month for the curve to go on: fewer make a share that
  /// jumps.
  package static let quietMinimumAlbums = 10
  /// A month with fewer plays than this, dated and estimated, has none, so an estimate spread thin
  /// over a long gap between snapshots does not count as a play.
  static let quietPlayed = 0.5

  /// How long the albums added during the history are played before they go quiet: for each
  /// length of quiet in `quietLengths`, the Kaplan–Meier share of the albums still played each
  /// month after the month they were added. An album goes quiet in the first month after its first
  /// play that starts that many months with no plays. One that has not gone quiet is followed to
  /// the last month that such a run could start in. An album added before the months is counted
  /// and not followed, since whether it was already quiet is not seen.
  package func albumQuiet(now: Date = .now) -> AlbumQuiet {
    let level = Self.quietLevel
    guard let counted = albumMonths(now: now, minimum: Self.quietMinimumMonths) else {
      return AlbumQuiet(window: nil, level: level)
    }
    var followed = [[Double]]()
    var addedBefore = 0
    var neverPlayed = 0
    var plays = 0.0
    var estimated = 0.0
    for album in counted.plays.indices {
      let total = counted.plays[album].reduce(0, +)
      guard let date = counted.added[album], date < counted.window.end else { continue }
      guard date >= counted.window.start else {
        if total > 0 { addedBefore += 1 }
        continue
      }
      let months = Array(counted.plays[album][counted.buckets.index(of: date)...])
      guard months.contains(where: { $0 >= Self.quietPlayed }) else {
        neverPlayed += 1
        continue
      }
      followed.append(months)
      plays += total
      estimated += counted.estimated[album]
    }
    let curves = Self.quietLengths.map { length in
      Self.quietCurve(followed.map { Self.quiet($0, length: length) }, length: length, level: level)
    }
    return AlbumQuiet(
      window: counted.window, level: level, curves: curves, albums: followed.count,
      addedBefore: addedBefore, neverPlayed: neverPlayed,
      estimatedShare: plays > 0 ? estimated / plays : 0)
  }

  /// When an album's months go quiet for `length`: the month after its first play that starts
  /// `length` months with no plays, or, when none does, the last month such a run could start in,
  /// with no event.
  static func quiet(_ months: [Double], length: Int) -> KaplanMeier.Subject {
    guard let first = months.firstIndex(where: { $0 >= quietPlayed }) else {
      return KaplanMeier.Subject(time: -1, event: false)
    }
    var run = 0
    for month in (first + 1)..<max(first + 1, months.count) {
      run = months[month] < quietPlayed ? run + 1 : 0
      if run == length { return KaplanMeier.Subject(time: month - length + 1, event: true) }
    }
    return KaplanMeier.Subject(time: months.count - length, event: false)
  }

  /// The curve of the albums for a length of quiet.
  static func quietCurve(_ subjects: [KaplanMeier.Subject], length: Int, level: Double)
    -> QuietCurve
  {
    let points = KaplanMeier.curve(subjects, level: level, minimumAtRisk: quietMinimumAlbums)
    return QuietCurve(
      quietMonths: length,
      points: points.map {
        QuietCurve.Point(
          months: $0.time, share: $0.share, range: $0.lower...$0.upper, albums: $0.atRisk)
      },
      quiet: subjects.count(where: \.event),
      median: KaplanMeier.median(points, \.share),
      medianLower: KaplanMeier.median(points, \.lower),
      medianUpper: KaplanMeier.median(points, \.upper))
  }
}
