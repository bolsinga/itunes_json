//
//  NewOrOldView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Charts
import SwiftUI
import iTunesArchive

/// What New or Old shows: the years, or the months.
private enum NewOrOldShown: String, CaseIterable {
  case years
  case months

  /// A stored choice that is not known is the years.
  static func valid(_ stored: String) -> Self { Self(rawValue: stored) ?? .years }
}

/// The plays of each year split by when their songs were added: that year, the year before, or
/// earlier (RFC 0008, Step 7, "New music or old favorites"), or of each month split by whether
/// they were added within the year before ("Discovery and comfort"). It reads the plays from the
/// start of the history in the settings, and the songs added from all of it.
struct NewOrOldView: View {
  /// A change of the start or of the archive reads again.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// The years or the months, per window, stored as its raw value. Both are worked out by one
  /// load, so a change reads nothing again.
  @SceneStorage("newOrOld.show") private var shown = NewOrOldShown.years.rawValue

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: NewOrOldModel
  private let counts: ArchiveCounts?

  init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: NewOrOldModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  var body: some View {
    NewOrOldContent(
      years: model.years, months: model.months, undated: model.undated,
      partialYear: model.partialYear, partialMonth: model.partialMonth,
      timeZone: policy.timeZone, failure: model.failure, shown: $shown,
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(id: LoadID(policy: policy, counts: counts)) {
      await model.load(policy: policy, counts: counts)
    }
  }

  private var markdown: String {
    switch NewOrOldShown.valid(shown) {
    case .years:
      NewOrOldMarkdown(locale: locale).format(
        NewOrOldMarkdown.Input(
          years: model.years, undated: model.undated, partialYear: model.partialYear))
    case .months:
      NewOrOldMonthsMarkdown(timeZone: policy.timeZone, locale: locale).format(
        NewOrOldMonthsMarkdown.Input(
          months: model.months, undated: model.undated, partialMonth: model.partialMonth))
    }
  }
}

/// The chart, the list of the years or the months and the notes, from values only.
struct NewOrOldContent: View {
  let years: [YearPlaysByAdded]
  var months: [MonthPlaysByAdded] = []
  let undated: Int
  let partialYear: Int?
  var partialMonth: Date? = nil
  var timeZone = TimeZone.current
  let failure: String?
  /// The raw value of a `NewOrOldShown`.
  @Binding var shown: String
  let copy: (() -> Void)?
  let export: (() -> Void)?

  @Environment(\.locale) private var locale

  /// The color of each part. The songs added that year are in the color of the Added report, and
  /// the earlier ones in another, so the old favorites stand apart.
  static func color(of part: AddedPart) -> Color {
    switch part {
    case .thatYear: AddedView.defaultColor
    case .yearBefore: AddedView.defaultColor.opacity(0.45)
    case .earlier: .blue
    }
  }

  /// At most about 8 labels on the axis, so the years of a long history do not run into each other.
  static func labelledYears(_ years: [YearPlaysByAdded]) -> [String] {
    let step = max(1, (years.count + 7) / 8)
    return years.enumerated().filter { $0.offset % step == 0 }.map { String($0.element.year) }
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Picker(selection: $shown) {
          Text("By Year", bundle: #bundle, comment: "A choice in New or Old to show each year.")
            .tag(NewOrOldShown.years.rawValue)
          Text("By Month", bundle: #bundle, comment: "A choice in New or Old to show each month.")
            .tag(NewOrOldShown.months.rawValue)
        } label: {
          Text(
            "Show", bundle: #bundle, comment: "The label of the picker of what the report shows.")
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        MarkdownButtons(
          copy: years.isEmpty ? nil : copy, export: years.isEmpty ? nil : export)
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if years.isEmpty {
        if failure == nil {
          NoPlaysView(systemImage: "sparkles")
        }
      } else {
        switch NewOrOldShown.valid(shown) {
        case .years: report
        case .months:
          NewOrOldMonthsReport(
            months: months, undated: undated, partialMonth: partialMonth, timeZone: timeZone)
        }
      }
    }
  }

  private var chart: some View {
    let yearLabel = String(
      localized: LocalizedStringResource(
        "Year", locale: locale, bundle: #bundle,
        comment: "The name of the axis of the years of a chart."))
    let partLabel = String(
      localized: LocalizedStringResource(
        "When added", locale: locale, bundle: #bundle,
        comment: "The name of the parts of a bar: when the songs that were played were added."))
    let names = AddedPart.allCases.map { NewOrOldWording.name(of: $0, locale: locale) }
    return Chart(years) { year in
      let key = String(year.year)
      // The oldest songs are at the bottom of a bar, and the newest at the top.
      ForEach(AddedPart.allCases.reversed(), id: \.self) { part in
        BarMark(
          x: .value(yearLabel, key), y: .value(ChartLabels.plays, part.plays(of: year))
        )
        .foregroundStyle(by: .value(partLabel, NewOrOldWording.name(of: part, locale: locale)))
        .accessibilityLabel(key)
        .accessibilityValue(NewOrOldWording.value(of: part, in: year, locale: locale))
      }
    }
    .chartForegroundStyleScale(domain: names, range: AddedPart.allCases.map(Self.color(of:)))
    .chartXAxis { AxisMarks(values: Self.labelledYears(years)) }
    .chartYAxisLabel(String(localized: ChartLabels.plays))
    .barHover { [years, locale] in NewOrOldWording.tooltip(for: $0, in: years, locale: locale) }
    .frame(minHeight: 160, maxHeight: 280)
  }

  private var report: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(NewOrOldWording.title(locale: locale)).font(.headline)
      if let headline = NewOrOldWording.headline(years, partialYear: partialYear, locale: locale) {
        Text(headline).font(.callout)
      }
      chart
      List(years.reversed()) { year in
        HStack(alignment: .firstTextBaseline) {
          Text(String(year.year)).monospacedDigit()
          Spacer()
          VStack(alignment: .trailing) {
            Text(year.counted.formatted(.plays.locale(locale)))
            if let details = NewOrOldWording.details(of: year, locale: locale) {
              Text(details).font(.caption).foregroundStyle(.secondary)
            }
          }
          .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
      }
      VStack(alignment: .leading, spacing: 2) {
        ForEach(
          NewOrOldWording.notes(
            undated: undated, noDateAdded: years.reduce(0) { $0 + $1.noDateAdded },
            locale: locale), id: \.self
        ) { Text($0) }
      }
      .font(.caption)
      .foregroundStyle(.secondary)
    }
  }
}

private let sampleYears = [
  YearPlaysByAdded(year: 2021, addedThatYear: 800, addedYearBefore: 300, addedEarlier: 1_900),
  YearPlaysByAdded(year: 2022, addedThatYear: 400, addedYearBefore: 500, addedEarlier: 2_300),
  YearPlaysByAdded(year: 2023, addedThatYear: 1_100, addedYearBefore: 200, addedEarlier: 1_700),
  YearPlaysByAdded(
    year: 2024, addedThatYear: 600, addedYearBefore: 700, addedEarlier: 2_000, noDateAdded: 3),
  YearPlaysByAdded(year: 2025, addedThatYear: 250, addedYearBefore: 150, addedEarlier: 900),
]

#Preview("Years") {
  NewOrOldContent(
    years: sampleYears, undated: 1_204, partialYear: 2025, failure: nil,
    shown: .constant("years"), copy: {}, export: {}
  )
  .padding()
}

#Preview("No plays") {
  NewOrOldContent(
    years: [], undated: 0, partialYear: nil, failure: nil, shown: .constant("years"), copy: nil,
    export: nil)
}
