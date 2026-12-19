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
