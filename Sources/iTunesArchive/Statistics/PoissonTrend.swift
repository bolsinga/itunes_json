//
//  PoissonTrend.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation

/// A steady change in a share of the plays, fitted to the plays of each period (RFC 0008, Step 3).
/// The plays of a period are Poisson with the mean `exp(log n + a + b·t)`, `n` being the plays of
/// the library in the period, so `b` is how much the share changes each period on the log scale.
/// Plays vary far more than Poisson from period to period, so the range is quasi-Poisson: as wide
/// as the plays of the item vary around its line.
enum PoissonTrend {
  struct Fit: Sendable, Hashable {
    /// The log share at the middle period.
    var intercept: Double
    /// The change of the log share each period.
    var slope: Double
    /// The standard error of the slope if the plays were Poisson.
    var standardError: Double
    /// How many times more the plays vary around the line than Poisson: the Pearson χ² over its
    /// degrees of freedom.
    var dispersion: Double
    /// The number of periods.
    var count: Int
  }

  /// Fits the line by iteratively reweighted least squares. nil when there are fewer than 3
  /// periods, no plays, or the plays have no line that fits best, such as when all of them are in
  /// the last period, so the slope runs off to infinity.
  /// - Parameter plays: The plays of the item in each period, which may be fractions of a play.
  /// - Parameter offsets: The log of the plays of the library in each period.
  static func fit(plays: [Double], offsets: [Double]) -> Fit? {
    let count = plays.count
    guard count >= 3, offsets.count == count else { return nil }
    let total = plays.reduce(0, +)
    guard total > 0 else { return nil }
    // The periods are centered, so the intercept and the slope are nearly independent.
    let middle = Double(count - 1) / 2
    let times = (0..<count).map { Double($0) - middle }
    var intercept = log(total / Double(count)) - offsets.reduce(0, +) / Double(count)
    var slope = 0.0
    var converged = false
    for _ in 0..<100 {
      var sums = (w: 0.0, wt: 0.0, wtt: 0.0, wz: 0.0, wtz: 0.0)
      for index in 0..<count {
        let linear = intercept + slope * times[index]
        let mean = exp(linear + offsets[index])
        guard mean.isFinite, mean > 0 else { return nil }
        let working = linear + (plays[index] - mean) / mean
        sums.w += mean
        sums.wt += mean * times[index]
        sums.wtt += mean * times[index] * times[index]
        sums.wz += mean * working
        sums.wtz += mean * times[index] * working
      }
      let determinant = sums.w * sums.wtt - sums.wt * sums.wt
      guard determinant > 0 else { return nil }
      let nextIntercept = (sums.wtt * sums.wz - sums.wt * sums.wtz) / determinant
      let nextSlope = (sums.w * sums.wtz - sums.wt * sums.wz) / determinant
      let change = max(abs(nextIntercept - intercept), abs(nextSlope - slope))
      intercept = nextIntercept
      slope = nextSlope
      // A slope this steep is plays that run off to infinity at one end.
      guard abs(slope) < 20 else { return nil }
      if change < 1e-10 {
        converged = true
        break
      }
    }
    guard converged else { return nil }
    var sums = (w: 0.0, wt: 0.0, wtt: 0.0)
    var chi = 0.0
    for index in 0..<count {
      let mean = exp(intercept + slope * times[index] + offsets[index])
      sums.w += mean
      sums.wt += mean * times[index]
      sums.wtt += mean * times[index] * times[index]
      chi += (plays[index] - mean) * (plays[index] - mean) / mean
    }
    let determinant = sums.w * sums.wtt - sums.wt * sums.wt
    guard determinant > 0 else { return nil }
    return Fit(
      intercept: intercept, slope: slope, standardError: (sums.w / determinant).squareRoot(),
      dispersion: chi / Double(count - 2), count: count)
  }

  /// The range of the slope that holds it with the probability `level`: the slope ± t·√φ·se, with
  /// Student's t of `count − 2` degrees of freedom, since the dispersion is estimated from the
  /// same few periods. `dispersion` is the one to use, which may be more than the fit's own.
  static func range(of fit: Fit, dispersion: Double, level: Double) -> ClosedRange<Double> {
    let t = studentQuantile(level: level, degrees: Double(fit.count - 2))
    let half = t * dispersion.squareRoot() * fit.standardError
    return (fit.slope - half)...(fit.slope + half)
  }

  /// The t for which Student's t with `degrees` degrees of freedom is between −t and t with the
  /// probability `level`. The chance of being outside is `I_x(ν/2, 1/2)` with `x = ν / (ν + t²)`.
  static func studentQuantile(level: Double, degrees: Double) -> Double {
    let x = SpecialFunctions.inverseIncompleteBeta(1 - level, degrees / 2, 0.5)
    return (degrees * (1 - x) / x).squareRoot()
  }
}
