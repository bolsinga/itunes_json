//
//  NewOrOldMonthsWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation
import iTunesArchive

/// The words of the months of New music or old favorites (RFC 0008, "Discovery and comfort"). Each
/// is in `locale`, which a view gives from its environment, and the Markdown from its own.
enum NewOrOldMonthsWording {
  /// The month, as "Mar 2024", in the time zone of the history.
  static func month(_ month: Date, timeZone: TimeZone, locale: Locale = .current) -> String {
    month.formatted(
      Date.FormatStyle(locale: locale, timeZone: timeZone).month(.abbreviated).year())
  }

  /// The name of a part, in the legend: "Added within a year" or "Added longer ago".
  static func name(new: Bool, locale: Locale = .current) -> String {
    new
      ? String(
        localized: LocalizedStringResource(
          "Added within a year", locale: locale, bundle: #bundle,
          comment:
            "The legend of the plays of songs first added to the library within the year before they were played."
        ))
      : String(
        localized: LocalizedStringResource(
          "Added longer ago", locale: locale, bundle: #bundle,
          comment:
            "The legend of the plays of songs first added to the library more than a year before they were played."
        ))
  }

  private static func percent(_ share: Double, locale: Locale) -> String {
    share.formatted(.percent.precision(.fractionLength(0)).locale(locale))
  }

  /// What VoiceOver reads for a part of a bar: "120 plays of songs added within a year".
  static func value(new: Bool, in month: MonthPlaysByAdded, locale: Locale = .current) -> String {
    let plays = (new ? month.addedWithinYear : month.addedLongerAgo).formatted(
      .plays.locale(locale))
    return new
      ? String(
        localized: LocalizedStringResource(
          "\(plays) of songs added within a year", locale: locale, bundle: #bundle,
          comment:
            "What VoiceOver reads for a part of a bar of a month. The variable is a number of plays, such as 120 plays."
        ))
      : String(
        localized: LocalizedStringResource(
          "\(plays) of songs added longer ago", locale: locale, bundle: #bundle,
          comment:
            "What VoiceOver reads for a part of a bar of a month. The variable is a number of plays, such as 120 plays."
        ))
  }

  /// "30% added within a year, 70% longer ago", or nil when the month has no plays that are
  /// counted.
  static func details(of month: MonthPlaysByAdded, locale: Locale = .current) -> String? {
    guard let share = month.newShare else { return nil }
    let new = percent(share, locale: locale)
    let old = percent(1 - share, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(new) added within a year, \(old) longer ago", locale: locale, bundle: #bundle,
        comment:
          "The shares of the plays of a month by whether their songs were first added within the year before. The variables are percentages."
      ))
  }

  /// "In Nov 2026, 12% of your plays were of music added within the year before.", of the newest
  /// month that has plays that are counted, or nil when none has.
  /// - Parameter partialMonth: The month that is not over, which is said so.
  static func headline(
    _ months: [MonthPlaysByAdded], partialMonth: Date?, timeZone: TimeZone,
    locale: Locale = .current
  ) -> String? {
    guard let month = months.last(where: { $0.counted > 0 }), let share = month.newShare else {
      return nil
    }
    let percent = percent(share, locale: locale)
    let name = Self.month(month.month, timeZone: timeZone, locale: locale)
    return month.month == partialMonth
      ? String(
        localized: LocalizedStringResource(
          "So far in \(name), \(percent) of your plays are of music added within the year before.",
          locale: locale, bundle: #bundle,
          comment:
            "The share of the plays of this month of songs first added within the year before each play. The first variable is a month, such as Nov 2026; the second is a percentage."
        ))
      : String(
        localized: LocalizedStringResource(
          "In \(name), \(percent) of your plays were of music added within the year before.",
          locale: locale, bundle: #bundle,
          comment:
            "The share of the plays of a month of songs first added within the year before each play. The first variable is a month, such as Nov 2026; the second is a percentage."
        ))
  }

  /// What the pointer on the bar of a month says.
  static func tooltip(
    for key: String, in months: [MonthPlaysByAdded], timeZone: TimeZone,
    locale: Locale = .current
  ) -> ChartTooltipContent? {
    guard
      let month = months.first(where: {
        Self.month($0.month, timeZone: timeZone, locale: locale) == key
      })
    else { return nil }
    var lines = [month.counted.formatted(.plays.locale(locale))]
    if let details = details(of: month, locale: locale) {
      lines.append(details)
    }
    return ChartTooltipContent(title: key, lines: lines)
  }

  /// How a play is told to be of new music, under the chart and in the Markdown.
  static func note(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "A play is of music added within a year when its song was first added in the year before the play, even when Music replaced the song with another.",
        locale: locale, bundle: #bundle,
        comment:
          "A note under the chart of the plays of each month by when their songs were added. Music is the name of the app."
      ))
  }
}
