//
//  YearsToDateNotes.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import iTunesArchive

extension YearsToDate {
  /// The share of the plays of a window with no time from which it is said to count fewer plays.
  static let uncertainShare = 0.05

  /// The last day of the windows, such as "December 6".
  func dayName(locale: Locale = .current) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = locale
    return "\(calendar.monthSymbols[through.month - 1]) \(through.day.formatted())"
  }

  /// The day of the latest snapshot, such as "December 7".
  func lastSnapshotName(locale: Locale = .current) -> String? {
    lastSnapshot.map {
      $0.formatted(Date.FormatStyle(locale: locale, timeZone: .gmt).month(.wide).day())
    }
  }

  /// The place of the newest year that is observed among the observed years, by plays, with the
  /// earlier year first when plays are equal, and the year that has the most. nil when fewer than
  /// two years are observed.
  var newestObservedPlace: (year: YearToDate, place: Int, of: Int, most: YearToDate)? {
    let observed = years.filter(\.observed)
    guard let newest = observed.last, observed.count > 1 else { return nil }
    let ordered = observed.sorted { ($1.plays, $0.year) < ($0.plays, $1.year) }
    guard let place = ordered.firstIndex(of: newest), let most = ordered.first else { return nil }
    return (newest, place + 1, ordered.count, most)
  }

  /// What the chart does not say by itself: what the windows are, how the newest observed year
  /// compares, and which windows are not complete.
  func notes(locale: Locale = .current) -> [String] {
    let day = dayName(locale: locale)
    var notes = ["Plays that have a time, from January 1 through \(day) of each year."]
    // A leap year has a day more in a window that goes through February 29.
    let leapYears = years.filter { ListeningHistory.isLeap($0.year) }.map { String($0.year) }
    if through.month > 2 || (through.month == 2 && through.day == 29), !leapYears.isEmpty {
      notes.append(
        "\(leapYears.formatted(.list(type: .and))) \(leapYears.count == 1 ? "has" : "have") February 29, one more day than the other years."
      )
    }
    if let rank = newestObservedPlace {
      let plays = rank.year.plays.formatted()
      if rank.place == 1 {
        notes.append(
          "\(rank.year.year) has the most plays of \(rank.of) years through \(day): \(plays).")
      } else {
        notes.append(
          "\(rank.year.year) is place \(rank.place) of \(rank.of) years by plays through \(day) (\(plays) plays). The most is \(rank.most.year) with \(rank.most.plays.formatted())."
        )
      }
    }
    let unobserved = years.filter { !$0.observed }.map { String($0.year) }
    if !unobserved.isEmpty {
      let last = lastSnapshotName(locale: locale).map { "the last snapshot is of \($0)" }
      notes.append(
        "\(unobserved.formatted(.list(type: .and))) \(unobserved.count == 1 ? "is" : "are") not observed through \(day): \(last ?? "no snapshot has a date"), so \(unobserved.count == 1 ? "it has" : "they have") only the plays that were found."
      )
    }
    let uncertain = years.filter { $0.observed && $0.undatedShare >= Self.uncertainShare }
      .map { String($0.year) }
    if !uncertain.isEmpty {
      let share = Self.uncertainShare.formatted(.percent.precision(.fractionLength(0)))
      notes.append(
        "In \(uncertain.formatted(.list(type: .and))), \(share) or more of the plays have no time, so they have fewer plays here."
      )
    }
    return notes
  }
}
