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

  /// The tooltip of a day: its date as month and day, such as "11/20", and its plays. A day that
  /// has not happened has none.
  func hover(for index: Int, timeZone: TimeZone, locale: Locale = .current)
    -> ChartTooltipContent?
  {
    guard days.indices.contains(index), !isFuture(index) else { return nil }
    let day = days[index]
    let date = day.date.formatted(
      Date.FormatStyle(locale: locale, timeZone: timeZone).month(.defaultDigits).day(.defaultDigits)
    )
    let plays = day.plays == 0 ? "No plays" : "\(day.plays.formatted()) plays"
    return ChartTooltipContent(
      title: date, lines: [index == partialDay ? "\(plays), so far" : plays])
  }

  /// What a day says in words, for VoiceOver.
  func description(of index: Int, timeZone: TimeZone, locale: Locale = .current) -> String {
    let name = Self.dayName(days[index].date, timeZone: timeZone, locale: locale)
    if isFuture(index) { return "\(name): not yet" }
    let plays = days[index].plays == 0 ? "no plays" : "\(days[index].plays.formatted()) plays"
    return "\(name): \(plays)\(index == partialDay ? ", so far" : "")"
  }

  /// What the grid does not say by itself: how many days have plays, and what the plays that are
  /// not in a day are.
  func notes(timeZone: TimeZone, locale: Locale = .current) -> [String] {
    let total = datedPlays + undated
    let share = total == 0 ? 0 : Double(undated) / Double(total)
    var notes = [
      "\(datedPlays.formatted()) plays on \(daysWithPlays.formatted()) days. \(undated.formatted()) more (\(share.formatted(.percent.precision(.fractionLength(0))))) have no time and are in no day."
    ]
    if let index = partialDay {
      notes.append(
        "\(Self.dayName(days[index].date, timeZone: timeZone, locale: locale)) is not over.")
    }
    return notes
  }
}
