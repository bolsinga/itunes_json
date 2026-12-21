//
//  DayLikelihoodMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// Formats how likely kinds of day are to have a play of an artist or album as a Markdown
/// heading, the usual day, a table for the weekdays, the months and the days before, and the
/// notes, in the words and numbers of `locale`.
///
///     DayLikelihoodMarkdown(timeZone: policy.timeZone).format(likelihood)
public struct DayLikelihoodMarkdown: FormatStyle, Sendable {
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

  public func format(_ likelihood: DayLikelihood) -> String {
    var lines = [
      "# \(DayLikelihoodWording.title(of: likelihood, timeZone: timeZone, locale: locale))", "",
    ]
    if let reason = DayLikelihoodWording.unavailable(likelihood, locale: locale) {
      lines.append(reason)
      return lines.joined(separator: "\n")
    }
    lines += [DayLikelihoodWording.usual(of: likelihood, locale: locale), ""]
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = locale
    for section in DayLikelihoodSection.allCases {
      let factors = section.factors(of: likelihood, firstWeekday: calendar.firstWeekday)
      guard !factors.isEmpty else { continue }
      lines += ["## \(DayLikelihoodWording.heading(of: section, locale: locale))", ""]
      var table = MarkdownTable(columns: [
        .init(MarkdownWords.name(locale: locale)),
        .init(
          words(
            LocalizedStringResource(
              "Days", bundle: #bundle,
              comment: "The heading of the column of the days with a play of an artist or album.")
          ), alignment: .trailing),
        .init(
          words(
            LocalizedStringResource(
              "Likely", bundle: #bundle,
              comment: "The heading of the column of how likely a kind of day is to have a play."))
        ),
        .init(
          words(
            LocalizedStringResource(
              "Range", bundle: #bundle,
              comment: "The heading of the column of the range of the chance of a day."))),
      ])
      for factor in factors {
        table.append([
          DayLikelihoodWording.name(of: factor.factor, locale: locale),
          DayLikelihoodWording.days(factor.played, of: factor.days, locale: locale),
          DayLikelihoodWording.likely(factor, locale: locale),
          DayLikelihoodWording.range(of: factor, level: likelihood.level, locale: locale),
        ])
      }
      lines += table.lines + [""]
    }
    if !likelihood.grid.isEmpty {
      lines += ["## \(DayLikelihoodWording.gridHeading(locale: locale))", ""]
      let months = 1...12
      var table = MarkdownTable(
        columns: [.init("")]
          + months.map {
            .init(ReportWording.shortMonthName($0, locale: locale), alignment: .trailing)
          }
          + [.init(DayLikelihoodWording.allMonths(locale: locale), alignment: .trailing)])
      func share(_ cell: DayGridCell?) -> String {
        guard let cell, cell.days > 0 else { return "" }
        return DayLikelihoodWording.share(cell.share, locale: locale)
      }
      for weekday in DayLikelihoodSection.weekdays(firstWeekday: calendar.firstWeekday) {
        table.append(
          [DayLikelihoodWording.shortWeekdayName(weekday, locale: locale)]
            + months.map { share(likelihood.cell(weekday: weekday, month: $0)) }
            + [share(DayLikelihoodWording.total(of: likelihood, weekday: weekday))])
      }
      table.append(
        [DayLikelihoodWording.allWeekdays(locale: locale)]
          + months.map { share(DayLikelihoodWording.total(of: likelihood, month: $0)) }
          + [share(DayLikelihoodWording.total(of: likelihood))])
      lines += table.lines + ["", DayLikelihoodWording.gridNote(locale: locale), ""]
    }
    lines += DayLikelihoodWording.notes(for: likelihood, locale: locale).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}
