//
//  LevelsContent.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Charts
import SwiftUI
import iTunesArchive

/// The levels of the plays a month in By Month, and where they change (RFC 0008, "Change
/// points"), from values only: a bar for each month, a line across the months of each level, and
/// a list of the levels.
struct LevelsContent: View {
  let levels: ListeningLevels?
  let failure: String?
  let timeZone: TimeZone
  @Binding var selectedShown: String
  let copy: (() -> Void)?
  let export: (() -> Void)?

  @Environment(\.locale) private var locale

  /// The color of the months that are measured. The others are lighter, since they are the
  /// estimate.
  private static let barColor = Color.blue
  private static let levelColor = Color.orange

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        ByMonthPicker(selection: $selectedShown)
        MarkdownButtons(copy: levels != nil ? copy : nil, export: levels != nil ? export : nil)
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let levels {
        if levels.levels.isEmpty {
          ContentUnavailableView {
            Label {
              Text(
                "No Levels", bundle: #bundle,
                comment:
                  "The title shown when the plays have too few months in a row to find their levels."
              )
            } icon: {
              Image(systemName: "chart.bar.xaxis")
            }
          } description: {
            Text(LevelsWording.unavailable(locale: locale))
          }
        } else {
          report(of: levels)
        }
      }
    }
  }

  private func chart(of levels: ListeningLevels) -> some View {
    Chart {
      ForEach(levels.months) { month in
        BarMark(
          x: .value(ChartLabels.month, month.start, unit: .month),
          y: .value(ChartLabels.plays, month.plays)
        )
        .foregroundStyle(Self.barColor.opacity(month.measured ? 0.55 : 0.2))
        .accessibilityLabel(LevelsWording.month(month.start, timeZone: timeZone, locale: locale))
        .accessibilityValue(Int(month.plays.rounded()).formatted(.plays.locale(locale)))
      }
      ForEach(levels.levels) { level in
        RuleMark(
          xStart: .value(ChartLabels.month, level.start),
          xEnd: .value(ChartLabels.month, level.end),
          y: .value(ChartLabels.plays, level.perMonth)
        )
        .foregroundStyle(Self.levelColor)
        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
        .accessibilityLabel(
          Text("Level", bundle: #bundle, comment: "What VoiceOver reads for a line of a level.")
        )
        .accessibilityValue(
          LevelsWording.accessibilityValue(of: level, timeZone: timeZone, locale: locale))
      }
    }
    .chartYAxisLabel(String(localized: ChartLabels.plays))
    .frame(minHeight: 200, maxHeight: 300)
  }

  private func report(of levels: ListeningLevels) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(LevelsWording.title(of: levels, timeZone: timeZone, locale: locale)).font(.headline)
      if let headline = LevelsWording.headline(of: levels, timeZone: timeZone, locale: locale) {
        Text(headline).font(.callout)
      }
      chart(of: levels)
      List(levels.levels.reversed()) { level in
        HStack(alignment: .firstTextBaseline) {
          Text(LevelsWording.range(of: level, timeZone: timeZone, locale: locale))
            .monospacedDigit()
          Spacer()
          VStack(alignment: .trailing) {
            Text(LevelsWording.perMonth(level, locale: locale))
            if let change = LevelsWording.change(of: level, locale: locale) {
              Text(change).font(.caption).foregroundStyle(.secondary)
            }
          }
          .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
      }
      VStack(alignment: .leading, spacing: 2) {
        ForEach(LevelsWording.notes(locale: locale), id: \.self) { Text($0) }
      }
      .font(.caption)
      .foregroundStyle(.secondary)
    }
  }
}

private func sampleMonth(_ offset: Int) -> Date {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  return calendar.date(from: DateComponents(year: 2019, month: 1 + offset)) ?? .now
}

private let sampleLevels = ListeningLevels(
  months: (0..<60).map { offset in
    let level: Double = offset < 6 ? 250 : offset < 30 ? 320 : offset < 38 ? 640 : 900
    return LevelMonth(
      start: sampleMonth(offset), plays: level + Double((offset * 53) % 160) - 80,
      measured: offset >= 6)
  },
  levels: [
    ListeningLevel(start: sampleMonth(6), end: sampleMonth(30), months: 24, perMonth: 320),
    ListeningLevel(
      start: sampleMonth(30), end: sampleMonth(38), months: 8, perMonth: 640, change: 2),
    ListeningLevel(
      start: sampleMonth(38), end: sampleMonth(60), months: 22, perMonth: 900, change: 1.41),
  ])

#Preview("Levels") {
  LevelsContent(
    levels: sampleLevels, failure: nil, timeZone: .gmt, selectedShown: .constant("levels"),
    copy: {}, export: {}
  )
  .padding()
}

#Preview("No levels") {
  LevelsContent(
    levels: ListeningLevels(months: [], levels: []), failure: nil, timeZone: .gmt,
    selectedShown: .constant("levels"), copy: nil, export: nil
  )
  .padding()
}
