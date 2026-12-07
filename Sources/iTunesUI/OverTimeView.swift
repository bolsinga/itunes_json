//
//  OverTimeView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Charts
import SwiftUI
import iTunesArchive

/// The most played artists or albums of the whole range, and the place of each in every year
/// (RFC 0008, Step 1).
public struct OverTimeView: View {
  /// A change of the start, of the archive or of what is asked reads again.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
    let subject: String
    let limit: Int
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// These are per window, so they are `@SceneStorage`.
  @SceneStorage("overTime.subject") private var subject = RankingSubject.artist.rawValue
  @SceneStorage("overTime.limit") private var limit = OverTimeContent.defaultLimit

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown

  @State private var model: RankingOverTimeModel
  private let counts: ArchiveCounts?

  public init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: RankingOverTimeModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  private var shownSubject: RankingSubject {
    OverTimeContent.validSubject(subject)
  }

  private var shownLimit: Int {
    OverTimeContent.validLimit(limit)
  }

  public var body: some View {
    OverTimeContent(
      ranking: model.ranking, failure: model.failure, limit: shownLimit,
      subject: $subject.showing { OverTimeContent.validSubject($0).rawValue },
      selectedLimit: $limit.showing { OverTimeContent.validLimit($0) },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(
      id: LoadID(
        policy: policy, counts: counts, subject: shownSubject.rawValue, limit: shownLimit)
    ) {
      await model.load(policy: policy, counts: counts, subject: shownSubject, limit: shownLimit)
    }
  }

  private var markdown: String {
    model.ranking.map {
      RankingMarkdown(title: OverTimeContent.title(of: $0, limit: shownLimit)).format($0)
    } ?? ""
  }
}

/// The controls and the chart, from values only.
struct OverTimeContent: View {
  static let limits = [5, 10, 20]
  static let defaultLimit = 5

  @Environment(\.colorScheme) private var colorScheme

  let ranking: RankingOverTime?
  let failure: String?
  /// How many items are drawn.
  let limit: Int
  @Binding var subject: String
  @Binding var selectedLimit: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?

  /// The share of a year's plays with no time from which its places are said to be uncertain.
  static let uncertainShare = 0.05

  /// Artists or albums. A stored subject that is not one of them is artists.
  static func validSubject(_ stored: String) -> RankingSubject {
    RankingSubject(rawValue: stored) == .album ? .album : .artist
  }

  /// A stored limit that is not offered is the default.
  static func validLimit(_ stored: Int) -> Int {
    limits.contains(stored) ? stored : defaultLimit
  }

  /// The lowest place that is drawn. An item that ranked lower is drawn there and says its place,
  /// so the lines of the most played are not squeezed by one far down.
  static func lowestPlace(for limit: Int) -> Int {
    max(limit * 2, 10)
  }

  /// The lowest place of an item, when it is below the chart. The legend says it, since the chart
  /// only has an arrow there.
  static func lowestPlaceBelowChart(of item: RankedOverTime, limit: Int) -> Int? {
    item.ranks.compactMap(\.rank).max().flatMap { $0 > lowestPlace(for: limit) ? $0 : nil }
  }

  /// The places that have a number on the axis.
  static func axisPlaces(for limit: Int) -> [Int] {
    let lowest = lowestPlace(for: limit)
    return lowest <= 20 ? Array(1...lowest) : [1] + Array(stride(from: 5, through: lowest, by: 5))
  }

  static func title(of ranking: RankingOverTime, limit: Int) -> String {
    let subjects = ranking.subject == .album ? "albums" : "artists"
    let range =
      [ranking.years.first, ranking.years.last].compactMap { $0?.year }.map(String.init)
      .joined(separator: " to ")
    return "The \(limit) most played \(subjects), \(range), and where each stood in each year"
  }

  /// What the chart does not say by itself: what the places are of, and which years are not
  /// reliable or not over.
  static func notes(of ranking: RankingOverTime) -> [String] {
    var notes = [
      "Places are among all of the year and count the plays that have a time. The chart follows the most played of the whole range."
    ]
    let uncertain = ranking.years.filter { $0.undatedShare >= uncertainShare }.map {
      String($0.year)
    }
    if !uncertain.isEmpty {
      notes.append(
        "In \(uncertain.formatted(.list(type: .and))), \(uncertainShare.formatted(.percent.precision(.fractionLength(0)))) or more of the plays have no time and are not ranked, so a place can be one or two off."
      )
    }
    if let partial = ranking.partialYear { notes.append("\(partial) is not over.") }
    return notes
  }

  /// A shape for each item, which with its color tells the lines apart. The same shapes are in the
  /// legend under the chart, so a line is found by its color and its shape.
  private static var symbols: [(shape: BasicChartSymbolShape, image: String)] {
    [
      (.circle, "circle.fill"), (.square, "square.fill"), (.triangle, "triangle.fill"),
      (.diamond, "diamond.fill"), (.pentagon, "pentagon.fill"), (.plus, "plus"),
      (.cross, "xmark"), (.asterisk, "asterisk"),
    ]
  }

  /// The eight colors that can be told apart, in the order that they are used, for a light and a
  /// dark background. More lines than that cannot have a color each, so a line also has a shape
  /// and a way its line is drawn.
  private static let palette: (light: [Int], dark: [Int]) = (
    [0x2A78D6, 0xEB6834, 0x1BAF7A, 0xEDA100, 0xE87BA4, 0x008300, 0x6250D6, 0xE34948],
    [0x3987E5, 0xD95926, 0x199E70, 0xC98500, 0xD55181, 0x008300, 0x9085E9, 0xE66767]
  )

  /// What makes a line like no other of up to 24. The first eight have each their own color and
  /// shape, and are solid. The next eight use the colors again with a dashed line, and the shape
  /// that is one along, so that no two lines have the same color and shape. The last eight are
  /// dotted. It depends only on the place in the order of the plays, so a line has the same look
  /// whatever the limit is.
  struct LineLook: Equatable {
    let colorSlot: Int
    let shapeSlot: Int
    /// 0 is solid, 1 dashed, 2 dotted.
    let tier: Int

    var dash: [CGFloat] { [[], [6, 3], [1, 3]][tier] }
  }

  static func look(at index: Int) -> LineLook {
    let count = palette.light.count
    return LineLook(
      colorSlot: index % count, shapeSlot: (index + index / count) % symbols.count,
      tier: min(index / count, 2))
  }

  /// What tells the lines apart in the chart. Two albums can have one name, so it is not the name.
  private static func key(of item: RankedOverTime) -> String { String(item.id) }

  private func color(at index: Int) -> Color {
    let slot = Self.look(at: index).colorSlot
    let hex = (colorScheme == .dark ? Self.palette.dark : Self.palette.light)[slot]
    return Color(
      red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255)
  }

  private func symbol(at index: Int) -> (shape: BasicChartSymbolShape, image: String) {
    Self.symbols[Self.look(at: index).shapeSlot]
  }

  /// The line and the shape of an item, as the chart draws them.
  private func swatch(at index: Int) -> some View {
    let look = Self.look(at: index)
    return HStack(spacing: 2) {
      Path { path in
        path.move(to: CGPoint(x: 0, y: 4))
        path.addLine(to: CGPoint(x: 18, y: 4))
      }
      .stroke(color(at: index), style: StrokeStyle(lineWidth: 2, dash: look.dash))
      .frame(width: 18, height: 8)
      Image(systemName: symbol(at: index).image).foregroundStyle(color(at: index))
    }
    .accessibilityHidden(true)
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Picker("Show", selection: $subject) {
          Text("Artists").tag(RankingSubject.artist.rawValue)
          Text("Albums").tag(RankingSubject.album.rawValue)
        }
        Picker("Top", selection: $selectedLimit) {
          ForEach(Self.limits, id: \.self) { Text($0.formatted()).tag($0) }
        }
        if let copy, ranking != nil { Button("Copy", action: copy) }
        if let export, ranking != nil { Button("Export…", action: export) }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let ranking, !ranking.items.isEmpty {
        chart(of: ranking)
        legend(of: ranking)
        VStack(alignment: .leading, spacing: 2) {
          Text(Self.title(of: ranking, limit: limit)).font(.caption.bold())
          ForEach(Self.notes(of: ranking), id: \.self) { Text($0) }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
      } else if failure == nil {
        ContentUnavailableView(
          "No Plays", systemImage: "chart.line.uptrend.xyaxis",
          description: Text("There are no plays with a time in the history that is shown."))
      }
    }
  }

  /// The names of the lines, with the color and the shape of each, in the order of their plays.
  private func legend(of ranking: RankingOverTime) -> some View {
    LazyVGrid(
      columns: [GridItem(.adaptive(minimum: 200), alignment: .leading)], alignment: .leading
    ) {
      ForEach(Array(ranking.items.enumerated()), id: \.element.id) { index, item in
        HStack(spacing: 4) {
          swatch(at: index)
          Text(item.title).lineLimit(1)
          Text("\(item.totalPlays.formatted())").foregroundStyle(.secondary)
          if let lowest = Self.lowestPlaceBelowChart(of: item, limit: limit) {
            Text("↓ \(lowest)").foregroundStyle(.secondary)
          }
        }
        .font(.caption)
        .accessibilityElement(children: .combine)
      }
    }
  }

  private func chart(of ranking: RankingOverTime) -> some View {
    let lowest = Self.lowestPlace(for: limit)
    let keys = ranking.items.map { Self.key(of: $0) }
    let colors = ranking.items.indices.map { color(at: $0) }
    let shapes = ranking.items.indices.map { symbol(at: $0).shape }
    let first = Double(ranking.years.first?.year ?? 0)
    let last = Double(ranking.years.last?.year ?? 0)
    return Chart {
      ForEach(Array(ranking.items.enumerated()), id: \.element.id) { index, item in
        ForEach(item.ranks) { place in
          if let rank = place.rank {
            // Rank 1 is at the top, so the places are plotted as negative numbers.
            let height = -Double(min(rank, lowest))
            LineMark(
              x: .value("Year", Double(place.year)), y: .value("Place", height),
              series: .value("Name", Self.key(of: item))
            )
            .foregroundStyle(by: .value("Name", Self.key(of: item)))
            .lineStyle(StrokeStyle(lineWidth: 2, dash: Self.look(at: index).dash))
            if rank > lowest {
              // A place below the chart is an arrow at the bottom, with no text that can run into
              // the others. The place is in the legend, in the table and read out.
              PointMark(x: .value("Year", Double(place.year)), y: .value("Place", height))
                .symbol {
                  Image(systemName: "arrow.down").font(.caption.bold()).foregroundStyle(
                    color(at: index))
                }
                .accessibilityLabel(item.title)
                .accessibilityValue(
                  "place \(rank) in \(place.year), below the chart, \(place.plays.formatted()) plays"
                )
            } else {
              PointMark(x: .value("Year", Double(place.year)), y: .value("Place", height))
                .foregroundStyle(by: .value("Name", Self.key(of: item)))
                .symbol(by: .value("Name", Self.key(of: item)))
                .accessibilityLabel(item.title)
                .accessibilityValue(
                  "place \(rank) in \(place.year), \(place.plays.formatted()) plays")
            }
          }
        }
      }
    }
    .chartForegroundStyleScale(domain: keys, range: colors)
    .chartSymbolScale(domain: keys, range: shapes)
    .chartLegend(.hidden)
    .chartXScale(domain: (first - 0.5)...(last + 0.5))
    .chartYScale(domain: -(Double(lowest) + 0.5)...(-0.5))
    .chartXAxis {
      AxisMarks(values: ranking.years.map { Double($0.year) }) { value in
        AxisGridLine()
        AxisValueLabel {
          if let year = value.as(Double.self) { Text(String(Int(year))) }
        }
      }
    }
    .chartYAxis {
      AxisMarks(position: .leading, values: Self.axisPlaces(for: limit).map { -Double($0) }) {
        value in
        AxisGridLine()
        AxisValueLabel {
          if let place = value.as(Double.self) { Text(String(Int(-place))) }
        }
      }
    }
    .chartYAxisLabel("Place")
    // The scales do not change with the data, and nothing animates when a picker changes.
    .transaction { $0.animation = nil }
    .frame(minHeight: 260)
  }
}

private func sample(limit: Int = 3) -> RankingOverTime {
  func item(_ id: Int, _ name: String, _ ranks: [Int?]) -> RankedOverTime {
    RankedOverTime(
      id: id, title: name, artist: nil, totalPlays: 100,
      ranks: ranks.enumerated().map {
        YearRank(year: 2020 + $0.offset, rank: $0.element, plays: $0.element.map { 50 - $0 } ?? 0)
      })
  }
  return RankingOverTime(
    subject: .artist,
    years: (2020...2025).map { RankingYear(year: $0, undatedShare: $0 == 2020 ? 0.14 : 0.01) },
    items: [
      item(1, "Stereolab", [1, 2, 1, 3, 2, 1]), item(2, "The Beatles", [2, 1, 4, nil, 1, 2]),
      item(3, "Led Zeppelin", [3, 5, 2, 1, 87, 4]),
    ], partialYear: 2025)
}

#Preview("Three items") {
  OverTimeContent(
    ranking: sample(), failure: nil, limit: 5, subject: .constant("artist"),
    selectedLimit: .constant(5), copy: {}, export: {})
}

#Preview("No plays") {
  OverTimeContent(
    ranking: nil, failure: nil, limit: 5, subject: .constant("artist"),
    selectedLimit: .constant(5), copy: nil, export: nil)
}

#Preview("Failed") {
  OverTimeContent(
    ranking: nil, failure: "The archive was left in the middle of an update.", limit: 5,
    subject: .constant("artist"), selectedLimit: .constant(5), copy: nil, export: nil)
}
