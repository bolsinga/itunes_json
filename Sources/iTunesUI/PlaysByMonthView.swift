//
//  PlaysByMonthView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Charts
import SwiftUI
import iTunesArchive

/// The dated plays of a year, month by month (RFC 0008, Step 1).
public struct PlaysByMonthView: View {
  /// A change of the start, of the archive or of the year reads again.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
    let year: Int
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// This is per window, so it is `@SceneStorage`.
  @SceneStorage("playsByMonth.year") private var year = 0

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown

  @State private var model: PlaysByMonthModel
  private let counts: ArchiveCounts?

  public init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: PlaysByMonthModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  public var body: some View {
    PlaysByMonthContent(
      year: model.year, years: model.years, busiestMonth: model.busiestMonth,
      failure: model.failure, timeZone: policy.timeZone,
      selectedYear: $year.showing { [years = model.years] in
        years.contains($0) ? $0 : (years.last ?? 0)
      },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(id: LoadID(policy: policy, counts: counts, year: year)) {
      await model.load(policy: policy, counts: counts, year: year)
    }
  }

  private var markdown: String {
    model.year.map { MonthsMarkdown().format($0) } ?? ""
  }
}

/// The controls and the chart, from values only.
struct PlaysByMonthContent: View {
  let year: YearMonths?
  let years: [Int]
  /// The top of the axis, which is the same for every year.
  let busiestMonth: Int
  let failure: String?
  let timeZone: TimeZone
  @Binding var selectedYear: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?

  /// The names and the axis are of the zone of the policy, not of the system.
  private func narrowName(of month: MonthPlays) -> String {
    month.start.formatted(Date.FormatStyle(timeZone: timeZone).month(.narrow))
  }

  private func name(of month: MonthPlays) -> String {
    Self.name(of: month, timeZone: timeZone)
  }

  static func name(of month: MonthPlays, timeZone: TimeZone) -> String {
    month.start.formatted(Date.FormatStyle(timeZone: timeZone).month(.wide))
  }

  /// What the pointer on the bar of a month says, from the name of the month.
  static func tooltip(for key: String, in year: YearMonths, timeZone: TimeZone)
    -> ChartTooltipContent?
  {
    guard let month = year.months.first(where: { name(of: $0, timeZone: timeZone) == key })
    else { return nil }
    let plays = "\(month.plays.formatted()) plays"
    return ChartTooltipContent(
      title: "\(key) \(String(year.year))",
      lines: [month.month == year.partialMonth ? "\(plays), so far" : plays])
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        if !years.isEmpty {
          Picker("Year", selection: $selectedYear) {
            ForEach(years.reversed(), id: \.self) { Text(String($0)).tag($0) }
          }
        }
        if let copy, year != nil { Button("Copy", action: copy) }
        if let export, year != nil { Button("Export…", action: export) }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let year {
        let narrowNames = Dictionary(
          uniqueKeysWithValues: year.months.map { (name(of: $0), narrowName(of: $0)) })
        // The bars are placed by the month and not by its date, so that a bar stays where it is
        // when the year changes, and grows or shrinks to the plays of the other year.
        Chart(year.months) { month in
          BarMark(x: .value("Month", name(of: month)), y: .value("Plays", month.plays))
            // The month that is not over has a lighter bar and says so, so it is not only a color.
            .opacity(month.month == year.partialMonth ? 0.5 : 1)
            .annotation(position: .top) {
              if month.month == year.partialMonth { Text("so far").font(.caption2) }
            }
            .accessibilityLabel(name(of: month))
            .accessibilityValue("\(month.plays.formatted()) plays")
        }
        .chartXAxis {
          AxisMarks(values: .automatic) { value in
            AxisValueLabel {
              if let name = value.as(String.self) {
                Text(narrowNames[name] ?? name)
              }
            }
          }
        }
        .barHover { Self.tooltip(for: $0, in: year, timeZone: timeZone) }
        // Reduce Motion is respected by the system.
        .animation(.smooth, value: year)
        // The axis is the same for every year, so it does not change while the bars animate to
        // another year, and the years can be compared.
        .chartYScale(domain: 0...Self.axisTop(for: busiestMonth))
        .chartYAxisLabel("Plays")
        .frame(minHeight: 200)
        caption(of: year)
      } else if failure == nil {
        ContentUnavailableView(
          "No Plays", systemImage: "music.note",
          description: Text("There are no plays with a time in the history that is shown."))
      }
    }
  }

  /// The top of the axis: the most plays of a month, rounded up to two significant digits, so that
  /// the tallest bar does not touch the top.
  static func axisTop(for busiest: Int) -> Double {
    guard busiest > 0 else { return 1 }
    let magnitude = pow(10, Double(max(String(busiest).count - 2, 0)))
    return (Double(busiest) / magnitude).rounded(.up) * magnitude
  }

  /// How many plays the chart does not have, and why, in text so that it is read too.
  private func caption(of year: YearMonths) -> some View {
    let share = year.totalPlays == 0 ? 0 : Double(year.undated) / Double(year.totalPlays)
    return VStack(alignment: .leading, spacing: 2) {
      Text("\(year.totalPlays.formatted()) plays in \(String(year.year))")
      Text(
        "The months have the \(year.datedPlays.formatted()) plays that have a time. \(year.undated.formatted()) more (\(share.formatted(.percent.precision(.fractionLength(0))))) are not placed, because Music does not say when they were played."
      )
      .foregroundStyle(.secondary)
    }
    .font(.caption)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

private func months(_ plays: [Int], year: Int = 2016) -> YearMonths {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  return YearMonths(
    year: year,
    months: plays.enumerated().map {
      MonthPlays(
        month: $0.offset + 1,
        start: calendar.date(from: DateComponents(year: year, month: $0.offset + 1)) ?? .now,
        plays: $0.element)
    }, undated: 120, partialMonth: nil)
}

#Preview("A year") {
  PlaysByMonthContent(
    year: months([210, 180, 240, 300, 260, 190, 150, 170, 230, 280, 310, 120]),
    years: [2015, 2016], busiestMonth: 310, failure: nil, timeZone: .gmt,
    selectedYear: .constant(2016), copy: {}, export: {})
}

#Preview("The month that is not over") {
  var year = months([210, 180, 240, 300, 260, 190, 150, 170, 230, 280, 310, 120], year: 2026)
  year.partialMonth = 12
  return PlaysByMonthContent(
    year: year, years: [2025, 2026], busiestMonth: 310, failure: nil, timeZone: .gmt,
    selectedYear: .constant(2026), copy: nil, export: nil)
}

#Preview("No plays") {
  PlaysByMonthContent(
    year: nil, years: [], busiestMonth: 0, failure: nil, timeZone: .gmt,
    selectedYear: .constant(0), copy: nil, export: nil)
}

#Preview("Failed") {
  PlaysByMonthContent(
    year: nil, years: [], busiestMonth: 0,
    failure: "The archive was left in the middle of an update.",
    timeZone: .gmt, selectedYear: .constant(0), copy: nil, export: nil)
}
