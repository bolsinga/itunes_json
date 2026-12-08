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
    model.grid.map { MonthGridMarkdown().format($0) } ?? ""
  }
}

/// The controls and the grid, from values only.
struct MonthGridContent: View {
  static let limits = [10, 20, 40]
  static let defaultLimit = 20

  @Environment(\.colorScheme) private var colorScheme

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
  static func validLimit(_ stored: Int) -> Int {
    limits.contains(stored) ? stored : defaultLimit
  }

  /// How dark a cell is, 0 for no plays to 1 for the most plays of the grid. The square root
  /// keeps the many small counts from all being the palest step, and the busiest cell of the grid
  /// is always the darkest, so it does not change with how many rows are shown.
  static func shade(plays: Int, busiest: Int) -> Double {
    guard plays > 0, busiest > 0 else { return 0 }
    return min((Double(plays) / Double(busiest)).squareRoot(), 1)
  }

  /// The key of the row of the plays of all the items in a month, which is no item's index.
  private static let totalKey = "total"
  /// The key of the column of the plays of an item in the year.
  private static let totalColumn = "Total"

  /// The fill of a cell: one blue, from pale to dark on a light background and from dim to bright
  /// on a dark one, so more plays is always more contrast with the background.
  private func fill(_ shade: Double) -> Color {
    let (low, high): ((Double, Double, Double), (Double, Double, Double)) =
      colorScheme == .dark
      ? ((0.16, 0.22, 0.30), (0.40, 0.65, 0.95)) : ((0.86, 0.91, 0.98), (0.10, 0.31, 0.60))
    return Color(
      red: low.0 + (high.0 - low.0) * shade, green: low.1 + (high.1 - low.1) * shade,
      blue: low.2 + (high.2 - low.2) * shade)
  }

  /// The text on a cell, which is the color that has contrast with its fill.
  private func textColor(_ shade: Double) -> Color {
    colorScheme == .dark
      ? (shade > 0.6 ? .black : .white) : (shade > 0.5 ? .white : .black)
  }

  private func monthName(_ month: Int) -> String {
    OverTimeContent.shortMonthName(month, timeZone: timeZone)
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Picker("Year", selection: $selectedYear) {
          ForEach(years.reversed(), id: \.self) { Text(String($0)).tag($0) }
        }
        Picker("Show", selection: $subject) {
          Text("Artists").tag(RankingSubject.artist.rawValue)
          Text("Albums").tag(RankingSubject.album.rawValue)
        }
        Picker("Top", selection: $selectedLimit) {
          ForEach(Self.limits, id: \.self) { Text($0.formatted()).tag($0) }
        }
        if let copy, grid != nil { Button("Copy", action: copy) }
        if let export, grid != nil { Button("Export…", action: export) }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let grid, !grid.rows.isEmpty {
        ScrollView { chart(of: grid) }
        legend(of: grid)
        caption(of: grid)
      } else if failure == nil {
        ContentUnavailableView(
          "No Plays", systemImage: "square.grid.3x3",
          description: Text("There are no plays with a time in the history that is shown."))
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
          Text(plays.formatted()).font(.callout).monospacedDigit().foregroundStyle(
            textColor(shade))
        }
      }
      .help("\(label): \(plays.formatted()) plays")
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(label)
      .accessibilityValue("\(plays.formatted()) plays")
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
            if month == grid.partialMonth { Text("so far").font(.caption2) }
          }
          .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
        }
        Text("Total").font(.caption).foregroundStyle(.secondary)
      }
      ForEach(grid.rows) { row in
        GridRow {
          Text(row.title).lineLimit(1).truncationMode(.middle)
            .frame(maxWidth: 180, alignment: .trailing).help(row.title)
          ForEach(1...12, id: \.self) { month in
            cell(
              plays: row.months[month - 1], busiest: busiest,
              label: "\(row.title), \(monthName(month))")
          }
          Text(row.totalPlays.formatted()).font(.callout.bold()).foregroundStyle(.secondary)
            .gridColumnAlignment(.trailing)
        }
      }
      GridRow {
        Text("All plays that month").font(.callout).foregroundStyle(.secondary)
          .frame(alignment: .trailing)
        ForEach(1...12, id: \.self) { month in
          Text(grid.monthTotals[month - 1].formatted()).font(.callout.bold())
            .foregroundStyle(.secondary).frame(maxWidth: .infinity)
            .accessibilityLabel("All plays, \(monthName(month))")
        }
        Text(grid.datedPlays.formatted()).font(.callout.bold()).foregroundStyle(.secondary)
      }
    }
    .padding(.horizontal, 8)
  }

  /// The colors, from the fewest plays that a cell has to the most.
  private func legend(of grid: MonthGrid) -> some View {
    HStack(spacing: 6) {
      Text("1").font(.caption2)
      LinearGradient(
        colors: (0...10).map { fill(Double($0) / 10) }, startPoint: .leading, endPoint: .trailing
      )
      .frame(width: 120, height: 8).clipShape(.capsule)
      Text(grid.busiestCell.formatted()).font(.caption2)
      Text("plays in a month").font(.caption2).foregroundStyle(.secondary)
    }
    .accessibilityHidden(true)
  }

  /// How many plays the grid does not have, and why, in text so that it is read too.
  private func caption(of grid: MonthGrid) -> some View {
    let total = grid.datedPlays + grid.undated
    let share = total == 0 ? 0 : Double(grid.undated) / Double(total)
    return VStack(alignment: .leading, spacing: 2) {
      Text(
        "The \(grid.rows.count) most played \(grid.subject == .album ? "albums" : "artists") of \(String(grid.year)), and their plays in each month."
      )
      .bold()
      Text(
        "\(grid.datedPlays.formatted()) plays in the year have a time. \(grid.undated.formatted()) more (\(share.formatted(.percent.precision(.fractionLength(0))))) are in no month, because Music does not say when they were played."
      )
      if let partial = grid.partialMonth {
        Text("\(OnThisDateContent.monthName(partial, timeZone: timeZone)) is not over.")
      }
    }
    .font(.caption)
    .foregroundStyle(.secondary)
    .frame(maxWidth: .infinity, alignment: .leading)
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
