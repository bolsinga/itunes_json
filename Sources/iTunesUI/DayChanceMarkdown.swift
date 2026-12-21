//
//  DayChanceMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// Formats the chance of a day with each artist or album as a Markdown heading, a table of the
/// items and the notes, in the words and numbers of `locale`.
///
///     DayChanceMarkdown(timeZone: policy.timeZone).format(chances)
public struct DayChanceMarkdown: FormatStyle, Sendable {
  public var timeZone: TimeZone
  public var locale: Locale

  public init(timeZone: TimeZone, locale: Locale = .current) {
    self.timeZone = timeZone
    self.locale = locale
  }

  public func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  public func format(_ chances: DayChances) -> String {
    var lines = [
      "# \(DayChanceWording.title(of: chances, timeZone: timeZone, locale: locale))", "",
    ]
    guard chances.window != nil else {
      lines.append(DayChanceWording.noDays(locale: locale))
      return lines.joined(separator: "\n")
    }
    guard chances.days >= ListeningHistory.dayChanceMinimumDays else {
      lines.append(DayChanceWording.tooFewDays(chances.days, locale: locale))
      return lines.joined(separator: "\n")
    }
    var table = MarkdownTable(columns: [
      .init(MarkdownWords.place(locale: locale), alignment: .trailing),
      .init(MarkdownWords.name(locale: locale)),
      .init(
        words(
          LocalizedStringResource(
            "Days", bundle: #bundle,
            comment: "The heading of the column of the days with a play of an artist or album.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Chance", bundle: #bundle,
            comment: "The heading of the column of the chance of a day with a play.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Range", bundle: #bundle,
            comment: "The heading of the column of the range of the chance of a day."))),
    ])
    let number = IntegerFormatStyle<Int>.number.locale(locale)
    let percent = FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(0))
      .locale(locale)
    for (index, item) in chances.items.enumerated() {
      table.append([
        (index + 1).formatted(number),
        ReportWording.name(item.title, artist: item.artist, album: nil, locale: locale),
        item.days.formatted(number), item.chance.formatted(percent),
        DayChanceWording.range(of: item, level: chances.level, locale: locale),
      ])
    }
    lines += table.lines + [""]
    lines += DayChanceWording.notes(for: chances, locale: locale).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}
