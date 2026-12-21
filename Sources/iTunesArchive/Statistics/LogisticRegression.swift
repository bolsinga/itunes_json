//
//  LogisticRegression.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// A logistic regression: a formula that turns some numbers about a day into the chance that
/// something happens on it, `1 / (1 + exp(−x·β))`. It is fitted by Newton's method on the
/// likelihood with a ridge penalty, `½·λⱼ·βⱼ²` for each coefficient, so that a weekday that never
/// has a play does not give a chance of none and a coefficient with no end (RFC 0008, Step 4).
struct LogisticRegression: Sendable {
  var coefficients: [Double]
  /// The covariance of the coefficients from the curvature of the penalized likelihood at its
  /// top, which takes the days to be independent given the numbers about them.
  var covariance: [[Double]]
  /// The covariance from how much the clusters of days (weeks) vary, the sandwich of the
  /// curvature around the scores of each cluster, which holds when the days of a cluster are not
  /// independent.
  var clusterCovariance: [[Double]]

  /// The chance for the numbers `x`.
  func probability(_ x: [Double]) -> Double {
    Self.logistic(Matrix.dot(x, coefficients))
  }

  static func logistic(_ eta: Double) -> Double {
    eta >= 0 ? 1 / (1 + exp(-eta)) : exp(eta) / (1 + exp(eta))
  }

  /// `log(1 + exp(eta))` without overflow.
  private static func softplus(_ eta: Double) -> Double {
    eta > 0 ? eta + log1p(exp(-eta)) : log1p(exp(eta))
  }

  /// Fits the coefficients of `rows`, each the numbers of a day, to `outcomes`, whether each day
  /// had the thing. `clusters` is the cluster of each day, and `penalties` the λ of each
  /// coefficient, 0 for one that is not penalized. Nil when there are no rows or the curvature
  /// cannot be inverted.
  static func fit(
    rows: [[Double]], outcomes: [Bool], clusters: [Int], penalties: [Double],
    iterations: Int = 100, tolerance: Double = 1e-10
  ) -> LogisticRegression? {
    let count = penalties.count
    guard !rows.isEmpty, rows.count == outcomes.count, rows.count == clusters.count,
      rows.allSatisfy({ $0.count == count })
    else { return nil }

    // Most of the numbers of a day are 0 (one weekday of 7), so each row keeps only the others.
    let sparse = rows.map { x in x.indices.filter { x[$0] != 0 }.map { (index: $0, value: x[$0]) } }
    func eta(_ row: [(index: Int, value: Double)], _ beta: [Double]) -> Double {
      row.reduce(0) { $0 + $1.value * beta[$1.index] }
    }

    func objective(_ beta: [Double]) -> Double {
      var total = 0.0
      for (row, y) in zip(sparse, outcomes) {
        let eta = eta(row, beta)
        total += (y ? eta : 0) - softplus(eta)
      }
      for j in 0..<count { total -= 0.5 * penalties[j] * beta[j] * beta[j] }
      return total
    }

    /// The gradient of the penalized likelihood, and its curvature, `Xᵀ·W·X + Λ`, which is the
    /// negative of its Hessian.
    func gradientAndCurvature(_ beta: [Double]) -> (gradient: [Double], curvature: [[Double]]) {
      var gradient = [Double](repeating: 0, count: count)
      var curvature = [Double](repeating: 0, count: count * count)
      for (row, y) in zip(sparse, outcomes) {
        let p = logistic(eta(row, beta))
        let residual = (y ? 1 : 0) - p
        let weight = p * (1 - p)
        for j in row {
          gradient[j.index] += residual * j.value
          for k in row where k.index >= j.index {
            curvature[j.index * count + k.index] += weight * j.value * k.value
          }
        }
      }
      var matrix = [[Double]](repeating: [Double](repeating: 0, count: count), count: count)
      for j in 0..<count {
        gradient[j] -= penalties[j] * beta[j]
        for k in j..<count {
          matrix[j][k] = curvature[j * count + k] + (j == k ? penalties[j] : 0)
          matrix[k][j] = matrix[j][k]
        }
      }
      return (gradient, matrix)
    }

    var beta = [Double](repeating: 0, count: count)
    var current = objective(beta)
    for _ in 0..<iterations {
      let (gradient, curvature) = gradientAndCurvature(beta)
      guard let step = Matrix.solve(curvature, gradient) else { return nil }
      // Newton's step, halved until the penalized likelihood does not fall.
      var scale = 1.0
      var next = beta
      var value = current
      while scale > 1e-8 {
        next = zip(beta, step).map { $0 + scale * $1 }
        value = objective(next)
        if value >= current - 1e-12 { break }
        scale /= 2
      }
      let change = zip(next, beta).map { abs($0 - $1) }.max() ?? 0
      beta = next
      current = value
      if change < tolerance { break }
    }

    guard let inverse = Matrix.inverse(gradientAndCurvature(beta).curvature) else { return nil }

    // The scores of each cluster, Σ (y − p)·x.
    var scores = [Int: [Double]]()
    for (index, row) in sparse.enumerated() {
      let residual = (outcomes[index] ? 1 : 0) - logistic(eta(row, beta))
      var score = scores[clusters[index], default: [Double](repeating: 0, count: count)]
      for j in row { score[j.index] += residual * j.value }
      scores[clusters[index]] = score
    }
    var meat = [[Double]](repeating: [Double](repeating: 0, count: count), count: count)
    for score in scores.values {
      for j in 0..<count where score[j] != 0 {
        for k in 0..<count { meat[j][k] += score[j] * score[k] }
      }
    }
    // A few clusters underestimate how much they vary, by about G/(G − 1).
    let groups = Double(scores.count)
    let correction = groups > 1 ? groups / (groups - 1) : 1
    let sandwich = Matrix.multiply(Matrix.multiply(inverse, meat), inverse).map {
      $0.map { $0 * correction }
    }
    return LogisticRegression(
      coefficients: beta, covariance: inverse, clusterCovariance: sandwich)
  }
}

/// The little linear algebra that the regression needs, on symmetric positive definite matrices,
/// by the Cholesky decomposition.
enum Matrix {
  static func dot(_ a: [Double], _ b: [Double]) -> Double {
    zip(a, b).reduce(0) { $0 + $1.0 * $1.1 }
  }

  /// The lower triangle `L` with `L·Lᵀ = a`, or nil when `a` is not positive definite.
  static func cholesky(_ a: [[Double]]) -> [[Double]]? {
    let n = a.count
    var l = [[Double]](repeating: [Double](repeating: 0, count: n), count: n)
    for i in 0..<n {
      for j in 0...i {
        var sum = a[i][j]
        for k in 0..<j { sum -= l[i][k] * l[j][k] }
        if i == j {
          guard sum > 0 else { return nil }
          l[i][i] = sum.squareRoot()
        } else {
          l[i][j] = sum / l[j][j]
        }
      }
    }
    return l
  }

  /// `x` with `a·x = b`.
  static func solve(_ a: [[Double]], _ b: [Double]) -> [Double]? {
    guard let l = cholesky(a) else { return nil }
    return solve(lower: l, b)
  }

  private static func solve(lower l: [[Double]], _ b: [Double]) -> [Double] {
    let n = b.count
    var y = [Double](repeating: 0, count: n)
    for i in 0..<n {
      var sum = b[i]
      for k in 0..<i { sum -= l[i][k] * y[k] }
      y[i] = sum / l[i][i]
    }
    var x = [Double](repeating: 0, count: n)
    for i in stride(from: n - 1, through: 0, by: -1) {
      var sum = y[i]
      for k in (i + 1)..<n { sum -= l[k][i] * x[k] }
      x[i] = sum / l[i][i]
    }
    return x
  }

  static func inverse(_ a: [[Double]]) -> [[Double]]? {
    guard let l = cholesky(a) else { return nil }
    let n = a.count
    var columns = [[Double]]()
    for j in 0..<n {
      var unit = [Double](repeating: 0, count: n)
      unit[j] = 1
      columns.append(solve(lower: l, unit))
    }
    // The inverse is symmetric, so its columns are its rows.
    return columns
  }

  static func multiply(_ a: [[Double]], _ b: [[Double]]) -> [[Double]] {
    let n = a.count
    let m = b.first?.count ?? 0
    var c = [[Double]](repeating: [Double](repeating: 0, count: m), count: n)
    for i in 0..<n {
      for k in 0..<b.count where a[i][k] != 0 {
        for j in 0..<m { c[i][j] += a[i][k] * b[k][j] }
      }
    }
    return c
  }

  /// `vᵀ·a·v`.
  static func quadratic(_ v: [Double], _ a: [[Double]]) -> Double {
    var total = 0.0
    for i in 0..<v.count where v[i] != 0 {
      for j in 0..<v.count { total += v[i] * a[i][j] * v[j] }
    }
    return total
  }
}
