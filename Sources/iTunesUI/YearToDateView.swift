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
public struct YearToDateView: View {
  /// A change of the start, of the archive or of the day reads again.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
    let month: Int
    let day: Int
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// These are per window, so they are `@SceneStorage`. 0 is yesterday, which is the day until one
  /// is chosen.
  @SceneStorage("yearToDate.month") private var month = 0
  @SceneStorage("yearToDate.day") private var day = 0

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: YearToDateModel
  private let counts: ArchiveCounts?

  public init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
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

  public var body: some View {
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
    .task(id: LoadID(policy: policy, counts: counts, month: month, day: day)) {
      await model.load(policy: policy, counts: counts, through: chosen)
    }
  }

  private var markdown: String {
    model.result.map { YearsToDateMarkdown(locale: locale).format($0) } ?? ""
  }
}

/// The controls and the chart, from values only.
struct YearToDateContent: View {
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
      let plays = $0.plays.formatted(.plays.locale(locale))
      let day = result.dayName(locale: locale)
      var lines = [
        String(
          localized: LocalizedStringResource(
            "\(plays) through \(day)", locale: locale, bundle: #bundle,
            comment:
              "The plays of a year through a day. The first variable is a number of plays, such as 1,200 plays; the second is a month and a day."
          ))
      ]
      if !$0.complete { lines.append(ReportWording.soFar(locale: locale)) }
      return ChartTooltipContent(title: key, lines: lines)
    }
  }

  /// What VoiceOver reads for the bar of a year.
  static func accessibilityValue(of year: YearToDate, in result: YearsToDate, locale: Locale)
    -> String
  {
    let plays = year.plays.formatted(.plays.locale(locale))
    guard !year.complete else { return plays }
    let day = result.dayName(locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(plays) so far, not through \(day) yet", locale: locale, bundle: #bundle,
        comment:
          "What VoiceOver reads for the year that is not through the day. The first variable is a number of plays, such as 50 plays; the second is a month and a day."
      ))
  }

  private func chart(of result: YearsToDate) -> some View {
    let newest = result.years.last?.year
    let top = PlaysByMonthContent.axisTop(for: result.years.map(\.plays).max() ?? 0)
    return Chart(result.years) { year in
      BarMark(
        x: .value(ChartLabels.year, String(year.year)), y: .value(ChartLabels.plays, year.plays)
      )
      // The newest year is the one that is compared with the others. A year that is not through
      // the day yet is lighter and says so, so it is not only a color.
      .foregroundStyle(Color.accentColor.opacity(year.year == newest ? 1 : 0.45))
      .opacity(year.complete ? 1 : 0.5)
      .annotation(position: .top) {
        VStack(spacing: 0) {
          Text(year.plays.formatted(.number.locale(locale))).font(.caption2)
          if !year.complete {
            Text(ReportWording.soFar(locale: locale)).font(.caption2).foregroundStyle(.secondary)
          }
        }
      }
      .accessibilityLabel(String(year.year))
      .accessibilityValue(Self.accessibilityValue(of: year, in: result, locale: locale))
    }
    .chartYScale(domain: 0...top)
    .chartYAxisLabel { Text(ChartLabels.plays) }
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

#Preview("Years") {
  YearToDateContent(
    result: sample(), failure: nil, through: MonthDay(month: 12, day: 6), hasLeapYear: true,
    month: .constant(12),
    day: .constant(6), copy: {}, export: {})
}

#Preview("No plays") {
  YearToDateContent(
    result: nil, failure: nil, through: MonthDay(month: 1, day: 1), hasLeapYear: true,
    month: .constant(1),
    day: .constant(1), copy: nil, export: nil)
}
