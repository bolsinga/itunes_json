//
//  AddedBarChart.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Charts
import SwiftUI
import iTunesArchive

/// A bar for each year or month of the songs added (RFC 0008, Step 7): the songs not added in bulk,
/// with the songs added in bulk on top of them in a light fill that dots are drawn over. A bar that
/// dwarfs the others is cut (`AddedScale`): it stops near the top with a break mark and has its
/// number. A period that is not over is lighter and says "so far".
struct AddedBarChart<Period: AddedPeriod>: View {
  let periods: [Period]
  /// The name of the axis of the periods.
  let axisName: String
  /// The name of the bar of a period, which is its place on the axis.
  let key: (Period) -> String
  /// The keys that the axis labels, and the label of each.
  let axisKeys: [String]
  let axisLabel: (String) -> String
  /// The `id` of the period that is not over.
  var partial: Int?
  let tooltip: (String) -> ChartTooltipContent?
  var color = AddedView.defaultColor

  @Environment(\.locale) private var locale

  /// How wide a bar is, as a share of the width of its period. The dots and the break mark are drawn
  /// over the bar, so they need the width.
  private static var barWidth: Double { 0.8 }

  private var unit: String { ListeningWording(measure: .additions, locale: locale).unit }

  var body: some View {
    let scale = AddedScale(periods)
    let unit = unit
    return Chart(periods) { period in
      let key = key(period)
      let height = scale?.height(of: period) ?? Double(period.songs)
      let regular = Double(period.songs - period.bulkSongs)
      let opacity = period.id == partial ? 0.5 : 1
      BarMark(
        x: .value(axisName, key), yStart: .value(unit, 0), yEnd: .value(unit, regular),
        width: .ratio(Self.barWidth)
      )
      .cornerRadius(0)
      .foregroundStyle(color)
      .opacity(opacity)
      .annotation(position: .top) {
        if period.id == partial, period.bulkSongs == 0 {
          Text(ReportWording.soFar(locale: locale)).font(.caption2)
        }
      }
      .accessibilityLabel(key)
      .accessibilityValue(AddedWording.summary(of: period, locale: locale))
      if period.bulkSongs > 0 {
        BarMark(
          x: .value(axisName, key), yStart: .value(unit, regular), yEnd: .value(unit, height),
          width: .ratio(Self.barWidth)
        )
        .cornerRadius(0)
        .foregroundStyle(DottedFill.base(color))
        .opacity(opacity)
        .accessibilityLabel(key)
        .accessibilityValue(AddedWording.bulk(of: period, locale: locale) ?? "")
        .annotation(position: .top) {
          if scale?.cut.contains(period.id) == true {
            Text(period.songs.formatted(.number.locale(locale))).font(.caption).monospacedDigit()
              .accessibilityHidden(true)
          } else if period.id == partial {
            Text(ReportWording.soFar(locale: locale)).font(.caption2)
          }
        }
      }
    }
    .chartXAxis {
      AxisMarks(values: axisKeys) { value in
        AxisValueLabel {
          if let key = value.as(String.self) { Text(axisLabel(key)) }
        }
      }
    }
    .chartYScale(domain: 0...(scale?.axisTop ?? Double(max(periods.map(\.songs).max() ?? 0, 1))))
    .chartYAxisLabel(unit)
    .chartOverlay { proxy in marks(over: proxy, scale: scale) }
    .barHover(tooltip)
    .frame(minHeight: 160, maxHeight: 280)
  }

  /// The dots over the songs added in bulk, and the break mark across each cut bar. They are drawn
  /// over the chart, as the stripes of an estimate are, so they are sharp at any size.
  private func marks(over proxy: ChartProxy, scale: AddedScale?) -> some View {
    GeometryReader { geometry in
      if let plot = proxy.plotFrame {
        let frame = geometry[plot]
        let parts: [(dots: CGRect, cut: Bool)] = periods.compactMap { period in
          guard period.bulkSongs > 0,
            let band = proxy.positionRange(forX: key(period)),
            let top = proxy.position(forY: scale?.height(of: period) ?? Double(period.songs)),
            let bottom = proxy.position(forY: Double(period.songs - period.bulkSongs))
          else { return nil }
          let width = (band.upperBound - band.lowerBound) * Self.barWidth
          let rect = CGRect(
            x: frame.minX + (band.lowerBound + band.upperBound) / 2 - width / 2,
            y: frame.minY + min(top, bottom), width: width, height: abs(bottom - top))
          return (rect, scale?.cut.contains(period.id) == true)
        }
        Canvas { context, _ in
          for part in parts {
            DottedFill.draw(dots: part.dots, color: color, in: context)
            if part.cut { AddedBarBreak.draw(across: part.dots, in: context) }
          }
        }
      }
    }
    .allowsHitTesting(false)
  }
}

/// The break mark of a cut bar.
enum AddedBarBreak {
  /// Two zigzag lines across the top of a cut bar, with the background between them, so the bar
  /// reads as broken.
  static func draw(across bar: CGRect, in context: GraphicsContext) {
    let middle = bar.minY + min(12, bar.height / 3)
    let gap: CGFloat = 4
    let step: CGFloat = 4
    func zigzag(at y: CGFloat) -> Path {
      var path = Path()
      var x = bar.minX - step
      var up = true
      path.move(to: CGPoint(x: x, y: y))
      while x < bar.maxX + step {
        x += step
        path.addLine(to: CGPoint(x: x, y: y + (up ? -2 : 2)))
        up.toggle()
      }
      return path
    }
    var inside = context
    inside.clip(to: Path(bar.insetBy(dx: -1, dy: -1)))
    var band = zigzag(at: middle - gap / 2)
    band.addPath(zigzag(at: middle + gap / 2))
    inside.stroke(zigzag(at: middle), with: .style(.background), lineWidth: gap)
    inside.stroke(band, with: .color(.secondary), lineWidth: 1)
  }
}
