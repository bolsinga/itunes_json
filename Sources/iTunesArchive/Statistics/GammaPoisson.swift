//
//  GammaPoisson.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation

/// What a typical artist or album plays like, as a Gamma distribution of its share of all the
/// plays: its mean is `shape / rate`, and a larger `shape` means the items differ less. It is the
/// starting guess that a few plays move a little and many plays move a lot (RFC 0008, Step 3).
public struct GammaPrior: Sendable, Hashable {
  public var shape: Double
  /// In plays: the prior counts as much as `rate` plays of the library.
  public var rate: Double

  public init(shape: Double, rate: Double) {
    self.shape = shape
    self.rate = rate
  }

  public var mean: Double { shape / rate }
}

/// Plays as a Poisson count of a share of the library's plays, with a Gamma prior on the share.
enum GammaPoisson {
  /// The shape used when the items do not differ more than chance would make them: almost no
  /// difference between items, so every item is pulled nearly all the way to the mean.
  static let flatShape = 1000.0

  /// Fits the prior by the method of moments, from the plays of each item and the plays of the
  /// library. The variance of the shares, less the part that the Poisson noise of `plays` alone
  /// would give, is the variance of the true shares. nil when there are no plays.
  /// - Parameter counts: The plays of each item, which may be fractions of a play.
  /// - Parameter plays: The plays of the library.
  static func fit(counts: [Double], plays: Double) -> GammaPrior? {
    guard !counts.isEmpty, plays > 0 else { return nil }
    let items = Double(counts.count)
    let mean = counts.reduce(0, +) / (items * plays)
    guard mean > 0 else { return nil }
    let variance =
      counts.count < 2
      ? 0
      : counts.reduce(0) { $0 + ($1 / plays - mean) * ($1 / plays - mean) } / (items - 1)
    let excess = variance - mean / plays
    guard excess > 0 else { return GammaPrior(shape: flatShape, rate: flatShape / mean) }
    return GammaPrior(shape: mean * mean / excess, rate: mean / excess)
  }

  /// How many times the share of one window is the share of the other, with its range.
  struct Ratio: Sendable, Hashable {
    /// The middle of the range.
    var estimate: Double
    var lower: Double
    var upper: Double
  }

  /// The ratio of the share of an item lately to its share before, with a range that holds the
  /// ratio with the probability `level`. The share of each window is Gamma(a, b), with
  /// a = shape + plays and b = rate + library plays, so b₁λ₁ / (b₁λ₁ + b₀λ₀) is Beta(a₁, a₀), and
  /// a quantile q of it is the ratio (b₀ / b₁) · q / (1 − q). The ratio is its median.
  static func ratio(
    lately: Double, of latelyPlays: Double, before: Double, of beforePlays: Double,
    prior: GammaPrior, level: Double
  ) -> Ratio {
    let shapeLately = prior.shape + lately
    let shapeBefore = prior.shape + before
    let scale = (prior.rate + beforePlays) / (prior.rate + latelyPlays)
    func quantile(_ p: Double) -> Double {
      let q = SpecialFunctions.inverseIncompleteBeta(p, shapeLately, shapeBefore)
      return q >= 1 ? .infinity : scale * q / (1 - q)
    }
    let tail = (1 - level) / 2
    return Ratio(estimate: quantile(0.5), lower: quantile(tail), upper: quantile(1 - tail))
  }
}
