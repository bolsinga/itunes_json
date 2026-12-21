//
//  MonthGridView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import SwiftUI
import iTunesArchive

/// The most played artists or albums of a year, month by month, as a grid colored by plays
/// (RFC 0008, Step 1).
public struct MonthGridView: View {
  /// A change of the start, of the archive or of what is asked reads again.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
    let year: Int
    let subject: String
    let limit: Int
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// These are per window, so they are `@SceneStorage`.
  @SceneStorage("monthGrid.year") private var year = 0
  @SceneStorage("monthGrid.subject") private var subject = RankingSubject.artist.rawValue
  @SceneStorage("monthGrid.limit") private var limit = MonthGridContent.defaultLimit

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: MonthGridModel
  private let counts: ArchiveCounts?

  public init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: MonthGridModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  private var shownSubject: RankingSubject {
    OverTimeContent.validSubject(subject)
  }

  private var shownLimit: Int {
    MonthGridContent.validLimit(limit)
  }

  public var body: some View {
    MonthGridContent(
      grid: model.grid, years: model.years, failure: model.failure, timeZone: policy.timeZone,
      selectedYear: $year.showing { [years = model.years] in
        years.contains($0) ? $0 : (years.last ?? 0)
      },
      subject: $subject.showing { OverTimeContent.validSubject($0).rawValue },
      selectedLimit: $limit.showing { MonthGridContent.validLimit($0) },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(
      id: LoadID(
        policy: policy, counts: counts, year: year, subject: shownSubject.rawValue,
        limit: shownLimit)
    ) {
      await model.load(
        policy: policy, counts: counts, year: year, subject: shownSubject, limit: shownLimit)
    }
  }

  private var markdown: String {
    model.grid.map { MonthGridMarkdown(locale: locale).format($0) } ?? ""
  }
}

/// The controls and the grid, from values only.
struct MonthGridContent: View {
  nonisolated static let limits = [10, 20, 40]
  nonisolated static let defaultLimit = 20

  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.locale) private var locale

  let grid: MonthGrid?
  let years: [Int]
  let failure: String?
  let timeZone: TimeZone
  @Binding var selectedYear: Int
  @Binding var subject: String
  @Binding var selectedLimit: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?

  /// A stored limit that is not offered is the default.
  nonisolated static func validLimit(_ stored: Int) -> Int {
    limits.contains(stored) ? stored : defaultLimit
  }

  /// How dark a cell is, 0 for no plays to 1 for the most plays of the grid. The square root
  /// keeps the many small counts from all being the palest step, and the busiest cell of the grid
  /// is always the darkest, so it does not change with how many rows are shown.
  nonisolated static func shade(plays: Int, busiest: Int) -> Double {
    PlaysRamp.shade(plays: plays, busiest: busiest)
  }

  private func fill(_ shade: Double) -> Color {
    PlaysRamp.fill(shade, dark: colorScheme == .dark)
  }

  private func textColor(_ shade: Double) -> Color {
    PlaysRamp.text(shade, dark: colorScheme == .dark)
  }

  private func monthName(_ month: Int) -> String {
    ReportWording.shortMonthName(month, locale: locale)
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Picker(selection: $selectedYear) {
          ForEach(years.reversed(), id: \.self) { Text(String($0)).tag($0) }
        } label: {
          Text("Year", bundle: #bundle, comment: "The label of the picker of the year shown.")
        }
        Picker(selection: $subject) {
          ForEach([RankingSubject.artist, .album], id: \.self) {
            Text(ReportWording.subjects($0, locale: locale)).tag($0.rawValue)
          }
        } label: {
          Text(
            "Show", bundle: #bundle, comment: "The label of the picker of what the report shows.")
        }
        Picker(selection: $selectedLimit) {
          ForEach(Self.limits, id: \.self) { Text($0.formatted(.number.locale(locale))).tag($0) }
        } label: {
          Text(
            "Top", bundle: #bundle, comment: "The label of the picker of how many are shown.")
        }
        MarkdownButtons(copy: grid != nil ? copy : nil, export: grid != nil ? export : nil)
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let grid, !grid.rows.isEmpty {
        ScrollView { chart(of: grid) }
        legend(of: grid)
        caption(of: grid)
      } else if failure == nil {
        NoPlaysView(systemImage: "square.grid.3x3")
      }
    }
  }

  /// A cell of the grid: the plays as a number on a rounded rectangle that is bigger than the
  /// number, in the color of the plays. A month with no plays is the background and has no number.
  private func cell(plays: Int, busiest: Int, label: String) -> some View {
    let shade = Self.shade(plays: plays, busiest: busiest)
    return RoundedRectangle(cornerRadius: 4)
      .fill(plays == 0 ? Color.secondary.opacity(0.08) : fill(shade))
      .frame(maxWidth: .infinity, minHeight: 30)
      .overlay {
        if plays > 0 {
          Text(plays.formatted(.number.locale(locale))).font(.callout).monospacedDigit()
            .foregroundStyle(
              textColor(shade))
        }
      }
      .help(Self.help(label, plays: plays, locale: locale))
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(label)
      .accessibilityValue(plays.formatted(.plays.locale(locale)))
  }

  /// "Stereolab, Mar: 12 plays", what the pointer on a cell says.
  static func help(_ label: String, plays: Int, locale: Locale) -> String {
    let count = plays.formatted(.plays.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(label): \(count)", locale: locale, bundle: #bundle,
        comment:
          "The plays of a cell of a grid. The first variable is an artist or album and a month; the second is a number of plays, such as 12 plays."
      ))
  }

  /// "Stereolab, Mar", the name of a cell of an item and a month.
  static func cellName(_ title: String, month: String, locale: Locale) -> String {
    String(
      localized: LocalizedStringResource(
        "\(title), \(month)", locale: locale, bundle: #bundle,
        comment:
          "The name of a cell of a grid. The first variable is an artist or album; the second is a month."
      ))
  }

  /// The names of the items and of the months, and a cell for each. The plays of the year of an
  /// item are at the right, and the plays of all the items in a month are at the bottom. They are
  /// text and not cells, so that they are not read as one.
  private func chart(of grid: MonthGrid) -> some View {
    let busiest = grid.busiestCell
    return Grid(horizontalSpacing: 3, verticalSpacing: 3) {
      GridRow {
        Color.clear.frame(width: 0, height: 0)
        ForEach(1...12, id: \.self) { month in
          VStack(spacing: 0) {
            Text(monthName(month))
            if month == grid.partialMonth {
              Text(ReportWording.soFar(locale: locale)).font(.caption2)
            }
          }
          .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
        }
        Text(ReportWording.total(locale: locale)).font(.caption).foregroundStyle(.secondary)
      }
      ForEach(grid.rows) { row in
        GridRow {
          Text(row.title).lineLimit(1).truncationMode(.middle)
            .frame(maxWidth: 180, alignment: .trailing).help(row.title)
          ForEach(1...12, id: \.self) { month in
            cell(
              plays: row.months[month - 1], busiest: busiest,
              label: Self.cellName(row.title, month: monthName(month), locale: locale))
          }
          Text(row.totalPlays.formatted(.number.locale(locale))).font(.callout.bold())
            .foregroundStyle(.secondary)
            .gridColumnAlignment(.trailing)
        }
      }
      GridRow {
        Text(ReportWording.allPlays(locale: locale)).font(.callout).foregroundStyle(.secondary)
          .frame(alignment: .trailing)
        ForEach(1...12, id: \.self) { month in
          Text(grid.monthTotals[month - 1].formatted(.number.locale(locale))).font(.callout.bold())
            .foregroundStyle(.secondary).frame(maxWidth: .infinity)
            .accessibilityLabel(
              Text(
                "All plays, \(monthName(month))", bundle: #bundle,
                comment:
                  "What VoiceOver reads for the plays of all of a month. The variable is a month."
              ))
        }
        Text(grid.datedPlays.formatted(.number.locale(locale))).font(.callout.bold())
          .foregroundStyle(.secondary)
      }
    }
    .padding(.horizontal, 8)
  }

  /// The colors, from the fewest plays that a cell has to the most.
  private func legend(of grid: MonthGrid) -> some View {
    HStack(spacing: 6) {
      Text(1.formatted(.number.locale(locale))).font(.caption2)
      LinearGradient(
        colors: (0...10).map { fill(Double($0) / 10) }, startPoint: .leading, endPoint: .trailing
      )
      .frame(width: 120, height: 8).clipShape(.capsule)
      Text(grid.busiestCell.formatted(.number.locale(locale))).font(.caption2)
      Text(
        "plays in a month", bundle: #bundle,
        comment:
          "After the scale of the colors of a grid, which goes from 1 to the most plays of a cell."
      ).font(.caption2).foregroundStyle(.secondary)
    }
    .accessibilityHidden(true)
  }

  /// How many plays the grid does not have, and why, in text so that it is read too.
  private func caption(of grid: MonthGrid) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(Self.caption(of: grid, locale: locale)).bold()
      Text(Self.undated(of: grid, locale: locale))
      if let partial = grid.partialMonth {
        Text(
          ReportWording.notOver(ReportWording.monthName(partial, locale: locale), locale: locale))
      }
    }
    .font(.caption)
    .foregroundStyle(.secondary)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// "The 20 most played artists of 2025, and their plays in each month."
  static func caption(of grid: MonthGrid, locale: Locale = .current) -> String {
    let count = grid.rows.count
    let year = String(grid.year)
    return grid.subject == .album
      ? String(
        localized: LocalizedStringResource(
          "The \(count) most played albums of \(year), and their plays in each month.",
          locale: locale, bundle: #bundle,
          comment:
            "The caption of the grid of the most played albums. The first variable is how many; the second is a year."
        ))
      : String(
        localized: LocalizedStringResource(
          "The \(count) most played artists of \(year), and their plays in each month.",
          locale: locale, bundle: #bundle,
          comment:
            "The caption of the grid of the most played artists. The first variable is how many; the second is a year."
        ))
  }

  /// How many plays of the year are in the grid, and how many are in no month.
  static func undated(of grid: MonthGrid, locale: Locale = .current) -> String {
    let total = grid.datedPlays + grid.undated
    let share = (total == 0 ? 0 : Double(grid.undated) / Double(total)).formatted(
      .percent.precision(.fractionLength(0)).locale(locale))
    let dated = grid.datedPlays.formatted(.plays.locale(locale))
    let undated = grid.undated.formatted(.number.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(dated) in the year have a time. \(undated) more (\(share)) are in no month: when a song is played more than once between two snapshots, Music keeps the time of only the last play.",
        locale: locale, bundle: #bundle,
        comment:
          "Under the grid of the most played. The first variable is a number of plays, such as 1,204 plays; the second is a number; the third is a percentage."
      ))
  }
}

private func sample() -> MonthGrid {
  func row(_ id: Int, _ name: String, _ months: [Int]) -> MonthGridRow {
    MonthGridRow(id: id, title: name, artist: nil, totalPlays: months.reduce(0, +), months: months)
  }
  return MonthGrid(
    year: 2025, subject: .artist,
    rows: [
      row(1, "Stereolab", [40, 12, 0, 30, 55, 8, 0, 2, 70, 90, 20, 9]),
      row(2, "The Beatles", [3, 4, 5, 0, 0, 12, 18, 40, 5, 0, 1, 2]),
      row(3, "Led Zeppelin", [0, 0, 1, 2, 0, 0, 0, 0, 9, 7, 3, 0]),
    ], monthTotals: [310, 280, 240, 300, 260, 190, 150, 170, 230, 280, 310, 120], undated: 120,
    partialMonth: 12)
}

#Preview("A year") {
  MonthGridContent(
    grid: sample(), years: [2024, 2025], failure: nil, timeZone: .gmt,
    selectedYear: .constant(2025), subject: .constant("artist"), selectedLimit: .constant(20),
    copy: {}, export: {})
}

#Preview("No plays") {
  MonthGridContent(
    grid: nil, years: [], failure: nil, timeZone: .gmt, selectedYear: .constant(0),
    subject: .constant("artist"), selectedLimit: .constant(20), copy: nil, export: nil)
}
