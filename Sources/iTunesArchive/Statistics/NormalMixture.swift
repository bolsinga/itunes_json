//
//  NormalMixture.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

/// A mixture of two normal groups, fitted by expectation–maximization (RFC 0008, Step 6). On the
/// logarithm of the gaps between songs, the low group is the gaps inside a session and the high
/// one the gaps between sessions, and where the two cross is where a session ends.
enum NormalMixture {
  /// One of the two groups.
  struct Group: Hashable {
    var mean: Double
    var deviation: Double
    /// The part, 0 to 1, of the values in the group.
    var weight: Double

    /// The density of the group at `x`, times its weight.
    func density(at x: Double) -> Double {
      weight * exp(-0.5 * pow((x - mean) / deviation, 2))
        / (deviation * (2 * Double.pi).squareRoot())
    }

    /// The part of the group above `x`.
    func above(_ x: Double) -> Double {
      0.5 * erfc((x - mean) / (deviation * 2.0.squareRoot()))
    }
  }

  struct Fit: Hashable {
    /// The group with the lower mean.
    var low: Group
    var high: Group
    /// Where the weighted densities of the two are equal, between their means.
    var crossing: Double
    /// The part of all the values on the wrong side of the crossing: the low group above it and
    /// the high group below it.
    var overlap: Double
  }

  /// The smallest deviation of a group, so that a group of equal values does not collapse.
  static let smallestDeviation = 0.05

  /// Fits two groups to `values`, starting from their lowest and highest quarters, until the log
  /// likelihood gains less than `tolerance` or after `iterations`. Nil with fewer than 4 values,
  /// when the values are all close to one another, or when the groups do not cross between their
  /// means.
  static func fit(_ values: [Double], iterations: Int = 500, tolerance: Double = 1e-9) -> Fit? {
    guard values.count >= 4 else { return nil }
    let sorted = values.sorted()
    let spread = max(smallestDeviation, (sorted[sorted.count - 1] - sorted[0]) / 4)
    func group(_ part: ArraySlice<Double>, weight: Double) -> Group {
      let mean = part.reduce(0, +) / Double(part.count)
      let variance = part.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(part.count)
      return Group(
        mean: mean, deviation: max(smallestDeviation, variance.squareRoot(), spread / 4),
        weight: weight)
    }
    let quarter = max(1, sorted.count / 4)
    var low = group(sorted.prefix(quarter), weight: 0.5)
    var high = group(sorted.suffix(quarter), weight: 0.5)
    guard high.mean - low.mean > smallestDeviation else { return nil }

    var previous = -Double.infinity
    for _ in 0..<iterations {
      // The part of each value that is in the low group.
      var lowWeight = 0.0
      var lowSum = 0.0
      var highSum = 0.0
      var likelihood = 0.0
      var parts = [Double](repeating: 0, count: values.count)
      for (index, x) in values.enumerated() {
        let a = low.density(at: x)
        let b = high.density(at: x)
        let total = a + b
        let part = total > 0 ? a / total : (abs(x - low.mean) < abs(x - high.mean) ? 1 : 0)
        parts[index] = part
        lowWeight += part
        lowSum += part * x
        highSum += (1 - part) * x
        likelihood += log(max(total, .leastNormalMagnitude))
      }
      let highWeight = Double(values.count) - lowWeight
      guard lowWeight > 0, highWeight > 0 else { return nil }
      let lowMean = lowSum / lowWeight
      let highMean = highSum / highWeight
      var lowSquares = 0.0
      var highSquares = 0.0
      for (index, x) in values.enumerated() {
        lowSquares += parts[index] * (x - lowMean) * (x - lowMean)
        highSquares += (1 - parts[index]) * (x - highMean) * (x - highMean)
      }
      low = Group(
        mean: lowMean, deviation: max(smallestDeviation, (lowSquares / lowWeight).squareRoot()),
        weight: lowWeight / Double(values.count))
      high = Group(
        mean: highMean, deviation: max(smallestDeviation, (highSquares / highWeight).squareRoot()),
        weight: highWeight / Double(values.count))
      if likelihood - previous < tolerance { break }
      previous = likelihood
    }
    if low.mean > high.mean { swap(&low, &high) }
    guard let crossing = crossing(low, high) else { return nil }
    return Fit(
      low: low, high: high, crossing: crossing,
      overlap: low.weight * low.above(crossing) + high.weight * (1 - high.above(crossing)))
  }

  /// Where `low.density(at:)` equals `high.density(at:)` between their means: the root of the
  /// quadratic of the difference of their logs, or nil when there is none there.
  static func crossing(_ low: Group, _ high: Group) -> Double? {
    let (m1, s1, w1) = (low.mean, low.deviation, low.weight)
    let (m2, s2, w2) = (high.mean, high.deviation, high.weight)
    // log(w1/s1) − (x−m1)²/(2s1²) = log(w2/s2) − (x−m2)²/(2s2²), as a·x² + b·x + c = 0.
    let a = 1 / (2 * s2 * s2) - 1 / (2 * s1 * s1)
    let b = m1 / (s1 * s1) - m2 / (s2 * s2)
    let c = m2 * m2 / (2 * s2 * s2) - m1 * m1 / (2 * s1 * s1) + log((w1 * s2) / (w2 * s1))
    var roots = [Double]()
    if abs(a) < 1e-12 {
      if abs(b) > 1e-12 { roots = [-c / b] }
    } else {
      let discriminant = b * b - 4 * a * c
      guard discriminant >= 0 else { return nil }
      let root = discriminant.squareRoot()
      roots = [(-b - root) / (2 * a), (-b + root) / (2 * a)]
    }
    return roots.filter { $0 >= m1 && $0 <= m2 }.min()
  }
}
