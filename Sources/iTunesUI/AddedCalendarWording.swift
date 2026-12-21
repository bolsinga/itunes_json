//
//  AddedCalendarWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// The words of the calendar of the songs added (RFC 0008, Step 7), which counts songs and never
/// says plays. Each is in `locale`, which a view gives from its environment, and the Markdown from
/// its own.
extension AddedCalendar {
  /// "Songs added by day, 2019", the title of the calendar.
  func title(locale: Locale = .current) -> String {
    let year = String(year)
    return String(
      localized: LocalizedStringResource(
        "Songs added by day, \(year)", locale: locale, bundle: #bundle,
        comment:
          "The title of the songs added to the library on each day of a year. The variable is a year."
      ))
  }

  /// "212 songs, 3 albums", the songs of a day and the albums that came with them.
  private func details(of day: AddedDay, locale: Locale) -> String {
    var parts = [day.songs.formatted(.songs.locale(locale))]
    if day.albums > 0 { parts.append(day.albums.formatted(.albums.locale(locale))) }
    return parts.formatted(.list(type: .and, width: .narrow).locale(locale))
  }

  /// The tooltip of a day: its date, such as "Mar 3", the songs added, the albums that came with
  /// them, and whether they were added in bulk. A day that has not happened has none.
  func hover(for index: Int, timeZone: TimeZone, locale: Locale = .current)
    -> ChartTooltipContent?
  {
    guard days.indices.contains(index), !isFuture(index) else { return nil }
    let day = days[index]
    let title = day.date.formatted(
      Date.FormatStyle(locale: locale, timeZone: timeZone).month(.abbreviated).day())
    guard day.songs > 0 else {
      return ChartTooltipContent(
        title: title,
        lines: [
          String(
            localized: LocalizedStringResource(
              "Nothing added", locale: locale, bundle: #bundle,
              comment:
                "The tooltip of a day of the calendar when no songs were added to the library."
            ))
        ])
    }
    var lines = [AddedWording.added(day.songs, locale: locale)]
    if day.albums > 0 { lines.append(day.albums.formatted(.albums.locale(locale))) }
    if day.bulk { lines.append(AddedWording.inBulk(locale: locale)) }
    return ChartTooltipContent(title: title, lines: lines)
  }

  /// What a day says in words, for VoiceOver. A day added in bulk says so, since its cell is not
  /// colored by its songs.
  func description(of index: Int, timeZone: TimeZone, locale: Locale = .current) -> String {
    let day = days[index]
    let name = YearCalendar.dayName(day.date, timeZone: timeZone, locale: locale)
    if isFuture(index) {
      return String(
        localized: LocalizedStringResource(
          "\(name): not yet", locale: locale, bundle: #bundle,
          comment:
            "What VoiceOver reads for a day of the calendar that has not happened. The variable is the day, such as Sunday, November 23, 2025."
        ))
    }
    guard day.songs > 0 else {
      return String(
        localized: LocalizedStringResource(
          "\(name): nothing added", locale: locale, bundle: #bundle,
          comment:
            "What VoiceOver reads for a day of the calendar when no songs were added to the library. The variable is the day, such as Sunday, March 3, 2019."
        ))
    }
    let details = details(of: day, locale: locale)
    return day.bulk
      ? String(
        localized: LocalizedStringResource(
          "\(name): \(details) added in bulk", locale: locale, bundle: #bundle,
          comment:
            "What VoiceOver reads for a day that songs were added to the library in bulk on. The first variable is the day, such as Sunday, March 3, 2019; the second is its songs and albums, such as 212 songs, 3 albums."
        ))
      : String(
        localized: LocalizedStringResource(
          "\(name): \(details) added", locale: locale, bundle: #bundle,
          comment:
            "What VoiceOver reads for a day that songs were added to the library on. The first variable is the day, such as Sunday, March 3, 2019; the second is its songs and albums, such as 12 songs, 1 album."
        ))
  }

  /// What the grid does not say by itself: how many songs were added and on how many days, how many
  /// of them in bulk, and the day that is not over.
  func notes(timeZone: TimeZone, locale: Locale = .current) -> [String] {
    let songs = songs.formatted(.songs.locale(locale))
    let days = daysWithSongs.formatted(.days.locale(locale))
    var notes = [
      String(
        localized: LocalizedStringResource(
          "\(songs) added on \(days).", locale: locale, bundle: #bundle,
          comment:
            "A note under the calendar of the songs added. The first variable is a number of songs, such as 1,204 songs; the second is a number of days, such as 85 days."
        ))
    ]
    let bulk = bulkDays
    if !bulk.isEmpty {
      let bulkSongs = bulk.reduce(0) { $0 + $1.songs }.formatted(.songs.locale(locale))
      let bulkDays = bulk.count.formatted(.days.locale(locale))
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(bulkSongs) were added in bulk, on \(bulkDays), and the colors leave them out.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under the calendar of the songs added. The first variable is a number of songs, such as 3,700 songs; the second is a number of days, such as 2 days."
          )))
    }
    if let index = partialDay {
      notes.append(
        ReportWording.notOver(
          YearCalendar.dayName(self.days[index].date, timeZone: timeZone, locale: locale),
          locale: locale))
    }
    return notes
  }
}
