//
//  QuietView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Charts
import SwiftUI
import iTunesArchive

/// How long the albums added during the history are played before they go quiet (RFC 0008,
/// Step 5).
struct QuietView: View {
  /// A change of the start or of the archive follows the albums again.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: QuietModel
  private let counts: ArchiveCounts?

  init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: QuietModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  var body: some View {
    QuietContent(
      quiet: model.quiet, failure: model.failure, timeZone: policy.timeZone,
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(id: LoadID(policy: policy, counts: counts)) {
      await model.load(policy: policy, counts: counts)
    }
  }

  private var markdown: String {
    model.quiet.map { QuietMarkdown(timeZone: policy.timeZone, locale: locale).format($0) } ?? ""
  }
}

/// The controls, the chart and the table, from values only.
private struct QuietContent: View {
  /// The colors of the curves, the shortest quiet first.
  static let colors: [Color] = [.orange, .teal, .purple]

  @Environment(\.locale) private var locale

  let quiet: AlbumQuiet?
  let failure: String?
  let timeZone: TimeZone
  let copy: (() -> Void)?
  let export: (() -> Void)?

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        if let copy, quiet != nil {
          Button(action: copy) {
            Text("Copy", bundle: #bundle, comment: "A button that copies the report as Markdown.")
          }
        }
        if let export, quiet != nil {
          Button(action: export) {
            Text(
              "Export…", bundle: #bundle, comment: "A button that saves the report as Markdown.")
          }
        }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let quiet {
        if quiet.window == nil {
          ContentUnavailableView {
            Label {
              Text(
                "Not Enough History", bundle: #bundle,
                comment: "The title shown when the history does not reach back far enough.")
            } icon: {
              Image(systemName: "calendar.badge.exclamationmark")
            }
          } description: {
            Text(QuietWording.tooShort(locale: locale))
          }
        } else if quiet.albums == 0 {
          ContentUnavailableView {
            Label {
              Text(
                "No Albums to Follow", bundle: #bundle,
                comment: "The title shown when no album added during the history was played.")
            } icon: {
              Image(systemName: "chart.line.downtrend.xyaxis")
            }
          } description: {
            Text(
              "No album added during the history that is shown was played.", bundle: #bundle,
              comment: "Why how long albums are played before they go quiet is empty.")
          }
        } else {
          report(of: quiet)
        }
      }
    }
  }

  private func report(of quiet: AlbumQuiet) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(QuietWording.title(of: quiet, timeZone: timeZone, locale: locale)).font(.headline)
        if let warning = QuietWording.warning(for: quiet, locale: locale) {
          Label(warning, systemImage: "exclamationmark.triangle")
            .foregroundStyle(.orange)
        }
        ForEach(quiet.curves) { curve in
          if let summary = QuietWording.summary(of: curve, level: quiet.level, locale: locale) {
            Text(summary)
          }
        }
        chart(of: quiet)
          .frame(minHeight: 220)
          .accessibilityHidden(true)
        table(of: quiet)
        VStack(alignment: .leading, spacing: 2) {
          ForEach(QuietWording.notes(for: quiet, locale: locale), id: \.self) { Text($0) }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, 4)
    }
  }

  private func chart(of quiet: AlbumQuiet) -> some View {
    let names = quiet.curves.map { QuietWording.name(of: $0, locale: locale) }
    return Chart {
      ForEach(Array(zip(quiet.curves, names)), id: \.0.id) { curve, name in
        ForEach(curve.points, id: \.months) { point in
          AreaMark(
            x: .value(QuietChartLabels.months, point.months),
            yStart: .value(QuietChartLabels.share, point.range.lowerBound),
            yEnd: .value(QuietChartLabels.share, point.range.upperBound),
            series: .value(QuietChartLabels.curve, name)
          )
          .interpolationMethod(.stepEnd)
          .foregroundStyle(by: .value(QuietChartLabels.curve, name))
          .opacity(0.2)
          LineMark(
            x: .value(QuietChartLabels.months, point.months),
            y: .value(QuietChartLabels.share, point.share),
            series: .value(QuietChartLabels.curve, name)
          )
          .interpolationMethod(.stepEnd)
          .foregroundStyle(by: .value(QuietChartLabels.curve, name))
        }
      }
    }
    .chartForegroundStyleScale(
      domain: names, range: Array(Self.colors.prefix(max(1, names.count)))
    )
    .chartYScale(domain: 0...1)
    .chartYAxis {
      AxisMarks(values: [0, 0.25, 0.5, 0.75, 1]) { value in
        AxisGridLine()
        AxisValueLabel {
          if let share = value.as(Double.self) {
            Text(QuietWording.share(share, locale: locale))
          }
        }
      }
    }
    .chartXAxisLabel {
      Text(
        "Months since added", bundle: #bundle,
        comment: "The label of the axis of the months since albums were added, in a chart.")
    }
  }

  private func table(of quiet: AlbumQuiet) -> some View {
    Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 2) {
      GridRow {
        Text(QuietWording.afterHeading(locale: locale))
        ForEach(quiet.curves) { Text(QuietWording.name(of: $0, locale: locale)) }
      }
      .font(.caption.bold())
      ForEach(QuietWording.rows(of: quiet), id: \.self) { months in
        GridRow {
          Text(months.formatted(.months.locale(locale)))
          ForEach(quiet.curves) { Text(QuietWording.cell($0, months: months, locale: locale)) }
        }
        .monospacedDigit()
        .font(.caption)
      }
    }
  }
}

/// The labels of the values of the chart.
private enum QuietChartLabels {
  static let months = LocalizedStringResource(
    "Months since added", bundle: #bundle,
    comment: "The label of the axis of the months since albums were added, in a chart.")
  static let share = LocalizedStringResource(
    "Still played", bundle: #bundle,
    comment: "The label of the axis of the share of albums that have not gone quiet, in a chart.")
  static let curve = LocalizedStringResource(
    "Quiet", bundle: #bundle,
    comment: "The label of the curves of a chart, each a number of months with no plays.")
}

private func sample(estimatedShare: Double = 0.02) -> AlbumQuiet {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  let start = calendar.date(from: DateComponents(year: 2020, month: 1, day: 1)) ?? .now
  let end = calendar.date(from: DateComponents(year: 2025, month: 7, day: 1)) ?? .now
  /// A curve that falls toward a floor, with a range that widens as fewer albums are followed.
  func curve(_ quietMonths: Int, halfLife: Double, floor: Double, median: Int?) -> QuietCurve {
    let points = (0..<60).map { months -> QuietCurve.Point in
      let share = floor + (1 - floor) * pow(0.5, Double(months) / halfLife)
      let spread = 0.02 + 0.002 * Double(months)
      return QuietCurve.Point(
        months: months, share: share,
        range: max(0, share - spread)...min(1, share + spread), albums: 400 - 6 * months)
    }
    return QuietCurve(
      quietMonths: quietMonths, points: points, quiet: 300, median: median,
      medianLower: median.map { $0 - 1 }, medianUpper: median.map { $0 + 1 })
  }
  return AlbumQuiet(
    window: DateInterval(start: start, end: end), level: 0.95,
    curves: [
      curve(3, halfLife: 3, floor: 0.05, median: 3),
      curve(6, halfLife: 6, floor: 0.15, median: 8),
      curve(12, halfLife: 12, floor: 0.4, median: nil),
    ], albums: 412, addedBefore: 812, neverPlayed: 37, estimatedShare: estimatedShare)
}

#Preview("Falling Quiet") {
  QuietContent(quiet: sample(), failure: nil, timeZone: .gmt, copy: {}, export: {})
    .padding()
    .frame(width: 640, height: 720)
}

#Preview("Many estimated") {
  QuietContent(
    quiet: sample(estimatedShare: 0.3), failure: nil, timeZone: .gmt, copy: nil, export: nil
  )
  .padding()
}

#Preview("Not enough history") {
  QuietContent(
    quiet: AlbumQuiet(window: nil, level: 0.95), failure: nil, timeZone: .gmt, copy: nil,
    export: nil)
}
