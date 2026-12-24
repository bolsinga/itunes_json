//
//  Matrix.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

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
