//
//  ChangeRangeBar.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import SwiftUI

/// Where a change is drawn: a log scale with 1× in the middle, so that twice as much and half as
/// much are as far from it.
struct ChangeScale: Equatable {
  /// A mark of the header, and its label.
  struct Tick: Equatable {
    let ratio: Double
    let label: String
  }

  /// The ends of the scale. A range past one is drawn to it, with an arrow.
  let lowest: Double
  let highest: Double
  /// The marks of the header.
  let ticks: [Tick]

  /// The changes between two windows, from ⅛× to 8×.
  static let changes = ChangeScale(
    lowest: 0.125, highest: 8,
    ticks: [
      Tick(ratio: 0.125, label: "⅛×"), Tick(ratio: 0.25, label: "¼×"),
      Tick(ratio: 0.5, label: "½×"),
      Tick(ratio: 1, label: "1×"), Tick(ratio: 2, label: "2×"), Tick(ratio: 4, label: "4×"),
      Tick(ratio: 8, label: "8×"),
    ])

  /// The changes each year of a long run, from ½× to 2×.
  static let perYear = ChangeScale(
    lowest: 0.5, highest: 2,
    ticks: [
      Tick(ratio: 0.5, label: "½×"), Tick(ratio: 0.71, label: "0.7×"), Tick(ratio: 1, label: "1×"),
      Tick(ratio: 1.41, label: "1.4×"), Tick(ratio: 2, label: "2×"),
    ])

  /// Where a ratio is, from 0 at the low end to 1 at the high end. A ratio past an end is at it,
  /// and 0 or less is at the low end.
  func position(of ratio: Double) -> Double {
    guard ratio > 0 else { return 0 }
    guard ratio.isFinite else { return 1 }
    let span = log2(highest) - log2(lowest)
    return min(max((log2(ratio) - log2(lowest)) / span, 0), 1)
  }

  /// How far in from each side the ends are drawn, so that their labels and arrows fit.
  static let inset: Double = 12

  /// Where a ratio is drawn across a width, with the ends `inset` in from the sides.
  func x(of ratio: Double, in width: Double) -> Double {
    Self.inset + position(of: ratio) * max(width - 2 * Self.inset, 0)
  }

  /// Whether a range goes past the low or the high end of the scale.
  func clipped(_ range: ClosedRange<Double>) -> (low: Bool, high: Bool) {
    (range.lowerBound < lowest, range.upperBound > highest)
  }
}

/// A change drawn on `ChangeScale`: its range as a bar, its likely value as a dot, and a rule at
/// 1×. VoiceOver reads the words of the row, so the bar is hidden from it.
struct ChangeRangeBar: View {
  var scale = ChangeScale.changes
  let ratio: Double
  let range: ClosedRange<Double>
  let color: Color

  var body: some View {
    Canvas { context, size in
      let middle = size.height / 2
      func x(_ ratio: Double) -> CGFloat { scale.x(of: ratio, in: size.width) }

      var rule = Path()
      rule.move(to: CGPoint(x: x(1), y: 0))
      rule.addLine(to: CGPoint(x: x(1), y: size.height))
      context.stroke(rule, with: .color(.secondary), lineWidth: 1)

      let low = x(range.lowerBound)
      let high = x(range.upperBound)
      let bar = CGRect(x: low, y: middle - 3, width: max(high - low, 2), height: 6)
      context.fill(Path(roundedRect: bar, cornerRadius: 3), with: .color(color.opacity(0.45)))

      let clipped = scale.clipped(range)
      if clipped.low {
        context.fill(
          arrow(at: x(scale.lowest), pointing: -1, middle: middle), with: .color(color))
      }
      if clipped.high {
        context.fill(
          arrow(at: x(scale.highest), pointing: 1, middle: middle), with: .color(color))
      }

      let dot = x(ratio)
      context.fill(
        Path(ellipseIn: CGRect(x: dot - 4, y: middle - 4, width: 8, height: 8)),
        with: .color(color))
    }
    .frame(height: 14)
    .accessibilityHidden(true)
  }

  /// A small triangle at an end of the scale, which says that the range goes on past it.
  private func arrow(at x: CGFloat, pointing direction: CGFloat, middle: CGFloat) -> Path {
    var path = Path()
    path.move(to: CGPoint(x: x + direction * 8, y: middle))
    path.addLine(to: CGPoint(x: x + direction * 2, y: middle - 6))
    path.addLine(to: CGPoint(x: x + direction * 2, y: middle + 6))
    path.closeSubpath()
    return path
  }
}

/// The marks of the scale, over the bars.
struct ChangeScaleHeader: View {
  var scale = ChangeScale.changes

  var body: some View {
    GeometryReader { geometry in
      ForEach(scale.ticks, id: \.ratio) { tick in
        Text(tick.label)
          .font(.caption2)
          .foregroundStyle(.secondary)
          .fixedSize()
          .position(
            x: scale.x(of: tick.ratio, in: geometry.size.width),
            y: geometry.size.height / 2)
      }
    }
    .frame(height: 16)
    .accessibilityHidden(true)
  }
}
