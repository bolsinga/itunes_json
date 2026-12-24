//
//  PlaysByMonthView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Charts
import SwiftUI
import iTunesArchive

/// The plays of a year, month by month (RFC 0008, Step 1): the dated ones, and when the settings
/// ask for it, an estimate of the others (Step 2). Or the typical year of all of them: how far each
/// month of the year is from the trend (Step 3).
struct PlaysByMonthView: View {
  /// A change of the start, of the archive or of the year reads again.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
    let year: Int
    let estimate: Bool
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// Whether the plays that have no time are estimated, which the settings of the app choose.
  @AppStorage(ListeningSettings.estimatePlaysKey) private var estimatePlays = ListeningSettings
    .defaultEstimatePlays
  /// These are per window, so they are `@SceneStorage`. What is shown is stored as its raw value.
  @SceneStorage("playsByMonth.year") private var year = 0
  @SceneStorage("playsByMonth.shown") private var shown = ByMonthPicker.Shown.year.rawValue

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: PlaysByMonthModel
  @State private var typicalYear: SeasonalityModel
  private let counts: ArchiveCounts?

  init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: PlaysByMonthModel(store: history))
    _typicalYear = State(initialValue: SeasonalityModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  private var shownView: ByMonthPicker.Shown { ByMonthPicker.valid(shown) }

  var body: some View {
    let selectedShown = $shown.showing { ByMonthPicker.valid($0).rawValue }
    switch shownView {
    case .year:
      PlaysByMonthContent(
        year: model.year, years: model.years, busiestMonth: model.busiestMonth,
        failure: model.failure, timeZone: policy.timeZone, selectedShown: selectedShown,
        selectedYear: $year.showing { [years = model.years] in
          years.contains($0) ? $0 : (years.last ?? 0)
        },
        copy: copyMarkdown.map { action in { action.perform(markdown) } },
        export: exportMarkdown.map { action in { action.perform(markdown) } }
      )
      .task(id: LoadID(policy: policy, counts: counts, year: year, estimate: estimatePlays)) {
        await model.load(policy: policy, counts: counts, year: year, estimate: estimatePlays)
      }
    case .typicalYear:
      // The typical year has the estimate whatever the settings say, so a change of it does not read
      // them again.
      SeasonalityContent(
        seasonality: typicalYear.seasonality, failure: typicalYear.failure,
        timeZone: policy.timeZone,
        selectedShown: selectedShown,
        copy: copyMarkdown.map { action in { action.perform(typicalYearMarkdown) } },
        export: exportMarkdown.map { action in { action.perform(typicalYearMarkdown) } }
      )
      .task(id: ListeningHistoryStore.Source(policy: policy, counts: counts)) {
        await typicalYear.load(policy: policy, counts: counts)
      }
    }
  }

  private var markdown: String {
    model.year.map { MonthsMarkdown(locale: locale).format($0) } ?? ""
  }

  private var typicalYearMarkdown: String {
    typicalYear.seasonality.map {
      SeasonalityMarkdown(timeZone: policy.timeZone, locale: locale).format($0)
    } ?? ""
  }
}

/// Whether By Month shows the months of a year or the typical year of all of them.
struct ByMonthPicker: View {
  enum Shown: String, CaseIterable {
    case year
    case typicalYear
  }

  /// A stored choice that is not known is the year.
  static func valid(_ stored: String) -> Shown { Shown(rawValue: stored) ?? .year }

  @Binding var selection: String
  @Environment(\.locale) private var locale

  var body: some View {
    Picker(selection: $selection) {
      Text(
        "Year", bundle: #bundle,
        comment: "A choice in By Month to show the plays of each month of one year."
      )
      .tag(Shown.year.rawValue)
      Text(
        "Typical Year", bundle: #bundle,
        comment:
          "A choice in By Month to show how far the plays of each month of the year are from the trend."
      )
      .tag(Shown.typicalYear.rawValue)
    } label: {
      Text("Show", bundle: #bundle, comment: "The label of the picker of what the report shows.")
    }
    .pickerStyle(.segmented)
    .labelsHidden()
    .fixedSize()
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
  @Binding var selectedShown: String
  @Binding var selectedYear: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?

  @Environment(\.locale) private var locale

  /// The names and the axis are of the zone of the policy, not of the system.
  private func narrowName(of month: MonthPlays) -> String {
    month.start.formatted(Date.FormatStyle(locale: locale, timeZone: timeZone).month(.narrow))
  }

  private func name(of month: MonthPlays) -> String {
    Self.name(of: month, timeZone: timeZone, locale: locale)
  }

  static func name(of month: MonthPlays, timeZone: TimeZone, locale: Locale = .current) -> String {
    month.start.formatted(Date.FormatStyle(locale: locale, timeZone: timeZone).month(.wide))
  }

  /// What the pointer on the bar of a month says, from the name of the month.
  static func tooltip(
    for key: String, in year: YearMonths, timeZone: TimeZone, locale: Locale = .current
  ) -> ChartTooltipContent? {
    guard
      let month = year.months.first(where: {
        name(of: $0, timeZone: timeZone, locale: locale) == key
      })
    else { return nil }
    let soFar = month.month == year.partialMonth
    let title = month.start.formatted(
      Date.FormatStyle(locale: locale, timeZone: timeZone).month(.wide).year())
    guard year.isEstimated else {
      return ChartTooltipContent(
        title: title, lines: [ReportWording.plays(month.plays, soFar: soFar, locale: locale)])
    }
    return ChartTooltipContent(
      title: title,
      lines: [
        ReportWording.plays(Self.rounded(month.totalPlays), soFar: soFar, locale: locale),
        ReportWording.datedAndEstimated(
          dated: month.plays, estimated: month.estimatedPlays, locale: locale),
      ])
  }

  /// A number of estimated plays as a whole number.
  static func rounded(_ plays: Double) -> Int { Int(plays.rounded()) }

  /// How wide a bar is when the estimate is on, as a share of the width of its month. The stripes
  /// are drawn over the bar, so they need the width.
  private static let barWidth = 0.8

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        ByMonthPicker(selection: $selectedShown)
        if !years.isEmpty {
          Picker(selection: $selectedYear) {
            ForEach(years.reversed(), id: \.self) { Text(String($0)).tag($0) }
          } label: {
            Text("Year", bundle: #bundle, comment: "The label of the picker of the year shown.")
          }
        }
        MarkdownButtons(copy: year != nil ? copy : nil, export: year != nil ? export : nil)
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
          if year.isEstimated {
            // The plays that have a date, with the estimate of the others on top of them.
            BarMark(
              x: .value(ChartLabels.month, name(of: month)), yStart: .value(ChartLabels.start, 0.0),
              yEnd: .value(ChartLabels.dated, Double(month.plays)), width: .ratio(Self.barWidth)
            )
            .cornerRadius(0)
            .opacity(month.month == year.partialMonth ? 0.5 : 1)
            .accessibilityLabel(name(of: month))
            .accessibilityValue(ReportWording.datedPlays(month.plays, locale: locale))
            // The light fill under the stripes, which are drawn over it by the chart.
            BarMark(
              x: .value(ChartLabels.month, name(of: month)),
              yStart: .value(ChartLabels.dated, Double(month.plays)),
              yEnd: .value(ChartLabels.estimated, month.totalPlays), width: .ratio(Self.barWidth)
            )
            .cornerRadius(0)
            .foregroundStyle(StripedFill.base)
            .opacity(month.month == year.partialMonth ? 0.5 : 1)
            .annotation(position: .top) {
              if month.month == year.partialMonth {
                Text(ReportWording.soFar(locale: locale)).font(.caption2)
              }
            }
            .accessibilityLabel(name(of: month))
            .accessibilityValue(ReportWording.estimatedPlays(month.estimatedPlays, locale: locale))
          } else {
            BarMark(
              x: .value(ChartLabels.month, name(of: month)),
              y: .value(ChartLabels.plays, month.plays)
            )
            // The month that is not over has a lighter bar and says so, so it is not only a
            // color.
            .opacity(month.month == year.partialMonth ? 0.5 : 1)
            .annotation(position: .top) {
              if month.month == year.partialMonth {
                Text(ReportWording.soFar(locale: locale)).font(.caption2)
              }
            }
            .accessibilityLabel(name(of: month))
            .accessibilityValue(month.plays.formatted(.plays.locale(locale)))
          }
        }
        .chartOverlay { proxy in
          if year.isEstimated { stripes(of: year, over: proxy) }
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
        .barHover { Self.tooltip(for: $0, in: year, timeZone: timeZone, locale: locale) }
        // Reduce Motion is respected by the system. With the estimate the stripes are drawn over the
        // bars and would not move with them, so the bars do not animate.
        .animation(year.isEstimated ? nil : .smooth, value: year)
        // The axis is the same for every year, so it does not change while the bars animate to
        // another year, and the years can be compared.
        .chartYScale(domain: 0...Self.axisTop(for: busiestMonth))
        .chartYAxisLabel { Text(ChartLabels.plays) }
        .frame(minHeight: 200)
        if year.isEstimated { estimateNote }
        caption(of: year)
      } else if failure == nil {
        NoPlaysView(systemImage: "music.note")
      }
    }
  }

  /// The stripes of the estimated plays, drawn as lines over the part of each bar that is estimated.
  private func stripes(of year: YearMonths, over proxy: ChartProxy) -> some View {
    GeometryReader { geometry in
      if let plot = proxy.plotFrame {
        let frame = geometry[plot]
        let rects: [(rect: CGRect, opacity: Double)] = year.months.compactMap { month in
          guard let band = proxy.positionRange(forX: name(of: month)),
            let top = proxy.position(forY: month.totalPlays),
            let bottom = proxy.position(forY: Double(month.plays))
          else { return nil }
          let width = (band.upperBound - band.lowerBound) * Self.barWidth
          let rect = CGRect(
            x: frame.minX + (band.lowerBound + band.upperBound) / 2 - width / 2,
            y: frame.minY + min(top, bottom), width: width, height: abs(bottom - top))
          // The month that is not over is lighter, as its bar is.
          return (rect, month.month == year.partialMonth ? 0.5 : 1)
        }
        Canvas { context, _ in
          for (rect, opacity) in rects {
            var faded = context
            faded.opacity = opacity
            StripedFill.draw(stripes: rect, in: faded)
          }
        }
      }
    }
    .allowsHitTesting(false)
  }

  /// What the stripes are, and that they are a model.
  private var estimateNote: some View {
    HStack(alignment: .top, spacing: 8) {
      StripedSwatch().frame(width: 14, height: 14).accessibilityHidden(true)
      Text(
        "Striped plays are an estimate. Music did not date them, so they are spread over the time since the snapshot before them, with more of them soon after a new song was added. Where snapshots are months or years apart, the months are the model and not what was played, and the seasons are flattened.",
        bundle: #bundle,
        comment: "A note under the chart of the plays of each month, with the estimate."
      )
      .font(.caption)
      .foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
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
    let (total, months) = Self.caption(of: year, locale: locale)
    return VStack(alignment: .leading, spacing: 2) {
      Text(total)
      Text(months).foregroundStyle(.secondary)
    }
    .font(.caption)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// The plays of the year, then what the months have.
  static func caption(of year: YearMonths, locale: Locale = .current) -> (
    total: String, months: String
  ) {
    let yearName = String(year.year)
    let dated = year.datedPlays.formatted(.plays.locale(locale))
    if year.isEstimated {
      let total = rounded(Double(year.datedPlays) + year.estimatedPlays).formatted(
        .plays.locale(locale))
      let estimated = rounded(year.estimatedPlays).formatted(.number.locale(locale))
      return (
        String(
          localized: LocalizedStringResource(
            "\(total) in \(yearName)", locale: locale, bundle: #bundle,
            comment:
              "The plays of a year. The first variable is a number of plays, such as 1,204 plays; the second is a year."
          )),
        String(
          localized: LocalizedStringResource(
            "The months have the \(dated) that have a time and an estimate of \(estimated) more.",
            locale: locale, bundle: #bundle,
            comment:
              "Under the chart of the months, with the estimate. The first variable is a number of plays, such as 1,204 plays; the second is a number."
          ))
      )
    }
    let total = year.totalPlays.formatted(.plays.locale(locale))
    let undated = year.undated.formatted(.number.locale(locale))
    let share = (year.totalPlays == 0 ? 0 : Double(year.undated) / Double(year.totalPlays))
      .formatted(.percent.precision(.fractionLength(0)).locale(locale))
    return (
      String(
        localized: LocalizedStringResource(
          "\(total) in \(yearName)", locale: locale, bundle: #bundle,
          comment:
            "The plays of a year. The first variable is a number of plays, such as 1,204 plays; the second is a year."
        )),
      String(
        localized: LocalizedStringResource(
          "The months have the \(dated) that have a time. \(undated) more (\(share)) are not placed: when a song is played more than once between two snapshots, Music keeps the time of only the last play.",
          locale: locale, bundle: #bundle,
          comment:
            "Under the chart of the months. The first variable is a number of plays, such as 1,204 plays; the second is a number; the third is a percentage."
        ))
    )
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
    selectedShown: .constant(ByMonthPicker.Shown.year.rawValue), selectedYear: .constant(2016),
    copy: {}, export: {})
}

#Preview("With the estimate") {
  var year = months([210, 180, 240, 300, 260, 190, 150, 170, 230, 280, 310, 120])
  year.isEstimated = true
  year.undated = 0
  year.months = year.months.map {
    var month = $0
    month.estimatedPlays = Double($0.plays) * 0.4
    return month
  }
  return PlaysByMonthContent(
    year: year, years: [2015, 2016], busiestMonth: 434, failure: nil, timeZone: .gmt,
    selectedShown: .constant(ByMonthPicker.Shown.year.rawValue), selectedYear: .constant(2016),
    copy: {}, export: {})
}

#Preview("The month that is not over") {
  var year = months([210, 180, 240, 300, 260, 190, 150, 170, 230, 280, 310, 120], year: 2026)
  year.partialMonth = 12
  return PlaysByMonthContent(
    year: year, years: [2025, 2026], busiestMonth: 310, failure: nil, timeZone: .gmt,
    selectedShown: .constant(ByMonthPicker.Shown.year.rawValue), selectedYear: .constant(2026),
    copy: nil, export: nil)
}

#Preview("No plays") {
  PlaysByMonthContent(
    year: nil, years: [], busiestMonth: 0, failure: nil, timeZone: .gmt,
    selectedShown: .constant(ByMonthPicker.Shown.year.rawValue), selectedYear: .constant(0),
    copy: nil, export: nil)
}

#Preview("Failed") {
  PlaysByMonthContent(
    year: nil, years: [], busiestMonth: 0,
    failure: "The archive was left in the middle of an update.",
    timeZone: .gmt, selectedShown: .constant(ByMonthPicker.Shown.year.rawValue),
    selectedYear: .constant(0), copy: nil, export: nil)
}
