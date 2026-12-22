//
//  ShareSparkline.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import SwiftUI

/// A small line chart of an item's share of the plays of each period, with the steady drift that
/// fits it best as a dashed line (RFC 0008, Step 3). Each chart has its own scale, from none at the
/// bottom to the most it had at the top, so it shows the shape and not the size. Runs of periods
/// can be shaded behind the lines.
struct ShareSparkline: View {
  /// The share of each period, or nil for one that has none to show.
  let shares: [Double?]
  /// The share of the drift for the same periods.
  let fitted: [Double?]
  let color: Color
  /// The runs of periods that are shaded.
  var shaded: [Range<Int>] = []

  /// The runs of periods that have a value, each as its periods and values, so that a line breaks
  /// where there is none.
  nonisolated static func runs(_ values: [Double?]) -> [[(index: Int, value: Double)]] {
    var runs = [[(index: Int, value: Double)]]()
    var run = [(index: Int, value: Double)]()
    for (index, value) in values.enumerated() {
      if let value {
        run.append((index, value))
      } else if !run.isEmpty {
        runs.append(run)
        run = []
      }
    }
    if !run.isEmpty { runs.append(run) }
    return runs
  }

  /// The highest value of either line, which is the top of the chart.
  nonisolated static func top(_ shares: [Double?], _ fitted: [Double?]) -> Double {
    (shares + fitted).compactMap { $0 }.max() ?? 0
  }

  var body: some View {
    Canvas { context, size in
      let top = Self.top(shares, fitted)
      guard top > 0, shares.count > 1 else { return }
      let inset = 2.0
      func point(_ index: Int, _ value: Double) -> CGPoint {
        CGPoint(
          x: inset + (size.width - 2 * inset) * Double(index) / Double(shares.count - 1),
          y: size.height - inset - (size.height - 2 * inset) * value / top)
      }
      func path(_ values: [Double?]) -> Path {
        var path = Path()
        for run in Self.runs(values) {
          guard let first = run.first else { continue }
          path.move(to: point(first.index, first.value))
          for next in run.dropFirst() { path.addLine(to: point(next.index, next.value)) }
        }
        return path
      }
      let step = (size.width - 2 * inset) / Double(shares.count - 1)
      for run in shaded where !run.isEmpty {
        let left = max(0, point(run.lowerBound, 0).x - step / 2)
        let right = min(size.width, point(run.upperBound - 1, 0).x + step / 2)
        context.fill(
          Path(CGRect(x: left, y: 0, width: right - left, height: size.height)),
          with: .color(color.opacity(0.25)))
      }
      var baseline = Path()
      baseline.move(to: CGPoint(x: inset, y: size.height - inset))
      baseline.addLine(to: CGPoint(x: size.width - inset, y: size.height - inset))
      context.stroke(baseline, with: .color(.secondary.opacity(0.4)), lineWidth: 0.5)
      context.stroke(
        path(fitted), with: .color(color.opacity(0.7)),
        style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
      context.stroke(path(shares), with: .color(color), lineWidth: 1.5)
    }
    .accessibilityHidden(true)
  }
}
