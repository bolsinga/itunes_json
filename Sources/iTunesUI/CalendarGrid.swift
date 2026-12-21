//
//  CalendarGrid.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import SwiftUI

/// The days of a year in weeks, with the names of the months over them and of some weekdays on the
/// left, a tooltip for the day under the pointer, and each day as a cell that the report draws. The
/// calendar of the plays and the calendar of the songs added share it.
struct CalendarGrid<Cell: View>: View {
  /// The start of every day of the year, January 1 first.
  let dates: [Date]
  let year: Int
  let timeZone: TimeZone
  /// The fill of a day, by its index in `dates`.
  let cell: (Int) -> Cell
  /// What VoiceOver reads for a day.
  let label: (Int) -> String
  /// The tooltip of a day, or nil for none.
  let hover: (Int) -> ChartTooltipContent?

  @Environment(\.locale) private var locale
  /// The day that the pointer is on.
  @State private var hovered: Date?

  private var firstWeekday: Int {
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.locale = locale
    return gregorian.firstWeekday
  }

  var body: some View {
    let weeks = CalendarLayout.weeks(of: dates, firstWeekday: firstWeekday, timeZone: timeZone)
    let labels = CalendarLayout.monthLabels(
      of: weeks, in: dates, timeZone: timeZone, locale: locale)
    let weekdays = CalendarLayout.weekdayLabels(firstWeekday: firstWeekday, locale: locale)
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
              day(index)
            } else {
              Color.clear.aspectRatio(1, contentMode: .fit).frame(
                maxWidth: CalendarLayout.largestCell)
            }
          }
        }
      }
    }
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(
      Text(
        "Calendar of \(String(year))", bundle: #bundle,
        comment: "What VoiceOver reads for the calendar of a year. The variable is a year.")
    )
    .overlayPreferenceValue(HoveredDayKey.self) { anchor in
      GeometryReader { geometry in
        if let anchor, let hovered, let index = dates.firstIndex(of: hovered),
          let content = hover(index)
        {
          let frame = geometry[anchor]
          PlacedTooltip(
            content: content, anchor: CGPoint(x: frame.midX, y: frame.minY),
            container: geometry.size)
        }
      }
    }
  }

  private func day(_ index: Int) -> some View {
    let date = dates[index]
    return cell(index)
      .aspectRatio(1, contentMode: .fit)
      .frame(maxWidth: CalendarLayout.largestCell)
      .modifier(HoverModifier(hovered: $hovered, date: date))
      // The cell that the pointer is on says where it is, for the tooltip.
      .anchorPreference(key: HoveredDayKey.self, value: .bounds) { hovered == date ? $0 : nil }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(label(index))
  }
}

/// Where the days of a year go in a grid of weeks.
enum CalendarLayout {
  /// The days of a year in weeks, as columns of seven days that start on `firstWeekday` (1 is
  /// Sunday), each as its index in the days of the year. The days of the first and last week that
  /// are not in the year are nil.
  static func weeks(of dates: [Date], firstWeekday: Int, timeZone: TimeZone) -> [[Int?]] {
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = timeZone
    var weeks = [[Int?]]()
    for (index, date) in dates.enumerated() {
      let row = (gregorian.component(.weekday, from: date) - firstWeekday + 7) % 7
      if weeks.isEmpty || row == 0 { weeks.append([Int?](repeating: nil, count: 7)) }
      weeks[weeks.count - 1][row] = index
    }
    return weeks
  }

  /// The name of the month over the first week that has a day 1 in it, and nil over the others. The
  /// first week has the name of its month, which is January.
  static func monthLabels(
    of weeks: [[Int?]], in dates: [Date], timeZone: TimeZone, locale: Locale = .current
  ) -> [String?] {
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = timeZone
    gregorian.locale = locale
    return weeks.enumerated().map { index, week in
      let days = week.compactMap { $0 }.map { dates[$0] }
      guard
        let first = days.first(where: { gregorian.component(.day, from: $0) == 1 })
          ?? (index == 0 ? days.first : nil)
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
