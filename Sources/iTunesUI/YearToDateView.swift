//
//  YearToDateView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Charts
import SwiftUI
import iTunesArchive

/// The plays of each year from January 1 through a day, to compare the year so far with the same
/// days of other years (RFC 0008, Step 1).
struct YearToDateView: View {
  /// A change of the start, of the archive or of the day reads again.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
    let month: Int
    let day: Int
    let estimate: Bool
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// Whether the plays that have no time are estimated, which the settings of the app choose.
  @AppStorage(ListeningSettings.estimatePlaysKey) private var estimatePlays = ListeningSettings
    .defaultEstimatePlays
  /// These are per window, so they are `@SceneStorage`. 0 is yesterday, which is the day until one
  /// is chosen.
  @SceneStorage("yearToDate.month") private var month = 0
  @SceneStorage("yearToDate.day") private var day = 0

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: YearToDateModel
  private let counts: ArchiveCounts?

  init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: YearToDateModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  /// The day that was chosen, or nil for the default.
  private var chosen: MonthDay? {
    month > 0 && day > 0 ? MonthDay(month: month, day: day) : nil
  }

  /// Whether a year that is shown has a February 29, which until the years are known is yes.
  private var hasLeapYear: Bool {
    model.result.map { $0.years.contains { ListeningHistory.isLeap($0.year) } } ?? true
  }

  /// The day that is shown: the chosen one, or the one the model worked out. February 29 is
  /// February 28 when no year has one.
  private var shown: MonthDay {
    let day = chosen ?? model.result?.through ?? MonthDay(month: 1, day: 1)
    return day.month == 2 && day.day == 29 && !hasLeapYear ? MonthDay(month: 2, day: 28) : day
  }

  var body: some View {
    YearToDateContent(
      result: model.result, failure: model.failure, through: shown, hasLeapYear: hasLeapYear,
      month: Binding(
        get: { shown.month },
        set: { [shown] in
          month = $0
          day = MonthDay(month: $0, day: shown.day).day
        }),
      day: Binding(
        get: { shown.day },
        set: { [shown] in
          month = shown.month
          day = $0
        }),
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(
      id: LoadID(policy: policy, counts: counts, month: month, day: day, estimate: estimatePlays)
    ) {
      await model.load(policy: policy, counts: counts, through: chosen, estimate: estimatePlays)
    }
  }

  private var markdown: String {
    model.result.map { YearsToDateMarkdown(locale: locale).format($0) } ?? ""
  }
}

/// The controls and the chart, from values only.
struct YearToDateContent: View {
  /// The plays of a year over its bar, and whether it is not through the day yet.
  private func annotation(of year: YearToDate) -> some View {
    VStack(spacing: 0) {
      Text(year.roundedPlays.formatted(.number.locale(locale))).font(.caption2)
      if !year.complete {
        Text(ReportWording.soFar(locale: locale)).font(.caption2).foregroundStyle(.secondary)
      }
    }
  }

  /// The stripes of the estimated plays, drawn as lines over the part of each bar that is
  /// estimated, as in the plays of each year.
  private func stripes(of result: YearsToDate, over proxy: ChartProxy) -> some View {
    GeometryReader { geometry in
      if let plot = proxy.plotFrame {
        let frame = geometry[plot]
        let rects: [CGRect] = result.years.compactMap { year in
          guard year.estimatedPlays > 0,
            let band = proxy.positionRange(forX: String(year.year)),
            let top = proxy.position(forY: year.totalPlays),
            let bottom = proxy.position(forY: Double(year.plays))
          else { return nil }
          let width = (band.upperBound - band.lowerBound) * Self.barWidth
          return CGRect(
            x: frame.minX + (band.lowerBound + band.upperBound) / 2 - width / 2,
            y: frame.minY + min(top, bottom), width: width, height: abs(bottom - top))
        }
        Canvas { context, _ in
          for rect in rects { StripedFill.draw(stripes: rect, in: context) }
        }
      }
    }
    .allowsHitTesting(false)
  }

  let result: YearsToDate?
  let failure: String?
  let through: MonthDay
  /// Whether a year that is shown has February 29, which is then a day that can be chosen.
  let hasLeapYear: Bool
  @Binding var month: Int
  @Binding var day: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?

  @Environment(\.locale) private var locale

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Picker(selection: $month) {
          ForEach(1...12, id: \.self) {
            Text(ReportWording.monthName($0, locale: locale)).tag($0)
          }
        } label: {
          Text(
            "Month", bundle: #bundle,
            comment:
              "The label of the picker of the month of the day the years are compared through.")
        }
        Picker(selection: $day) {
          ForEach(1...MonthDay.days(in: through.month, hasLeapYear: hasLeapYear), id: \.self) {
            Text($0.formatted(.number.locale(locale))).tag($0)
          }
        } label: {
          Text(
            "Day", bundle: #bundle,
            comment: "The label of the picker of the day the years are compared through.")
        }
        MarkdownButtons(copy: result != nil ? copy : nil, export: result != nil ? export : nil)
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let result, !result.years.isEmpty {
        chart(of: result)
        VStack(alignment: .leading, spacing: 2) {
          Text(result.title(locale: locale)).bold()
          ForEach(result.notes(locale: locale), id: \.self) { Text($0) }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
      } else if failure == nil {
        NoPlaysView(systemImage: "calendar")
      }
    }
  }

  /// What the pointer on the bar of a year says, from the year.
  static func tooltip(for key: String, in result: YearsToDate, locale: Locale = .current)
    -> ChartTooltipContent?
  {
    result.years.first { String($0.year) == key }.map {
      let plays = $0.roundedPlays.formatted(.plays.locale(locale))
      let day = result.dayName(locale: locale)
      var lines = [
        String(
          localized: LocalizedStringResource(
            "\(plays) through \(day)", locale: locale, bundle: #bundle,
            comment:
              "The plays of a year through a day. The first variable is a number of plays, such as 1,200 plays; the second is a month and a day."
          ))
      ]
      if result.isEstimated {
        lines.append(
          ReportWording.datedAndEstimated(
            dated: $0.plays, estimated: $0.estimatedPlays, locale: locale))
      }
      if !$0.complete { lines.append(ReportWording.soFar(locale: locale)) }
      return ChartTooltipContent(title: key, lines: lines)
    }
  }

  /// What VoiceOver reads for the bar of a year.
  static func accessibilityValue(of year: YearToDate, in result: YearsToDate, locale: Locale)
    -> String
  {
    let plays =
      result.isEstimated
      ? ReportWording.datedAndEstimated(
        dated: year.plays, estimated: year.estimatedPlays, locale: locale)
      : year.plays.formatted(.plays.locale(locale))
    guard !year.complete else { return plays }
    let day = result.dayName(locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(plays) so far, not through \(day) yet", locale: locale, bundle: #bundle,
        comment:
          "What VoiceOver reads for the year that is not through the day. The first variable is a number of plays, such as 50 plays; the second is a month and a day."
      ))
  }

  /// How wide a bar is when the estimate is on, as a share of the width of its year. The stripes
  /// are drawn over the bar, so they need the width.
  private static let barWidth = 0.8

  private func chart(of result: YearsToDate) -> some View {
    let newest = result.years.last?.year
    let top = PlaysByMonthContent.axisTop(for: result.years.map(\.roundedPlays).max() ?? 0)
    return Chart(result.years) { year in
      // The newest year is the one that is compared with the others. A year that is not through
      // the day yet is lighter and says so, so it is not only a color.
      let color = Color.accentColor.opacity(year.year == newest ? 1 : 0.45)
      if result.isEstimated {
        // The plays that have a date, with the estimate of the others on top of them.
        BarMark(
          x: .value(ChartLabels.year, String(year.year)), yStart: .value(ChartLabels.start, 0),
          yEnd: .value(ChartLabels.dated, year.plays), width: .ratio(Self.barWidth)
        )
        .cornerRadius(0)
        .foregroundStyle(color)
        .opacity(year.complete ? 1 : 0.5)
        .accessibilityLabel(String(year.year))
        .accessibilityValue(Self.accessibilityValue(of: year, in: result, locale: locale))
        // The light fill under the stripes, which are drawn over it by the chart.
        BarMark(
          x: .value(ChartLabels.year, String(year.year)),
          yStart: .value(ChartLabels.dated, Double(year.plays)),
          yEnd: .value(ChartLabels.estimated, year.totalPlays), width: .ratio(Self.barWidth)
        )
        .cornerRadius(0)
        .foregroundStyle(StripedFill.base)
        .annotation(position: .top) { annotation(of: year) }
        .accessibilityHidden(true)
      } else {
        BarMark(
          x: .value(ChartLabels.year, String(year.year)), y: .value(ChartLabels.plays, year.plays)
        )
        .foregroundStyle(color)
        .opacity(year.complete ? 1 : 0.5)
        .annotation(position: .top) { annotation(of: year) }
        .accessibilityLabel(String(year.year))
        .accessibilityValue(Self.accessibilityValue(of: year, in: result, locale: locale))
      }
    }
    .chartYScale(domain: 0...top)
    .chartYAxisLabel { Text(ChartLabels.plays) }
    .chartOverlay { proxy in if result.isEstimated { stripes(of: result, over: proxy) } }
    .barHover { Self.tooltip(for: $0, in: result, locale: locale) }
    // Nothing animates when the day changes, so the axis does not change while the bars do.
    .transaction { $0.animation = nil }
    .frame(minHeight: 240)
  }
}

private func sample() -> YearsToDate {
  YearsToDate(
    through: MonthDay(month: 12, day: 6),
    years: [
      YearToDate(year: 2022, plays: 900, undatedShare: 0.08, complete: true),
      YearToDate(year: 2023, plays: 1_240, undatedShare: 0.01, complete: true),
      YearToDate(year: 2024, plays: 1_610, undatedShare: 0.01, complete: true),
      YearToDate(year: 2025, plays: 1_120, undatedShare: 0.01, complete: true),
      YearToDate(year: 2026, plays: 340, undatedShare: 0.01, complete: false),
    ])
}

private func estimated() -> YearsToDate {
  YearsToDate(
    through: MonthDay(month: 12, day: 6),
    years: [
      YearToDate(year: 2016, plays: 820, estimatedPlays: 70, undatedShare: 0, complete: true),
      YearToDate(year: 2017, plays: 1_010, estimatedPlays: 120, undatedShare: 0, complete: true),
      YearToDate(year: 2018, plays: 760, estimatedPlays: 50, undatedShare: 0.06, complete: true),
      YearToDate(year: 2019, plays: 1_200, estimatedPlays: 10, undatedShare: 0, complete: false),
    ], isEstimated: true)
}

#Preview("Years") {
  YearToDateContent(
    result: sample(), failure: nil, through: MonthDay(month: 12, day: 6), hasLeapYear: true,
    month: .constant(12),
    day: .constant(6), copy: {}, export: {})
}

#Preview("Estimated") {
  YearToDateContent(
    result: estimated(), failure: nil, through: MonthDay(month: 12, day: 6), hasLeapYear: true,
    month: .constant(12), day: .constant(6), copy: {}, export: {})
}

#Preview("No plays") {
  YearToDateContent(
    result: nil, failure: nil, through: MonthDay(month: 1, day: 1), hasLeapYear: true,
    month: .constant(1),
    day: .constant(1), copy: nil, export: nil)
}
