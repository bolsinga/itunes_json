//
//  YearCalendarView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import SwiftUI
import iTunesArchive

/// The days of a year as a calendar colored by plays (RFC 0008, Step 1).
public struct YearCalendarView: View {
  /// A change of the start, of the archive or of the year reads again.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
    let year: Int
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// This is per window, so it is `@SceneStorage`. 0 is the newest year that has plays.
  @SceneStorage("calendar.year") private var year = 0

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: YearCalendarModel
  private let counts: ArchiveCounts?

  public init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: YearCalendarModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  public var body: some View {
    YearCalendarContent(
      calendar: model.calendar, years: model.years, failure: model.failure,
      timeZone: policy.timeZone,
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
    model.calendar.map {
      YearCalendarMarkdown(timeZone: policy.timeZone, locale: locale).format($0)
    } ?? ""
  }
}

/// The controls and the calendar, from values only.
struct YearCalendarContent: View {
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.locale) private var locale
  /// The day that the pointer is on.
  @State private var hovered: Date?

  let calendar: YearCalendar?
  let years: [Int]
  let failure: String?
  let timeZone: TimeZone
  @Binding var selectedYear: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?

  /// The days of a year in weeks, as columns of seven days that start on `firstWeekday` (1 is
  /// Sunday), each as its index in the days of the year. The days of the first and last week that
  /// are not in the year are nil.
  static func weeks(of calendar: YearCalendar, firstWeekday: Int, timeZone: TimeZone) -> [[Int?]] {
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = timeZone
    var weeks = [[Int?]]()
    for (index, day) in calendar.days.enumerated() {
      let row = (gregorian.component(.weekday, from: day.date) - firstWeekday + 7) % 7
      if weeks.isEmpty || row == 0 { weeks.append([Int?](repeating: nil, count: 7)) }
      weeks[weeks.count - 1][row] = index
    }
    return weeks
  }

  /// The name of the month over the first week that has a day 1 in it, and nil over the others. The
  /// first week has the name of its month, which is January.
  static func monthLabels(
    of weeks: [[Int?]], in calendar: YearCalendar, timeZone: TimeZone, locale: Locale = .current
  ) -> [String?] {
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = timeZone
    gregorian.locale = locale
    return weeks.enumerated().map { index, week in
      let dates = week.compactMap { $0 }.map { calendar.days[$0].date }
      guard
        let first = dates.first(where: { gregorian.component(.day, from: $0) == 1 })
          ?? (index == 0 ? dates.first : nil)
      else { return nil }
      return gregorian.shortMonthSymbols[gregorian.component(.month, from: first) - 1]
    }
  }

  /// The labels of some weekdays on the left, in the order of the rows: every other one, so that
  /// they do not crowd.
  static func weekdayLabels(firstWeekday: Int, locale: Locale = .current) -> [String?] {
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.locale = locale
    return (0..<7).map { row in
      row % 2 == 1 ? gregorian.shortWeekdaySymbols[(firstWeekday - 1 + row) % 7] : nil
    }
  }

  /// The widest a day is, so that a calendar in a wide window is not made of huge squares. A day is
  /// as wide as it is tall.
  static let largestCell: CGFloat = 24

  private var firstWeekday: Int {
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.locale = locale
    return gregorian.firstWeekday
  }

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
        grid(of: calendar)
        legend(of: calendar)
        notes(of: calendar)
      } else if failure == nil {
        NoPlaysView(systemImage: "calendar")
      }
    }
  }

  /// A day: a color for its plays, an outlined cell when it has none, and a faint cell when it has
  /// not happened yet.
  private func cell(_ index: Int, in calendar: YearCalendar) -> some View {
    let day = calendar.days[index]
    let shape = RoundedRectangle(cornerRadius: 2)
    return Group {
      if calendar.isFuture(index) {
        shape.fill(Color.secondary.opacity(0.04))
      } else if day.plays > 0 {
        shape.fill(
          PlaysRamp.fill(
            PlaysRamp.shade(plays: day.plays, busiest: calendar.busiestDay),
            dark: colorScheme == .dark))
      } else {
        shape.fill(Color.secondary.opacity(0.08))
          .overlay(shape.stroke(Color.secondary.opacity(0.35), lineWidth: 0.5))
      }
    }
    .overlay { if index == calendar.partialDay { shape.stroke(Color.primary, lineWidth: 1.5) } }
    .aspectRatio(1, contentMode: .fit)
    .frame(maxWidth: Self.largestCell)
    .modifier(HoverModifier(hovered: $hovered, date: day.date))
    // The cell that the pointer is on says where it is, for the tooltip.
    .anchorPreference(key: HoveredDayKey.self, value: .bounds) { hovered == day.date ? $0 : nil }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(calendar.description(of: index, timeZone: timeZone, locale: locale))
  }

  private func grid(of calendar: YearCalendar) -> some View {
    let weeks = Self.weeks(of: calendar, firstWeekday: firstWeekday, timeZone: timeZone)
    let labels = Self.monthLabels(of: weeks, in: calendar, timeZone: timeZone, locale: locale)
    let weekdays = Self.weekdayLabels(firstWeekday: firstWeekday, locale: locale)
    return Grid(horizontalSpacing: 2, verticalSpacing: 2) {
      GridRow {
        Color.clear.frame(width: 28, height: 0)
        ForEach(weeks.indices, id: \.self) { week in
          // A month name is wider than a week, and is over the empty headers that follow.
          Text(labels[week] ?? "").font(.caption2).foregroundStyle(.secondary).fixedSize()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
      }
      ForEach(0..<7, id: \.self) { row in
        GridRow {
          Text(weekdays[row] ?? "").font(.caption2).foregroundStyle(.secondary)
            .frame(width: 28, alignment: .trailing)
          ForEach(weeks.indices, id: \.self) { week in
            if let index = weeks[week][row] {
              cell(index, in: calendar)
            } else {
              Color.clear.aspectRatio(1, contentMode: .fit).frame(maxWidth: Self.largestCell)
            }
          }
        }
      }
    }
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(
      Text(
        "Calendar of \(String(calendar.year))", bundle: #bundle,
        comment: "What VoiceOver reads for the calendar of a year. The variable is a year.")
    )
    .overlayPreferenceValue(HoveredDayKey.self) { anchor in
      GeometryReader { geometry in
        if let anchor, let hovered,
          let index = calendar.days.firstIndex(where: { $0.date == hovered }),
          let content = calendar.hover(for: index, timeZone: timeZone, locale: locale)
        {
          let frame = geometry[anchor]
          PlacedTooltip(
            content: content, anchor: CGPoint(x: frame.midX, y: frame.minY),
            container: geometry.size)
        }
      }
    }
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
          "\(calendar.busiestDay.formatted(.plays.locale(locale))) in a day", bundle: #bundle,
          comment:
            "After the scale of the colors of the calendar. The variable is the most plays of a day, such as 40 plays."
        ).font(.caption2)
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

/// Sets the day that the pointer is on while it is on a view. tvOS has no pointer, so it does
/// nothing there.
private struct HoverModifier: ViewModifier {
  @Binding var hovered: Date?
  let date: Date

  func body(content: Content) -> some View {
    #if os(tvOS)
      content
    #else
      content.onHover { inside in
        if inside {
          hovered = date
        } else if hovered == date {
          hovered = nil
        }
      }
    #endif
  }
}

/// The bounds of the cell that the pointer is on.
private struct HoveredDayKey: PreferenceKey {
  static let defaultValue: Anchor<CGRect>? = nil

  static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
    value = value ?? nextValue()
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

#Preview("A year") {
  YearCalendarContent(
    calendar: sample(), years: [2024, 2025], failure: nil, timeZone: .gmt,
    selectedYear: .constant(2025), copy: {}, export: {})
}

#Preview("No plays") {
  YearCalendarContent(
    calendar: nil, years: [], failure: nil, timeZone: .gmt, selectedYear: .constant(0), copy: nil,
    export: nil)
}
