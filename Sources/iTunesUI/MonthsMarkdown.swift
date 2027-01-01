//
//  MonthsMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import iTunesArchive

/// Formats the plays of the months of a year as a Markdown heading and a table, and says how many
/// plays are in no month.
///
///     year.formatted(.markdown())
struct MonthsMarkdown: FormatStyle, Sendable {
  var locale: Locale
  /// Every play of the year and its months in the archive, with the play time, added as a second
  /// table when there are some.
  var totals: MonthTotals?

  init(locale: Locale = .current, totals: MonthTotals? = nil) {
    self.locale = locale
    self.totals = totals
  }

  func format(_ year: YearMonths) -> String {
    let number = IntegerFormatStyle<Int>.number.locale(locale)
    let yearName = String(year.year)
    var lines = [
      "# "
        + String(
          localized: LocalizedStringResource(
            "Plays by month, \(yearName)", locale: locale, bundle: #bundle,
            comment: "The title of the plays of each month of a year. The variable is a year.")),
      "",
    ]
    var columns: [MarkdownTable.Column] = [
      .init(
        words(
          LocalizedStringResource(
            "Month", bundle: #bundle, comment: "The heading of the column of the months in a table."
          ))),
      .init(
        words(
          LocalizedStringResource(
            "Plays", bundle: #bundle,
            comment: "The heading of the column of the plays in a table of months.")),
        alignment: .trailing),
    ]
    if year.isEstimated {
      columns += [
        .init(
          words(
            LocalizedStringResource(
              "Dated", bundle: #bundle,
              comment:
                "The heading of the column of the plays that have a date in a table of months."
            )), alignment: .trailing),
        .init(
          words(
            LocalizedStringResource(
              "Estimated", bundle: #bundle,
              comment: "The heading of the column of the estimated plays in a table of months.")),
          alignment: .trailing),
      ]
    }
    var table = MarkdownTable(columns: columns)
    for month in year.months {
      let name = ReportWording.monthName(month.month, locale: locale)
      table.append(
        year.isEstimated
          ? [
            name, Int(month.totalPlays.rounded()).formatted(number), month.plays.formatted(number),
            Int(month.estimatedPlays.rounded()).formatted(number),
          ] : [name, month.plays.formatted(number)])
    }
    lines += table.lines
    lines.append("")
    let dated = year.datedPlays.formatted(.plays.locale(locale))
    if year.isEstimated {
      let estimated = Int(year.estimatedPlays.rounded()).formatted(.plays.locale(locale))
      lines.append(
        String(
          localized: LocalizedStringResource(
            "\(dated) have a time. The others are an estimate of \(estimated), spread over the time since the snapshot before them, with more of them soon after a new song was added, so a month of a year with snapshots far apart is the model and not what was played.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under the plays of each month, with the estimate. The variables are numbers of plays, such as 1,204 plays."
          )))
    } else {
      lines.append(
        ReportWording.inNoMonth(dated: year.datedPlays, undated: year.undated, locale: locale))
    }
    if let totals, totals.year.year == year.year { lines += self.lines(of: totals) }
    return lines.joined(separator: "\n")
  }

  /// A heading, the total of the year, a table of every play of each month with its play time, and
  /// what the table counts.
  private func lines(of totals: MonthTotals) -> [String] {
    let number = IntegerFormatStyle<Int>.number.locale(locale)
    var table = MarkdownTable(columns: [
      .init(
        words(
          LocalizedStringResource(
            "Month", bundle: #bundle, comment: "The heading of the column of the months in a table."
          ))),
      .init(
        words(
          LocalizedStringResource(
            "Plays", bundle: #bundle,
            comment: "The heading of the column of the plays in a table of months.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Play Time", bundle: #bundle,
            comment: "The heading of the column of the play time in a table of months.")),
        alignment: .trailing),
    ])
    for month in totals.months {
      table.append([
        ReportWording.monthName(month.month ?? 1, locale: locale), month.plays.formatted(number),
        month.formattedPlayTime(locale: locale),
      ])
    }
    let heading = words(
      LocalizedStringResource(
        "Every play", bundle: #bundle,
        comment:
          "The heading of the table of every play of each month of a year in the archive, with its play time."
      ))
    return ["", "## \(heading)", "", totals.summary(locale: locale), ""] + table.lines + [
      "", MonthTotals.note(locale: locale),
    ]
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}

extension FormatStyle where Self == MonthsMarkdown {
  static func markdown(locale: Locale = .current) -> MonthsMarkdown {
    MonthsMarkdown(locale: locale)
  }
}
