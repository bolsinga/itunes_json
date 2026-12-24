//
//  ChangeRangeBar.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import SwiftUI

/// A change drawn on `ChangeScale`: its range as a bar, its likely value as a dot, and a rule at
/// 1×. VoiceOver reads the words of the row, so the bar is hidden from it.
struct ChangeRangeBar: View {
  let ratio: Double
  let range: ClosedRange<Double>
  let color: Color

  var body: some View {
    Canvas { context, size in
      let middle = size.height / 2
      func x(_ ratio: Double) -> CGFloat { ChangeScale.x(of: ratio, in: size.width) }

      var rule = Path()
      rule.move(to: CGPoint(x: x(1), y: 0))
      rule.addLine(to: CGPoint(x: x(1), y: size.height))
      context.stroke(rule, with: .color(.secondary), lineWidth: 1)

      let low = x(range.lowerBound)
      let high = x(range.upperBound)
      let bar = CGRect(x: low, y: middle - 3, width: max(high - low, 2), height: 6)
      context.fill(Path(roundedRect: bar, cornerRadius: 3), with: .color(color.opacity(0.45)))

      let clipped = ChangeScale.clipped(range)
      if clipped.low {
        context.fill(
          arrow(at: x(ChangeScale.lowest), pointing: -1, middle: middle), with: .color(color))
      }
      if clipped.high {
        context.fill(
          arrow(at: x(ChangeScale.highest), pointing: 1, middle: middle), with: .color(color))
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
