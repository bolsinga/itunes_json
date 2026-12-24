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

  /// The most plays of a day as a whole number, for the end of the scale of the colors. A busiest
  /// day that has only an estimate of less than one play is one.
  var busiestPlays: Int {
    busiestDay > 0 ? max(Int(busiestDay.rounded()), 1) : 0
  }

  /// "42 plays", or with the estimate "3 dated + 0.4 estimated", the plays of a day.
  static func plays(of day: CalendarDay, locale: Locale) -> String {
    guard day.estimatedPlays > 0 else { return day.plays.formatted(.plays.locale(locale)) }
    return ReportWording.datedAndEstimated(
      dated: day.plays, estimated: day.estimatedPlays, fractionDigits: 1, locale: locale)
  }

  /// "42 plays" or "No plays", the plays of a day for its tooltip.
  private func plays(of index: Int, locale: Locale) -> String {
    let day = days[index]
    let words =
      day.totalPlays == 0
      ? String(
        localized: LocalizedStringResource(
          "No plays", locale: locale, bundle: #bundle,
          comment: "The tooltip of a day of the calendar with no plays."))
      : Self.plays(of: day, locale: locale)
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
      days[index].totalPlays == 0
      ? String(
        localized: LocalizedStringResource(
          "no plays", locale: locale, bundle: #bundle,
          comment: "What VoiceOver reads for the plays of a day of the calendar with none."))
      : Self.plays(of: days[index], locale: locale)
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
    let total = Double(datedPlays) + estimatedPlays + Double(undated)
    let share = (total == 0 ? 0 : Double(undated) / total).formatted(
      .percent.precision(.fractionLength(0)).locale(locale))
    let plays = datedPlays.formatted(.plays.locale(locale))
    let days = daysWithPlays.formatted(.days.locale(locale))
    let more = undated.formatted(.number.locale(locale))
    if isEstimated {
      return estimatedNotes(
        plays: plays, days: days, more: more, share: share, timeZone: timeZone, locale: locale)
    }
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

  /// The notes with the estimate: what the days have, what the estimate is, and the plays it does
  /// not put in a day.
  private func estimatedNotes(
    plays: String, days: String, more: String, share: String, timeZone: TimeZone, locale: Locale
  ) -> [String] {
    let estimated = Int(estimatedPlays.rounded()).formatted(.number.locale(locale))
    let gap = ListeningHistory.yearEarlierSnapshotGap.formatted(.days.locale(locale))
    var notes = [
      String(
        localized: LocalizedStringResource(
          "\(plays) that have a time and an estimate of \(estimated) more, on \(days).",
          locale: locale, bundle: #bundle,
          comment:
            "A note under the calendar, with the estimate. The variables are a number of plays (such as 300 plays), a number, and a number of days (such as 200 days)."
        )),
      String(
        localized: LocalizedStringResource(
          "The color of a day has an estimate of the plays that Music did not date, spread over the time since the snapshot before them, with more of them soon after a new song was added, and a striped day is mostly the estimate. Only snapshots no more than \(gap) apart are spread, so a day is near what was played.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under the calendar, with the estimate. The variable is a number of days, such as 35 days."
        )),
    ]
    if undated > 0 {
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(more) more (\(share)) are in no day, since their snapshots are farther apart.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under the calendar, with the estimate. The variables are a number of plays and a percentage."
          )))
    }
    if let index = partialDay {
      notes.append(
        ReportWording.notOver(
          Self.dayName(self.days[index].date, timeZone: timeZone, locale: locale), locale: locale))
    }
    return notes
  }
}
