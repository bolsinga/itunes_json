//
//  NewOrOldMonthsReport.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Charts
import SwiftUI
import iTunesArchive

/// The plays of each month split by whether their songs were added within the year before (RFC
/// 0008, "Discovery and comfort"): a bar for each month, a list of the months and the notes.
struct NewOrOldMonthsReport: View {
  let months: [MonthPlaysByAdded]
  let undated: Int
  let partialMonth: Date?
  let timeZone: TimeZone

  @Environment(\.locale) private var locale

  /// The color of each part. The songs added within a year are in the color of the Added report,
  /// and the older ones in the color of the earlier ones of the years.
  static func color(new: Bool) -> Color {
    new ? AddedView.defaultColor : .blue
  }

  /// At most about 8 labels on the axis: the Januaries of every few years, or every few months of a
  /// short history, so the months of a long history do not run into each other.
  static func labelledMonths(
    _ months: [MonthPlaysByAdded], timeZone: TimeZone, locale: Locale = .current
  ) -> [String] {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let picked: [MonthPlaysByAdded]
    if months.count <= 24 {
      let step = max(1, (months.count + 7) / 8)
      picked = months.enumerated().filter { $0.offset % step == 0 }.map(\.element)
    } else {
      let januaries = months.filter { calendar.component(.month, from: $0.month) == 1 }
      let step = max(1, (januaries.count + 7) / 8)
      picked = januaries.enumerated().filter { $0.offset % step == 0 }.map(\.element)
    }
    return picked.map { NewOrOldMonthsWording.month($0.month, timeZone: timeZone, locale: locale) }
  }

  private func key(of month: MonthPlaysByAdded) -> String {
    NewOrOldMonthsWording.month(month.month, timeZone: timeZone, locale: locale)
  }

  private var chart: some View {
    let monthLabel = String(
      localized: LocalizedStringResource(
        "Month", locale: locale, bundle: #bundle,
        comment: "The name of the axis of the months of a chart."))
    let partLabel = String(
      localized: LocalizedStringResource(
        "When added", locale: locale, bundle: #bundle,
        comment: "The name of the parts of a bar: when the songs that were played were added."))
    let parts = [true, false]
    let names = parts.map { NewOrOldMonthsWording.name(new: $0, locale: locale) }
    return Chart(months) { month in
      let key = key(of: month)
      // The older songs are at the bottom of a bar, and the newer at the top.
      ForEach(parts.reversed(), id: \.self) { new in
        BarMark(
          x: .value(monthLabel, key),
          y: .value(ChartLabels.plays, new ? month.addedWithinYear : month.addedLongerAgo)
        )
        .foregroundStyle(
          by: .value(partLabel, NewOrOldMonthsWording.name(new: new, locale: locale))
        )
        .accessibilityLabel(key)
        .accessibilityValue(NewOrOldMonthsWording.value(new: new, in: month, locale: locale))
      }
    }
    .chartForegroundStyleScale(domain: names, range: parts.map(Self.color(new:)))
    .chartXAxis {
      // Charts labels every category of a bar chart, whatever values it is given, so the marks
      // label only the months that are picked.
      let labelled = Set(Self.labelledMonths(months, timeZone: timeZone, locale: locale))
      AxisMarks { value in
        if let key = value.as(String.self), labelled.contains(key) {
          AxisValueLabel(collisionResolution: .disabled) { Text(key).fixedSize() }
        }
      }
    }
    .chartYAxisLabel(String(localized: ChartLabels.plays))
    .barHover { [months, timeZone, locale] in
      NewOrOldMonthsWording.tooltip(for: $0, in: months, timeZone: timeZone, locale: locale)
    }
    .frame(minHeight: 160, maxHeight: 280)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(NewOrOldWording.title(locale: locale)).font(.headline)
      if let headline = NewOrOldMonthsWording.headline(
        months, partialMonth: partialMonth, timeZone: timeZone, locale: locale)
      {
        Text(headline).font(.callout)
      }
      chart
      List(months.reversed()) { month in
        HStack(alignment: .firstTextBaseline) {
          Text(key(of: month)).monospacedDigit()
          Spacer()
          VStack(alignment: .trailing) {
            Text(month.counted.formatted(.plays.locale(locale)))
            if let details = NewOrOldMonthsWording.details(of: month, locale: locale) {
              Text(details).font(.caption).foregroundStyle(.secondary)
            }
          }
          .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
      }
      VStack(alignment: .leading, spacing: 2) {
        ForEach(
          [NewOrOldMonthsWording.note(locale: locale)]
            + NewOrOldWording.leftOut(
              undated: undated, noDateAdded: months.reduce(0) { $0 + $1.noDateAdded },
              locale: locale), id: \.self
        ) { Text($0) }
      }
      .font(.caption)
      .foregroundStyle(.secondary)
    }
  }
}

private let sampleMonths: [MonthPlaysByAdded] = (0..<30).map { offset in
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  let start = calendar.date(from: DateComponents(year: 2023, month: 1 + offset)) ?? .now
  return MonthPlaysByAdded(
    month: start, addedWithinYear: 40 + (offset * 37) % 90, addedLongerAgo: 120 + (offset * 53) % 80
  )
}

#Preview("Months") {
  NewOrOldMonthsReport(
    months: sampleMonths, undated: 1_204, partialMonth: sampleMonths.last?.month, timeZone: .gmt
  )
  .padding()
}
