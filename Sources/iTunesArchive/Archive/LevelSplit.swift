//
//  LevelSplit.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation

/// Splits a series into stretches that each stay about one level (RFC 0008, "Change points"). It
/// is optimal partitioning: of every way to cut the series into stretches of at least `minLength`,
/// the one with the least squared distance of each value from the mean of its stretch, plus
/// `penalty` for each cut. The values are first divided by their noise, so the penalty is in the
/// units of the noise.
enum LevelSplit {
  /// The noise of a series: the median of the steps from one value to the next, scaled to a
  /// standard deviation (the median absolute deviation, over √2 since a step has two values'
  /// noise). A step across a change is rare, so the median is the noise and not the changes. It is
  /// the standard deviation of the steps when more than half of them are 0, and 0 when all are.
  static func noise(of values: [Double]) -> Double {
    let steps = zip(values, values.dropFirst()).map { abs($1 - $0) }.sorted()
    guard !steps.isEmpty else { return 0 }
    let median = steps[steps.count / 2]
    if median > 0 { return median / (0.674_489_75 * 2.0.squareRoot()) }
    let mean = steps.reduce(0, +) / Double(steps.count)
    let variance = steps.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(steps.count)
    return variance.squareRoot() / 2.0.squareRoot()
  }

  /// The stretches of `values`, in order, which cover all of it. A series shorter than twice
  /// `minLength`, or with no noise, is one stretch.
  static func stretches(of values: [Double], minLength: Int, penalty: Double) -> [Range<Int>] {
    let count = values.count
    let noise = noise(of: values)
    guard count >= 2 * minLength, noise > 0 else { return count > 0 ? [0..<count] : [] }
    let scaled = values.map { $0 / noise }
    // The sums of the values and of their squares up to each index, for the cost of a stretch.
    var sums = [0.0]
    var squares = [0.0]
    for value in scaled {
      sums.append(sums[sums.count - 1] + value)
      squares.append(squares[squares.count - 1] + value * value)
    }
    func cost(_ start: Int, _ end: Int) -> Double {
      let sum = sums[end] - sums[start]
      return squares[end] - squares[start] - sum * sum / Double(end - start)
    }
    // The least cost of the values before each index, and where its last stretch starts.
    var least = [Double](repeating: .infinity, count: count + 1)
    var lastStart = [Int](repeating: 0, count: count + 1)
    least[0] = -penalty
    for end in minLength...count {
      for start in 0...(end - minLength) where start == 0 || start >= minLength {
        guard least[start] < .infinity else { continue }
        let total = least[start] + cost(start, end) + penalty
        if total < least[end] {
          least[end] = total
          lastStart[end] = start
        }
      }
    }
    var stretches = [Range<Int>]()
    var end = count
    while end > 0 {
      let start = lastStart[end]
      stretches.insert(start..<end, at: 0)
      end = start
    }
    return stretches
  }
}
