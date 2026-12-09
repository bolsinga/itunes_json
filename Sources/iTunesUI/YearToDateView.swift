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
  /// These are per window, so they are `@SceneStorage`. 0 is the latest day that a snapshot was
  /// made after, which is the day until one is chosen.
  @SceneStorage("yearToDate.month") private var month = 0
  @SceneStorage("yearToDate.day") private var day = 0

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown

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
    model.result.map { YearsToDateMarkdown().format($0) } ?? ""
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

  private func monthName(_ month: Int) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = .current
    return calendar.monthSymbols[month - 1]
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Picker("Month", selection: $month) {
          ForEach(1...12, id: \.self) { Text(monthName($0)).tag($0) }
        }
        Picker("Day", selection: $day) {
          ForEach(1...MonthDay.days(in: through.month, hasLeapYear: hasLeapYear), id: \.self) {
            Text($0.formatted()).tag($0)
          }
        }
        if let copy, result != nil { Button("Copy", action: copy) }
        if let export, result != nil { Button("Export…", action: export) }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let result, !result.years.isEmpty {
        chart(of: result)
        VStack(alignment: .leading, spacing: 2) {
          Text("Plays from January 1 through \(result.dayName()), by year").bold()
          ForEach(result.notes(), id: \.self) { Text($0) }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
      } else if failure == nil {
        ContentUnavailableView(
          "No Plays", systemImage: "calendar",
          description: Text("There are no plays with a time in the history that is shown."))
      }
    }
  }

  /// What the pointer on the bar of a year says, from the year.
  static func tooltip(for key: String, in result: YearsToDate, locale: Locale = .current)
    -> ChartTooltipContent?
  {
    result.years.first { String($0.year) == key }.map {
      var lines = ["\($0.plays.formatted()) plays through \(result.dayName(locale: locale))"]
      if !$0.observed { lines.append("not observed") }
      return ChartTooltipContent(title: key, lines: lines)
    }
  }

  private func chart(of result: YearsToDate) -> some View {
    let newest = result.years.last?.year
    let top = PlaysByMonthContent.axisTop(for: result.years.map(\.plays).max() ?? 0)
    return Chart(result.years) { year in
      BarMark(x: .value("Year", String(year.year)), y: .value("Plays", year.plays))
        // The newest year is the one that is compared with the others. A year that is not
        // observed is lighter and says so, so it is not only a color.
        .foregroundStyle(Color.accentColor.opacity(year.year == newest ? 1 : 0.45))
        .opacity(year.observed ? 1 : 0.5)
        .annotation(position: .top) {
          VStack(spacing: 0) {
            Text(year.plays.formatted()).font(.caption2)
            if !year.observed { Text("not observed").font(.caption2).foregroundStyle(.secondary) }
          }
        }
        .accessibilityLabel(String(year.year))
        .accessibilityValue(
          year.observed
            ? "\(year.plays.formatted()) plays"
            : "\(year.plays.formatted()) plays, not observed through \(result.dayName())")
    }
    .chartYScale(domain: 0...top)
    .chartYAxisLabel("Plays")
    .barHover { Self.tooltip(for: $0, in: result) }
    // Nothing animates when the day changes, so the axis does not change while the bars do.
    .transaction { $0.animation = nil }
    .frame(minHeight: 240)
  }
}

private func sample() -> YearsToDate {
  YearsToDate(
    through: MonthDay(month: 12, day: 6),
    years: [
      YearToDate(year: 2022, plays: 900, undatedShare: 0.08, observed: true),
      YearToDate(year: 2023, plays: 1_240, undatedShare: 0.01, observed: true),
      YearToDate(year: 2024, plays: 1_610, undatedShare: 0.01, observed: true),
      YearToDate(year: 2025, plays: 1_120, undatedShare: 0.01, observed: true),
      YearToDate(year: 2026, plays: 340, undatedShare: 0.01, observed: false),
    ], lastSnapshot: Date(timeIntervalSince1970: 1_796_601_600))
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
