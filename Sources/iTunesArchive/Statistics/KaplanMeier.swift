//
//  KaplanMeier.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

/// The Kaplan–Meier estimate of how long until something happens, in whole periods, when some of
/// the subjects have not had it yet (RFC 0008, Step 5). Its range at each period is Greenwood's
/// variance on the log of minus the log of the share, which keeps the range between 0 and 1.
enum KaplanMeier {
  /// A subject: the last period it is seen in, and whether it had the event in that period. One
  /// that did not is still without it at the end of that period.
  struct Subject: Hashable {
    var time: Int
    var event: Bool
  }

  /// The share still without the event at the end of a period.
  struct Point: Hashable {
    var time: Int
    var share: Double
    var lower: Double
    var upper: Double
    /// The subjects seen in the period.
    var atRisk: Int
    /// The subjects that had the event in it.
    var events: Int
  }

  /// The share without the event at the end of each period from 0, while at least `minimumAtRisk`
  /// subjects are seen, with its range at `level`.
  static func curve(_ subjects: [Subject], level: Double, minimumAtRisk: Int = 1) -> [Point] {
    guard let last = subjects.map(\.time).max(), last >= 0 else { return [] }
    var events = [Int](repeating: 0, count: last + 1)
    var leaving = [Int](repeating: 0, count: last + 1)
    for subject in subjects where subject.time >= 0 {
      if subject.event { events[subject.time] += 1 }
      leaving[subject.time] += 1
    }
    let z = GammaPoisson.normalQuantile(1 - (1 - level) / 2)
    var atRisk = subjects.count { $0.time >= 0 }
    var share = 1.0
    var greenwood = 0.0
    var points = [Point]()
    for time in 0...last {
      guard atRisk >= max(1, minimumAtRisk) else { break }
      let died = events[time]
      share *= 1 - Double(died) / Double(atRisk)
      if died > 0 && died < atRisk {
        greenwood += Double(died) / (Double(atRisk) * Double(atRisk - died))
      }
      let (lower, upper) = range(share: share, greenwood: greenwood, z: z)
      points.append(
        Point(
          time: time, share: share, lower: lower, upper: upper, atRisk: atRisk, events: died))
      atRisk -= leaving[time]
    }
    return points
  }

  /// The range of a share on the log of minus its log: `share^exp(±z·se)`.
  static func range(share: Double, greenwood: Double, z: Double) -> (Double, Double) {
    guard share > 0 else { return (0, 0) }
    guard share < 1, greenwood > 0 else { return (share, share) }
    let spread = z * greenwood.squareRoot() / abs(log(share))
    return (pow(share, exp(spread)), pow(share, exp(-spread)))
  }

  /// The first period whose value is half or less, or nil when none is.
  static func median(_ points: [Point], _ value: (Point) -> Double) -> Int? {
    points.first { value($0) <= 0.5 }?.time
  }
}
