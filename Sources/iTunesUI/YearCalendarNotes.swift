//
//  YearCalendarNotes.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import iTunesArchive

extension YearCalendar {
  /// The name of a day, such as "Sunday, March 9, 2025", in the time zone of the policy.
  static func dayName(_ date: Date, timeZone: TimeZone, locale: Locale = .current) -> String {
    date.formatted(
      Date.FormatStyle(locale: locale, timeZone: timeZone).weekday(.wide).month(.wide).day().year())
  }

  /// "42 plays" or "No plays", the plays of a day for its tooltip.
  private func plays(of index: Int, locale: Locale) -> String {
    let plays = days[index].plays
    let words =
      plays == 0
      ? String(
        localized: LocalizedStringResource(
          "No plays", locale: locale, bundle: #bundle,
          comment: "The tooltip of a day of the calendar with no plays."))
      : plays.formatted(.plays.locale(locale))
    guard index == partialDay else { return words }
    return String(
      localized: LocalizedStringResource(
        "\(words), so far", locale: locale, bundle: #bundle,
        comment:
          "The plays of the day that is not over. The variable is its plays, such as 42 plays or No plays."
      ))
  }

  /// The tooltip of a day: its date as month and day, such as "11/20", and its plays. A day that
  /// has not happened has none.
  func hover(for index: Int, timeZone: TimeZone, locale: Locale = .current)
    -> ChartTooltipContent?
  {
    guard days.indices.contains(index), !isFuture(index) else { return nil }
    let date = days[index].date.formatted(
      Date.FormatStyle(locale: locale, timeZone: timeZone).month(.defaultDigits).day(.defaultDigits)
    )
    return ChartTooltipContent(title: date, lines: [plays(of: index, locale: locale)])
  }

  /// What a day says in words, for VoiceOver.
  func description(of index: Int, timeZone: TimeZone, locale: Locale = .current) -> String {
    let name = Self.dayName(days[index].date, timeZone: timeZone, locale: locale)
    if isFuture(index) {
      return String(
        localized: LocalizedStringResource(
          "\(name): not yet", locale: locale, bundle: #bundle,
          comment:
            "What VoiceOver reads for a day of the calendar that has not happened. The variable is the day, such as Sunday, November 23, 2025."
        ))
    }
    let plays =
      days[index].plays == 0
      ? String(
        localized: LocalizedStringResource(
          "no plays", locale: locale, bundle: #bundle,
          comment: "What VoiceOver reads for the plays of a day of the calendar with none."))
      : days[index].plays.formatted(.plays.locale(locale))
    let soFar = index == partialDay
    return soFar
      ? String(
        localized: LocalizedStringResource(
          "\(name): \(plays), so far", locale: locale, bundle: #bundle,
          comment:
            "What VoiceOver reads for the day that is not over. The first variable is the day, such as Saturday, November 22, 2025; the second is its plays."
        ))
      : String(
        localized: LocalizedStringResource(
          "\(name): \(plays)", locale: locale, bundle: #bundle,
          comment:
            "What VoiceOver reads for a day of the calendar. The first variable is the day, such as Thursday, November 20, 2025; the second is its plays, such as 42 plays."
        ))
  }

  /// What the grid does not say by itself: how many days have plays, and what the plays that are
  /// not in a day are.
  func notes(timeZone: TimeZone, locale: Locale = .current) -> [String] {
    let total = datedPlays + undated
    let share = (total == 0 ? 0 : Double(undated) / Double(total)).formatted(
      .percent.precision(.fractionLength(0)).locale(locale))
    let plays = datedPlays.formatted(.plays.locale(locale))
    let days = daysWithPlays.formatted(.days.locale(locale))
    let more = undated.formatted(.number.locale(locale))
    var notes = [
      String(
        localized: LocalizedStringResource(
          "\(plays) on \(days). \(more) more (\(share)) have no time and are in no day.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under the calendar. The variables are a number of plays (such as 300 plays), a number of days (such as 200 days), a number and a percentage."
        ))
    ]
    if undated > 0 { notes.append(ReportWording.timeOfLastPlay(locale: locale)) }
    if let index = partialDay {
      notes.append(
        ReportWording.notOver(
          Self.dayName(self.days[index].date, timeZone: timeZone, locale: locale), locale: locale))
    }
    return notes
  }
}
