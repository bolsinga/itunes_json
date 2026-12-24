//
//  YearsToDateNotes.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import iTunesArchive

extension YearToDate {
  /// The dated and estimated plays as a whole number.
  var roundedPlays: Int { Int(totalPlays.rounded()) }
}

extension YearsToDate {
  /// The share of the plays of a window with no time from which it is said to count fewer plays.
  static let uncertainShare = 0.05

  /// The last day of the windows, such as "December 6".
  func dayName(locale: Locale = .current) -> String {
    ReportWording.monthAndDay(month: through.month, day: through.day, locale: locale)
  }

  /// "Plays from January 1 through December 6, by year", the title of the report.
  func title(locale: Locale = .current) -> String {
    let start = ReportWording.monthAndDay(month: 1, day: 1, locale: locale)
    let day = dayName(locale: locale)
    return String(
      localized: LocalizedStringResource(
        "Plays from \(start) through \(day), by year", locale: locale, bundle: #bundle,
        comment:
          "The title of the plays of each year through a day. The variables are a month and a day, such as January 1 and December 6."
      ))
  }

  /// The place of the newest year whose window is complete among the years whose windows are, by
  /// plays, with the earlier year first when plays are equal, and the year that has the most. nil
  /// when fewer than two windows are complete.
  var newestCompletePlace: (year: YearToDate, place: Int, of: Int, most: YearToDate)? {
    let complete = years.filter(\.complete)
    guard let newest = complete.last, complete.count > 1 else { return nil }
    let ordered = complete.sorted { ($1.totalPlays, $0.year) < ($0.totalPlays, $1.year) }
    guard let place = ordered.firstIndex(of: newest), let most = ordered.first else { return nil }
    return (newest, place + 1, ordered.count, most)
  }

  /// What the chart does not say by itself: what the windows are, how the newest complete year
  /// compares, and which windows are not over or count fewer plays.
  func notes(locale: Locale = .current) -> [String] {
    let start = ReportWording.monthAndDay(month: 1, day: 1, locale: locale)
    let day = dayName(locale: locale)
    var notes = [
      isEstimated
        ? String(
          localized: LocalizedStringResource(
            "Plays that have a time and an estimate of the others, from \(start) through \(day) of each year.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under the plays of each year through a day, with the estimate. The variables are a month and a day, such as January 1 and December 6."
          ))
        : String(
          localized: LocalizedStringResource(
            "Plays that have a time, from \(start) through \(day) of each year.", locale: locale,
            bundle: #bundle,
            comment:
              "A note under the plays of each year through a day. The variables are a month and a day, such as January 1 and December 6."
          ))
    ]
    // A leap year has a day more in a window that goes through February 29.
    let leapYears = years.filter { ListeningHistory.isLeap($0.year) }.map { String($0.year) }
    if through.month > 2 || (through.month == 2 && through.day == 29), !leapYears.isEmpty {
      let leap = ReportWording.monthAndDay(month: 2, day: 29, locale: locale)
      let list = leapYears.formatted(.list(type: .and).locale(locale))
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(leap) adds a day to \(list).", locale: locale, bundle: #bundle,
            comment:
              "A note that leap years have one more day. The first variable is the date, February 29; the second is a list of years."
          )))
    }
    if let rank = newestCompletePlace {
      let year = String(rank.year.year)
      let count = rank.of.formatted(.years.locale(locale))
      if rank.place == 1 {
        let plays = rank.year.roundedPlays.formatted(.number.locale(locale))
        notes.append(
          String(
            localized: LocalizedStringResource(
              "\(year) has the most plays of \(count) through \(day): \(plays).", locale: locale,
              bundle: #bundle,
              comment:
                "A note that the newest year has the most plays. The variables are a year, a number of years (such as 3 years), a month and a day, and a number of plays."
            )))
      } else {
        let plays = rank.year.roundedPlays.formatted(.plays.locale(locale))
        let most = String(rank.most.year)
        let mostPlays = rank.most.roundedPlays.formatted(.number.locale(locale))
        notes.append(
          String(
            localized: LocalizedStringResource(
              "\(year) is place \(rank.place) of \(count) by plays through \(day) (\(plays)). The most is \(most) with \(mostPlays).",
              locale: locale, bundle: #bundle,
              comment:
                "A note of the place of the newest year. The variables are a year, its place, a number of years (such as 3 years), a month and a day, its plays (such as 1,200 plays), the year with the most and its plays."
            )))
      }
    }
    let notOver = years.filter { !$0.complete }.map { String($0.year) }
    if !notOver.isEmpty {
      let list = notOver.formatted(.list(type: .and).locale(locale))
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(list) is not through \(day) yet, so it has the plays so far.", locale: locale,
            bundle: #bundle,
            comment:
              "A note that the current year is not through the day yet. The first variable is a year; the second is a month and a day."
          )))
    }
    let uncertain = years.filter { $0.complete && $0.undatedShare >= Self.uncertainShare }
      .map { String($0.year) }
    if isEstimated {
      let gap = ListeningHistory.yearEarlierSnapshotGap.formatted(.days.locale(locale))
      notes.append(
        String(
          localized: LocalizedStringResource(
            "Striped plays are an estimate. Music did not date them, so they are spread over the time since the snapshot before them, with more of them soon after a new song was added. Only snapshots no more than \(gap) apart are spread.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under the plays of each year through a day, with the estimate. The variable is a number of days, such as 35 days."
          )))
    }
    if !uncertain.isEmpty {
      let share = Self.uncertainShare.formatted(
        .percent.precision(.fractionLength(0)).locale(locale))
      let list = uncertain.formatted(.list(type: .and).locale(locale))
      notes.append(
        String(
          localized: LocalizedStringResource(
            "In \(list), \(share) or more of the plays have no time, so they have fewer plays here.",
            locale: locale, bundle: #bundle,
            comment:
              "A note of the years with many plays with no time. The first variable is a list of years; the second is a percentage."
          )))
      notes.append(ReportWording.timeOfLastPlay(locale: locale))
    }
    return notes
  }
}
