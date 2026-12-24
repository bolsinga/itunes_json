//
//  SeasonalityWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/23/26.
//

import Foundation
import iTunesArchive

/// The words of the typical year of the plays (RFC 0008, Step 3), for the window and the Markdown.
enum SeasonalityWording {
  /// The months measured, as "Aug 2015 – May 2026", in the zone of the policy.
  static func months(of seasonality: Seasonality, timeZone: TimeZone, locale: Locale = .current)
    -> String?
  {
    guard let first = seasonality.first, let last = seasonality.last else { return nil }
    return (first..<max(first, last)).formatted(
      Date.IntervalFormatStyle(locale: locale, timeZone: timeZone).month(.abbreviated).year())
  }

  static func title(of seasonality: Seasonality, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    guard let months = months(of: seasonality, timeZone: timeZone, locale: locale) else {
      return String(
        localized: LocalizedStringResource(
          "Typical Year", locale: locale, bundle: #bundle,
          comment: "The title of how far the plays of each month of the year are from the trend."))
    }
    return String(
      localized: LocalizedStringResource(
        "Typical Year, \(months)", locale: locale, bundle: #bundle,
        comment:
          "The title of how far the plays of each month of the year are from the trend. The variable is a range of months, such as Aug 2015 – May 2026."
      ))
  }

  /// How far an index is from the trend, as "+27%" or "−13%".
  static func difference(_ index: Double, locale: Locale = .current) -> String {
    (index - 1).formatted(
      .percent.precision(.fractionLength(0)).sign(strategy: .always(includingZero: false)).locale(
        locale))
  }

  /// How far a month is from the trend, as "27% above the trend".
  static func againstTrend(_ index: Double, locale: Locale = .current) -> String {
    let percent = abs(index - 1).formatted(
      .percent.precision(.fractionLength(0)).locale(locale))
    if index >= 1 {
      return String(
        localized: LocalizedStringResource(
          "\(percent) above the trend", locale: locale, bundle: #bundle,
          comment:
            "How far the plays of a month of the year are over the trend. The variable is a percentage."
        ))
    }
    return String(
      localized: LocalizedStringResource(
        "\(percent) below the trend", locale: locale, bundle: #bundle,
        comment:
          "How far the plays of a month of the year are under the trend. The variable is a percentage."
      ))
  }

  /// The years that measure a month, and the least and the most of them.
  static func range(of month: SeasonalMonth, locale: Locale = .current) -> String {
    let years = month.years.formatted(.years.locale(locale))
    guard let low = month.low, let high = month.high else { return years }
    let least = difference(low, locale: locale)
    let most = difference(high, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(years), from \(least) to \(most)", locale: locale, bundle: #bundle,
        comment:
          "The years that measure a month of the year, and the least and the most of them against the trend. The first variable is a number of years, such as 9 years; the others are signed percentages, such as −40% and +35%."
      ))
  }

  /// The busiest and the quietest month.
  static func summary(of seasonality: Seasonality, locale: Locale = .current) -> String? {
    guard let busiest = seasonality.busiest, let busiestIndex = busiest.index,
      let quietest = seasonality.quietest, let quietestIndex = quietest.index,
      busiest.month != quietest.month
    else { return nil }
    let busy = ReportWording.monthName(busiest.month, locale: locale)
    let above = abs(busiestIndex - 1).formatted(
      .percent.precision(.fractionLength(0)).locale(locale))
    let quiet = ReportWording.monthName(quietest.month, locale: locale)
    let below = abs(quietestIndex - 1).formatted(
      .percent.precision(.fractionLength(0)).locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(busy) is the busiest month, \(above) above the trend, and \(quiet) the quietest, \(below) below it.",
        locale: locale, bundle: #bundle,
        comment:
          "The months of the year with the most and the fewest plays against the trend. The first and third variables are months, such as September; the second and fourth are percentages."
      ))
  }

  /// How the typical year is worked out, and what they are of.
  static func notes(of seasonality: Seasonality, locale: Locale = .current) -> [String] {
    let gap = ListeningHistory.yearEarlierSnapshotGap.formatted(.days.locale(locale))
    let measured = seasonality.measuredMonths.formatted(.months.locale(locale))
    var notes = [
      String(
        localized: LocalizedStringResource(
          "Each bar is how far a month’s plays are from the trend, the average of the twelve months around it, averaged over the years. The plays with no time are estimated.",
          locale: locale, bundle: #bundle,
          comment: "A note on how far the plays of each month of the year are from the trend.")),
      String(
        localized: LocalizedStringResource(
          "Only \(measured) are measured: those with snapshots no more than \(gap) apart, all through the twelve months around them. Where snapshots are further apart, the months are the estimate and not what was played.",
          locale: locale, bundle: #bundle,
          comment:
            "A note on the months that the typical year is measured from. The first variable is a number of months, such as 116 months; the second is a number of days, such as 35 days."
        )),
    ]
    let missing = seasonality.months.filter { $0.index == nil }.map {
      ReportWording.monthName($0.month, locale: locale)
    }
    if !missing.isEmpty, missing.count < 12 {
      let names = missing.formatted(.list(type: .and).locale(locale))
      let years = ListeningHistory.seasonalYears.formatted(.years.locale(locale))
      notes.append(
        String(
          localized: LocalizedStringResource(
            "No bar for \(names): they are measured in fewer than \(years).", locale: locale,
            bundle: #bundle,
            comment:
              "A note on the months of the year that have no bar. The first variable is a list of months; the second is a number of years, such as 2 years."
          )))
    }
    return notes
  }

  /// Why there is no typical year.
  static func unavailable(locale: Locale = .current) -> String {
    let gap = ListeningHistory.yearEarlierSnapshotGap.formatted(.days.locale(locale))
    let years = ListeningHistory.seasonalYears.formatted(.years.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "A month of the year needs the twelve months around it to have snapshots no more than \(gap) apart, in at least \(years).",
        locale: locale, bundle: #bundle,
        comment:
          "Why the typical year of the plays cannot be shown. The first variable is a number of days, such as 35 days; the second is a number of years, such as 2 years."
      ))
  }
}
