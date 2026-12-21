//
//  AddedMonthsWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// The words of the songs added in each month of a year (RFC 0008, Step 7), which counts songs and
/// never says plays. Each is in `locale`, which a view gives from its environment, and the Markdown
/// from its own.
extension AddedMonths {
  /// "Songs added by month, 2019", the title of the months.
  func title(locale: Locale = .current) -> String {
    let year = String(year)
    return String(
      localized: LocalizedStringResource(
        "Songs added by month, \(year)", locale: locale, bundle: #bundle,
        comment:
          "The title of the songs added to the library in each month of a year. The variable is a year."
      ))
  }

  /// "1,204 songs added in 2019", or "… so far in 2026" when the year is not over.
  func headline(locale: Locale = .current) -> String {
    let songs = songs.formatted(.songs.locale(locale))
    let year = String(year)
    return partialMonth == nil
      ? String(
        localized: LocalizedStringResource(
          "\(songs) added in \(year)", locale: locale, bundle: #bundle,
          comment:
            "The songs added to the library in a year. The first variable is a number of songs, such as 1,204 songs; the second is a year."
        ))
      : String(
        localized: LocalizedStringResource(
          "\(songs) added so far in \(year)", locale: locale, bundle: #bundle,
          comment:
            "The songs added to the library in the year that is not over. The first variable is a number of songs, such as 140 songs; the second is a year."
        ))
  }

  /// "January", the name of a month, which is its place on the axis.
  static func name(of month: MonthAdditions, locale: Locale = .current) -> String {
    ReportWording.monthName(month.month, locale: locale)
  }

  /// "J", the label of a month on the axis.
  static func narrowName(of name: String, locale: Locale = .current) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = locale
    guard let index = calendar.monthSymbols.firstIndex(of: name) else { return name }
    return calendar.veryShortStandaloneMonthSymbols[index]
  }

  /// "March 2019", a month and its year.
  static func monthAndYear(of month: MonthAdditions, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    month.start.formatted(Date.FormatStyle(locale: locale, timeZone: timeZone).month(.wide).year())
  }

  /// What the pointer on the bar of a month says, from the name of the month. A month that has not
  /// happened has none.
  func tooltip(for key: String, timeZone: TimeZone, locale: Locale = .current)
    -> ChartTooltipContent?
  {
    guard let month = pastMonths.first(where: { Self.name(of: $0, locale: locale) == key }) else {
      return nil
    }
    let songs = month.songs.formatted(.songs.locale(locale))
    let added =
      month.month == partialMonth
      ? String(
        localized: LocalizedStringResource(
          "\(songs) added so far", locale: locale, bundle: #bundle,
          comment:
            "The songs added to the library in the month that is not over. The variable is a number of songs, such as 12 songs."
        ))
      : AddedWording.added(month.songs, locale: locale)
    return ChartTooltipContent(
      title: Self.monthAndYear(of: month, timeZone: timeZone, locale: locale),
      lines: [
        added, month.albums.formatted(.albums.locale(locale)),
        month.newArtists.formatted(.newArtists.locale(locale)),
        AddedWording.music(month.duration, locale: locale),
      ] + [AddedWording.bulk(of: month, locale: locale)].compactMap { $0 })
  }

  /// The months whose bars are cut, oldest first.
  var cutMonths: [MonthAdditions] {
    guard let scale = AddedScale(months) else { return [] }
    return months.filter { scale.cut.contains($0.month) }
  }

  /// What a cut bar is, or nil when no bar is cut.
  func cutNote(locale: Locale = .current) -> String? {
    let cut = cutMonths
    guard !cut.isEmpty else { return nil }
    let names = cut.map { Self.name(of: $0, locale: locale) }.formatted(
      .list(type: .and).locale(locale))
    let songs = cut.reduce(0) { $0 + $1.bulkSongs }
    let setUp = cut.contains { $0.month == firstMonth }
    let resource: LocalizedStringResource =
      switch (setUp, cut.count == 1) {
      case (true, true):
        LocalizedStringResource(
          "In \(names), \(songs) songs were added in bulk, probably when the library was first set up. The scale leaves them out so the other months can be read, and its bar is cut with the real number on top.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under a chart of the months with one cut bar, of the first month of the library. The first variable is a month; the second is a number of songs."
        )
      case (true, false):
        LocalizedStringResource(
          "In \(names), \(songs) songs were added in bulk, probably when the library was first set up. The scale leaves them out so the other months can be read, and their bars are cut with the real number on top.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under a chart of the months with several cut bars, the first month of the library among them. The first variable is a list of months; the second is a number of songs."
        )
      case (false, true):
        LocalizedStringResource(
          "In \(names), \(songs) songs were added in bulk. The scale leaves them out so the other months can be read, and its bar is cut with the real number on top.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under a chart of the months with one cut bar. The first variable is a month; the second is a number of songs."
        )
      case (false, false):
        LocalizedStringResource(
          "In \(names), \(songs) songs were added in bulk. The scale leaves them out so the other months can be read, and their bars are cut with the real number on top.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under a chart of the months with several cut bars. The first variable is a list of months; the second is a number of songs."
        )
      }
    return String(localized: resource)
  }

  /// What the chart does not say by itself: the bars that are cut, the month that is not over, and
  /// how the songs, albums and artists are counted.
  func notes(timeZone: TimeZone, locale: Locale = .current) -> [String] {
    var notes = [cutNote(locale: locale)].compactMap { $0 }
    if let partialMonth, let month = months.first(where: { $0.month == partialMonth }) {
      notes.append(
        ReportWording.notOver(
          Self.monthAndYear(of: month, timeZone: timeZone, locale: locale), locale: locale))
    }
    notes += [
      AddedWording.countedOnce(locale: locale),
      String(
        localized: LocalizedStringResource(
          "Albums and new artists are those whose first song was added in the month.",
          locale: locale, bundle: #bundle,
          comment: "A note under the chart of the songs added to the library in each month."
        )),
    ]
    return notes
  }
}
