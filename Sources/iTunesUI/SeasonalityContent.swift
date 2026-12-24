//
//  SeasonalityContent.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/23/26.
//

import Charts
import SwiftUI
import iTunesArchive

/// The typical year of the plays in By Month: how far each month of the year is from the trend (RFC
/// 0008, Step 3), from values only.
struct SeasonalityContent: View {
  let seasonality: Seasonality?
  let failure: String?
  let timeZone: TimeZone
  @Binding var selectedShown: String
  let copy: (() -> Void)?
  let export: (() -> Void)?

  @Environment(\.locale) private var locale

  private func name(of month: SeasonalMonth) -> String {
    ReportWording.shortMonthName(month.month, locale: locale)
  }

  /// What the pointer on the bar of a month says, from its short name.
  nonisolated static func tooltip(
    for key: String, in seasonality: Seasonality, locale: Locale = .current
  )
    -> ChartTooltipContent?
  {
    guard
      let month = seasonality.months.first(where: {
        ReportWording.shortMonthName($0.month, locale: locale) == key
      }), let index = month.index
    else { return nil }
    return ChartTooltipContent(
      title: ReportWording.monthName(month.month, locale: locale),
      lines: [
        SeasonalityWording.againstTrend(index, locale: locale),
        SeasonalityWording.range(of: month, locale: locale),
      ])
  }

  /// The ends of the axis: the furthest month from the trend, rounded up to a tenth, the same
  /// above and below so that 0 is in the middle.
  nonisolated static func axisEnd(of seasonality: Seasonality) -> Double {
    let furthest = seasonality.months.compactMap { $0.index.map { abs($0 - 1) } }.max() ?? 0
    return max((furthest * 10).rounded(.up) / 10, 0.1)
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        ByMonthPicker(selection: $selectedShown)
        MarkdownButtons(
          copy: seasonality != nil ? copy : nil, export: seasonality != nil ? export : nil)
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let seasonality {
        if seasonality.months.contains(where: { $0.index != nil }) {
          chart(of: seasonality)
        } else {
          ContentUnavailableView {
            Label {
              Text(
                "No Typical Year", bundle: #bundle,
                comment:
                  "The title shown when the plays have too few months to show a typical year.")
            } icon: {
              Image(systemName: "calendar")
            }
          } description: {
            Text(SeasonalityWording.unavailable(locale: locale))
          }
        }
      }
    }
  }

  private func chart(of seasonality: Seasonality) -> some View {
    let end = Self.axisEnd(of: seasonality)
    return VStack(alignment: .leading, spacing: 8) {
      Text(SeasonalityWording.title(of: seasonality, timeZone: timeZone, locale: locale))
        .font(.headline)
      if let summary = SeasonalityWording.summary(of: seasonality, locale: locale) {
        Text(summary)
      }
      // A month with no index has no bar, and keeps its place on the axis.
      Chart(seasonality.months) { month in
        BarMark(
          x: .value(ChartLabels.month, name(of: month)),
          y: .value(ChartLabels.againstTrend, (month.index ?? 1) - 1)
        )
        .accessibilityLabel(ReportWording.monthName(month.month, locale: locale))
        .accessibilityValue(
          month.index.map { SeasonalityWording.againstTrend($0, locale: locale) } ?? "")
        RuleMark(y: .value(ChartLabels.againstTrend, 0.0))
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
      }
      .chartYScale(domain: -end...end)
      .chartYAxis {
        AxisMarks { value in
          AxisGridLine()
          AxisValueLabel {
            if let difference = value.as(Double.self) {
              Text(SeasonalityWording.difference(difference + 1, locale: locale))
            }
          }
        }
      }
      .chartYAxisLabel { Text(ChartLabels.againstTrend) }
      .barHover { Self.tooltip(for: $0, in: seasonality, locale: locale) }
      .frame(minHeight: 200)
      VStack(alignment: .leading, spacing: 2) {
        ForEach(SeasonalityWording.notes(of: seasonality, locale: locale), id: \.self) {
          Text($0)
        }
      }
      .font(.caption)
      .foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

private func sample(_ indices: [Double?]) -> Seasonality {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  return Seasonality(
    months: indices.enumerated().map { offset, index in
      SeasonalMonth(
        month: offset + 1, index: index, years: index == nil ? 1 : 9,
        low: index.map { $0 * 0.4 }, high: index.map { $0 * 1.3 })
    }, first: calendar.date(from: DateComponents(year: 2015, month: 8)),
    last: calendar.date(from: DateComponents(year: 2026, month: 5)), measuredMonths: 116)
}

#Preview("Typical year") {
  SeasonalityContent(
    seasonality: sample([0.97, 0.83, 1.04, 1.14, 0.97, 0.96, 1.01, 0.78, 1.27, 1.27, 0.89, 0.87]),
    failure: nil, timeZone: .gmt,
    selectedShown: .constant(ByMonthPicker.Shown.typicalYear.rawValue),
    copy: {}, export: {}
  )
  .padding()
  .frame(width: 720, height: 520)
}

#Preview("A month with too few years") {
  SeasonalityContent(
    seasonality: sample([0.97, 0.83, 1.04, 1.14, 0.97, 0.96, 1.01, 0.78, 1.27, 1.27, 0.89, nil]),
    failure: nil, timeZone: .gmt,
    selectedShown: .constant(ByMonthPicker.Shown.typicalYear.rawValue),
    copy: nil, export: nil
  )
  .padding()
}

#Preview("No typical year") {
  SeasonalityContent(
    seasonality: sample(Array(repeating: nil, count: 12)), failure: nil, timeZone: .gmt,
    selectedShown: .constant(ByMonthPicker.Shown.typicalYear.rawValue), copy: nil, export: nil
  )
  .padding()
}
