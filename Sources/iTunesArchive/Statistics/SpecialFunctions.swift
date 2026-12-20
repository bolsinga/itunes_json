//
//  SpecialFunctions.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation

/// The functions of the gamma function that the statistics need, which Foundation does not have
/// (RFC 0008, "Statistics").
enum SpecialFunctions {
  /// ψ(x), the derivative of the log of the gamma function, for x > 0. It is the mean of the log of
  /// a Gamma variable: E[ln λ] = ψ(a) − ln b for λ ~ Gamma(a, b). The recurrence
  /// ψ(x) = ψ(x + 1) − 1/x moves x up to 10, where the asymptotic series is exact to the precision of a Double.
  static func digamma(_ x: Double) -> Double {
    var x = x
    var result = 0.0
    while x < 10 {
      result -= 1 / x
      x += 1
    }
    let f = 1 / (x * x)
    return result + log(x) - 0.5 / x
      - f * (1.0 / 12 - f * (1.0 / 120 - f * (1.0 / 252 - f * (1.0 / 240 - f / 132))))
  }

  /// ψ′(x), the derivative of ψ, for x > 0. It is the variance of the log of a Gamma variable:
  /// Var[ln λ] = ψ′(a). The recurrence is ψ′(x) = ψ′(x + 1) + 1/x².
  static func trigamma(_ x: Double) -> Double {
    var x = x
    var result = 0.0
    while x < 10 {
      result += 1 / (x * x)
      x += 1
    }
    let inverse = 1 / x
    let f = inverse * inverse
    return result + inverse + f / 2
      + inverse * f * (1.0 / 6 - f * (1.0 / 30 - f * (1.0 / 42 - f / 30)))
  }
}

extension SpecialFunctions {
  /// I_x(a, b), the regularized incomplete beta function: the probability that a Beta(a, b)
  /// variable is at most x. By the continued fraction of Numerical Recipes (6.4), on the side of x
  /// where it converges fast.
  /// - Parameter logBeta: ln Γ(a + b) − ln Γ(a) − ln Γ(b), which a caller that asks for many x of
  ///   the same a and b works out once.
  static func incompleteBeta(_ x: Double, _ a: Double, _ b: Double, logBeta: Double? = nil)
    -> Double
  {
    guard x > 0 else { return 0 }
    guard x < 1 else { return 1 }
    let logBeta = logBeta ?? (lgamma(a + b) - lgamma(a) - lgamma(b))
    let front = exp(logBeta + a * log(x) + b * log1p(-x))
    if x < (a + 1) / (a + b + 2) {
      return front * betaFraction(x, a, b) / a
    }
    return 1 - front * betaFraction(1 - x, b, a) / b
  }

  /// The continued fraction of the incomplete beta function, by the modified method of Lentz.
  private static func betaFraction(_ x: Double, _ a: Double, _ b: Double) -> Double {
    let tiny = 1e-300
    let sum = a + b
    var c = 1.0
    var d = 1 - sum * x / (a + 1)
    if abs(d) < tiny { d = tiny }
    d = 1 / d
    var result = d
    for m in 1...100_000 {
      let m = Double(m)
      let even = m * (b - m) * x / ((a + 2 * m - 1) * (a + 2 * m))
      d = 1 + even * d
      if abs(d) < tiny { d = tiny }
      c = 1 + even / c
      if abs(c) < tiny { c = tiny }
      d = 1 / d
      result *= d * c
      let odd = -(a + m) * (sum + m) * x / ((a + 2 * m) * (a + 2 * m + 1))
      d = 1 + odd * d
      if abs(d) < tiny { d = tiny }
      c = 1 + odd / c
      if abs(c) < tiny { c = tiny }
      d = 1 / d
      let step = d * c
      result *= step
      if abs(step - 1) < 1e-15 { break }
    }
    return result
  }

  /// The x at which I_x(a, b) is p: the p quantile of a Beta(a, b) variable. By bisection, which
  /// cannot fail to converge, in `bracket` when the caller knows where the quantile is, until the
  /// interval is within `tolerance` of its size.
  static func inverseIncompleteBeta(
    _ p: Double, _ a: Double, _ b: Double, bracket: ClosedRange<Double> = 0...1,
    tolerance: Double = 1e-13
  ) -> Double {
    let logBeta = lgamma(a + b) - lgamma(a) - lgamma(b)
    var low = bracket.lowerBound
    var high = bracket.upperBound
    // A bracket that does not hold the quantile is widened to all of 0 to 1.
    if low > 0, incompleteBeta(low, a, b, logBeta: logBeta) > p { low = 0 }
    if high < 1, incompleteBeta(high, a, b, logBeta: logBeta) < p { high = 1 }
    for _ in 0..<1100 {
      let middle = (low + high) / 2
      guard middle > low, middle < high, high - low > tolerance * high else { break }
      if incompleteBeta(middle, a, b, logBeta: logBeta) < p { low = middle } else { high = middle }
    }
    return (low + high) / 2
  }
}
