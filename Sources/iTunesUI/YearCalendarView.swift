//
//  YearCalendarView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import SwiftUI
import iTunesArchive

/// The days of a year as a calendar colored by plays (RFC 0008, Step 1).
struct YearCalendarView: View {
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
  /// This is per window, so it is `@SceneStorage`. 0 is the newest year that has plays.
  @SceneStorage("calendar.year") private var year = 0

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: YearCalendarModel
  private let counts: ArchiveCounts?

  init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: YearCalendarModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  var body: some View {
    YearCalendarContent(
      calendar: model.calendar, years: model.years, failure: model.failure,
      timeZone: policy.timeZone,
      selectedYear: $year.showing { [years = model.years] in
        years.contains($0) ? $0 : (years.last ?? 0)
      },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(id: LoadID(policy: policy, counts: counts, year: year, estimate: estimatePlays)) {
      await model.load(policy: policy, counts: counts, year: year, estimate: estimatePlays)
    }
  }

  private var markdown: String {
    model.calendar.map {
      YearCalendarMarkdown(timeZone: policy.timeZone, locale: locale).format($0)
    } ?? ""
  }
}

/// The controls and the calendar, from values only.
struct YearCalendarContent: View {
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.locale) private var locale

  let calendar: YearCalendar?
  let years: [Int]
  let failure: String?
  let timeZone: TimeZone
  @Binding var selectedYear: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        if !years.isEmpty {
          Picker(selection: $selectedYear) {
            ForEach(years.reversed(), id: \.self) { Text(String($0)).tag($0) }
          } label: {
            Text("Year", bundle: #bundle, comment: "The label of the picker of the year shown.")
          }
        }
        MarkdownButtons(
          copy: calendar != nil ? copy : nil, export: calendar != nil ? export : nil)
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let calendar, !calendar.days.isEmpty {
        CalendarGrid(
          dates: calendar.days.map(\.date), year: calendar.year, timeZone: timeZone,
          cell: { cell($0, in: calendar) },
          label: { calendar.description(of: $0, timeZone: timeZone, locale: locale) },
          hover: { calendar.hover(for: $0, timeZone: timeZone, locale: locale) }
        )
        // The days change color when the estimate is turned on or off, and not for another year.
        // Reduce Motion is respected by the system.
        .animation(.smooth, value: calendar.isEstimated)
        legend(of: calendar)
        notes(of: calendar)
      } else if failure == nil {
        NoPlaysView(systemImage: "calendar")
      }
    }
  }

  /// A day: a color for its plays, dated and estimated, with stripes when most of them are the
  /// estimate, an outlined cell when it has none, and a faint cell when it has not happened yet.
  private func cell(_ index: Int, in calendar: YearCalendar) -> some View {
    let day = calendar.days[index]
    let shape = RoundedRectangle(cornerRadius: 2)
    return Group {
      if calendar.isFuture(index) {
        shape.fill(Color.secondary.opacity(0.04))
      } else if day.totalPlays > 0 {
        shape.fill(
          PlaysRamp.fill(
            PlaysRamp.shade(plays: day.totalPlays, busiest: calendar.busiestDay),
            dark: colorScheme == .dark))
      } else {
        shape.fill(Color.secondary.opacity(0.08))
          .overlay(shape.stroke(Color.secondary.opacity(0.35), lineWidth: 0.5))
      }
    }
    .overlay {
      // Stripes are the estimate in every chart. A day with only a little of it is the color of
      // its dated plays.
      if !calendar.isFuture(index), day.estimatedPlays > Double(day.plays) {
        Canvas { context, size in
          StripedFill.draw(stripes: CGRect(origin: .zero, size: size), in: context)
        }
        .clipShape(shape)
      }
    }
    .overlay { if index == calendar.partialDay { shape.stroke(Color.primary, lineWidth: 1.5) } }
  }

  /// The colors of the plays, and a day with none.
  private func legend(of calendar: YearCalendar) -> some View {
    let shape = RoundedRectangle(cornerRadius: 2)
    return HStack(spacing: 12) {
      HStack(spacing: 4) {
        shape.fill(Color.secondary.opacity(0.08))
          .overlay(shape.stroke(Color.secondary.opacity(0.35), lineWidth: 0.5))
          .frame(width: 14, height: 14)
        Text(
          "No plays", bundle: #bundle, comment: "The legend of a day of the calendar with no plays."
        )
        .font(.caption2)
      }
      HStack(spacing: 4) {
        Text(1.formatted(.number.locale(locale))).font(.caption2)
        LinearGradient(
          colors: (0...10).map { PlaysRamp.fill(Double($0) / 10, dark: colorScheme == .dark) },
          startPoint: .leading, endPoint: .trailing
        )
        .frame(width: 100, height: 10).clipShape(.capsule)
        Text(
          "\(calendar.busiestPlays.formatted(.plays.locale(locale))) in a day", bundle: #bundle,
          comment:
            "After the scale of the colors of the calendar. The variable is the most plays of a day, such as 40 plays."
        ).font(.caption2)
      }
      if calendar.isEstimated {
        HStack(spacing: 4) {
          StripedSwatch().frame(width: 14, height: 14).clipShape(shape)
          Text(
            "Mostly estimated", bundle: #bundle,
            comment:
              "The legend of a day of the calendar whose plays are mostly the estimate of the plays that have no time."
          )
          .font(.caption2)
        }
      }
    }
    .accessibilityHidden(true)
  }

  private func notes(of calendar: YearCalendar) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(
        "Plays by day, \(String(calendar.year))", bundle: #bundle,
        comment: "The title of the plays of each day of a year. The variable is a year."
      ).bold()
      ForEach(calendar.notes(timeZone: timeZone, locale: locale), id: \.self) { Text($0) }
    }
    .font(.caption)
    .foregroundStyle(.secondary)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

private func sample() -> YearCalendar {
  var gregorian = Calendar(identifier: .gregorian)
  gregorian.timeZone = .gmt
  let start = gregorian.date(from: DateComponents(year: 2025, month: 1, day: 1)) ?? .now
  let days = (0..<365).map { index -> CalendarDay in
    CalendarDay(
      date: gregorian.date(byAdding: .day, value: index, to: start) ?? start,
      plays: index < 330 ? (index * 7) % 40 : 0)
  }
  return YearCalendar(year: 2025, days: days, undated: 120, partialDay: 329)
}

/// A year of monthly snapshots with the estimate: few dated plays and a thin estimate on most days.
private func estimated() -> YearCalendar {
  var gregorian = Calendar(identifier: .gregorian)
  gregorian.timeZone = .gmt
  let start = gregorian.date(from: DateComponents(year: 2017, month: 1, day: 1)) ?? .now
  let days = (0..<365).map { index -> CalendarDay in
    let plays: Int = (index * 7) % 11 == 0 ? (index * 3) % 9 : 0
    let estimate: Double = index < 300 ? Double((index * 5) % 13) / 10 : 0
    return CalendarDay(
      date: gregorian.date(byAdding: .day, value: index, to: start) ?? start, plays: plays,
      estimatedPlays: estimate)
  }
  return YearCalendar(year: 2017, days: days, undated: 40, partialDay: nil, isEstimated: true)
}

#Preview("A year") {
  YearCalendarContent(
    calendar: sample(), years: [2024, 2025], failure: nil, timeZone: .gmt,
    selectedYear: .constant(2025), copy: {}, export: {})
}

#Preview("Estimated") {
  YearCalendarContent(
    calendar: estimated(), years: [2017], failure: nil, timeZone: .gmt,
    selectedYear: .constant(2017), copy: {}, export: {})
}

#Preview("No plays") {
  YearCalendarContent(
    calendar: nil, years: [], failure: nil, timeZone: .gmt, selectedYear: .constant(0), copy: nil,
    export: nil)
}
