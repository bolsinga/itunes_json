//
//  NewOrOldMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// Formats the plays of each year by when their songs were added as a Markdown heading, the share
/// of the newest year, a table of the years, newest first, and the notes, in the words and numbers
/// of `locale`.
///
///     NewOrOldMarkdown().format(NewOrOldMarkdown.Input(years: years, undated: 0, partialYear: nil))
public struct NewOrOldMarkdown: FormatStyle, Sendable {
  public struct Input: Hashable, Sendable {
    public var years: [YearPlaysByAdded]
    /// The plays that have no time.
    public var undated: Int
    /// The year that is not over.
    public var partialYear: Int?

    public init(years: [YearPlaysByAdded], undated: Int, partialYear: Int?) {
      self.years = years
      self.undated = undated
      self.partialYear = partialYear
    }
  }

  public var locale: Locale

  public init(locale: Locale = .current) {
    self.locale = locale
  }

  public func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  public func format(_ input: Input) -> String {
    var lines = ["# \(NewOrOldWording.title(locale: locale))"]
    if let headline = NewOrOldWording.headline(
      input.years, partialYear: input.partialYear, locale: locale)
    {
      lines += ["", headline]
    }
    var table = MarkdownTable(columns: [
      .init(
        words(
          LocalizedStringResource(
            "Year", bundle: #bundle, comment: "The heading of the column of the years."))),
      .init(
        words(
          LocalizedStringResource(
            "Plays", bundle: #bundle,
            comment:
              "The heading of the column of the plays of a year of songs that have a date added.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Added That Year", bundle: #bundle,
            comment:
              "The heading of the column of the share of the plays of a year of songs added that year."
          )),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "The Year Before", bundle: #bundle,
            comment:
              "The heading of the column of the share of the plays of a year of songs added the year before."
          )),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Earlier", bundle: #bundle,
            comment:
              "The heading of the column of the share of the plays of a year of songs added before the year before."
          )),
        alignment: .trailing),
    ])
    let percent = FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(0))
      .locale(locale)
    for year in input.years.reversed() {
      let shares = year.shares
      table.append([
        String(year.year), year.counted.formatted(.number.locale(locale)),
        shares.map { $0.thatYear.formatted(percent) } ?? "–",
        shares.map { $0.yearBefore.formatted(percent) } ?? "–",
        shares.map { $0.earlier.formatted(percent) } ?? "–",
      ])
    }
    lines += [""] + table.lines + [""]
    lines += NewOrOldWording.notes(
      undated: input.undated, noDateAdded: input.years.reduce(0) { $0 + $1.noDateAdded },
      locale: locale
    ).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}
