//
//  PlaysPerYearView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Charts
import SwiftUI
import iTunesArchive

/// How often, or for how long, songs were played in each year of an archive.
public struct PlaysPerYearView: View {
  /// This is per window, so it is `@SceneStorage`, and it is stored as its raw value.
  @SceneStorage("playsPerYear.measure") private var measure = RankingMeasure.plays.rawValue
  /// Whether the chart of the snapshots is shown, which the settings of the app choose.
  @AppStorage(ListeningSettings.showSnapshotsKey) private var showSnapshots = ListeningSettings
    .defaultShowSnapshots
  /// Whether the plays that have no time are estimated, which the settings of the app choose.
  @AppStorage(ListeningSettings.estimatePlaysKey) private var estimatePlays = ListeningSettings
    .defaultEstimatePlays

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown

  @State private var model: PlaysPerYearModel
  /// The counts of the archive when the chart was asked for. A change of them reads it again.
  private let counts: ArchiveCounts?

  /// A change of the archive or of the setting of the estimate reads again.
  private struct LoadID: Hashable {
    let counts: ArchiveCounts?
    let estimate: Bool
  }

  /// - Parameter history: Where the history of the estimate is read, which the other reports of
  ///   the window share.
  public init(
    reader: any ArchiveReading, history: ListeningHistoryStore? = nil,
    counts: ArchiveCounts? = nil
  ) {
    _model = State(initialValue: PlaysPerYearModel(reader: reader, store: history))
    self.counts = counts
  }

  private var selectedMeasure: RankingMeasure {
    RankingMeasure(rawValue: measure) ?? .plays
  }

  public var body: some View {
    PlaysPerYearContent(
      years: model.years, estimates: model.estimates, failure: model.failure,
      showSnapshots: showSnapshots,
      measure: $measure.showing { RankingMeasure.validRaw($0, fallback: .plays) },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(id: LoadID(counts: counts, estimate: estimatePlays)) {
      await model.load(counts: counts, estimate: estimatePlays)
    }
  }

  private var markdown: String {
    model.years.formatted(
      .markdown(
        title: PlaysPerYearContent.title(of: selectedMeasure), showsSnapshots: showSnapshots,
        estimates: model.estimates))
  }
}

/// The controls and the chart, from values only.
struct PlaysPerYearContent: View {
  @Environment(\.colorScheme) private var colorScheme

  let years: [YearPlays]
  /// The estimate of each year, which is empty when the plays that have no time are not estimated.
  let estimates: [Int: YearEstimate]
  let failure: String?
  let showSnapshots: Bool
  @Binding var measure: String
  let copy: (() -> Void)?
  let export: (() -> Void)?

  private var selectedMeasure: RankingMeasure {
    RankingMeasure(rawValue: measure) ?? .plays
  }

  /// The heading of the Markdown, and the name of the chart.
  static func title(of measure: RankingMeasure) -> String {
    switch measure {
    case .plays: "Plays per year"
    case .playTime: "Play time per year"
    }
  }

  /// What the pointer on the bar of a year says in the chart of plays, from the year.
  static func playsTooltip(
    for key: String, in years: [YearPlays], estimates: [Int: YearEstimate] = [:]
  ) -> ChartTooltipContent? {
    years.first { String($0.year) == key }.map { year in
      guard let estimate = estimates[year.year] else {
        return ChartTooltipContent(
          title: key,
          lines: ["\(year.plays.formatted()) plays", "Play time: \(year.formattedPlayTime())"])
      }
      return ChartTooltipContent(
        title: key,
        lines: [
          "\(Int(estimate.totalPlays.rounded()).formatted()) plays",
          "\(estimate.datedPlays.formatted()) dated + \(Int(estimate.estimatedPlays.rounded()).formatted()) estimated",
          "Play time: \(PlayTime.format(milliseconds: Int(estimate.totalPlayTime)))",
        ])
    }
  }

  /// The fill of the bars of estimated plays: diagonal stripes of the color of the others, so that
  /// they are not told apart by a color alone. The stripes are a tile that repeats, so they have
  /// the same slope and the same distance in a bar of any size.
  func estimatedStyle() -> ImagePaint {
    StripePaint.paint(for: colorScheme)
  }

  /// What the pointer on the bar of a year says in the chart of snapshots, from the year.
  static func snapshotsTooltip(for key: String, in years: [YearPlays]) -> ChartTooltipContent? {
    years.first { String($0.year) == key }.map {
      ChartTooltipContent(title: key, lines: ["\($0.snapshots.formatted()) snapshots"])
    }
  }

  /// The height of the part of a bar that has a date, and of the part that is estimated.
  private func values(of estimate: YearEstimate) -> (dated: Double, estimated: Double) {
    switch selectedMeasure {
    case .plays: (Double(estimate.datedPlays), estimate.estimatedPlays)
    case .playTime:
      (Double(estimate.datedPlayTime) / 3_600_000, estimate.estimatedPlayTime / 3_600_000)
    }
  }

  /// The height of a bar. Time is in hours, so the axis reads in units that fit.
  private func value(of year: YearPlays) -> Double {
    switch selectedMeasure {
    case .plays: Double(year.plays)
    case .playTime: Double(year.playTime) / 3_600_000
    }
  }

  /// At most about 8 labels on the axis, so the years of a long history do not run into each other.
  private var labelledYears: [String] {
    let step = max(1, (years.count + 7) / 8)
    return years.enumerated().filter { $0.offset % step == 0 }.map { String($0.element.year) }
  }

  /// The labels of the left axis have one width in both charts, so the years line up.
  @AxisContentBuilder
  private var yAxis: some AxisContent {
    AxisMarks(position: .leading) { value in
      AxisGridLine()
      AxisValueLabel {
        if let number = value.as(Double.self) {
          Text(number, format: .number.notation(.compactName))
            .frame(width: 40, alignment: .trailing)
        }
      }
    }
  }

  /// What the stripes are, and that they are a model.
  private var estimateNote: some View {
    HStack(alignment: .top, spacing: 8) {
      Rectangle().fill(estimatedStyle()).frame(width: 14, height: 14)
        .accessibilityHidden(true)
      Text(
        "Striped plays are an estimate. Music did not date them, so they are spread over the time since the snapshot before them or since the song was added. A year that has snapshots far apart is less sure."
      )
      .font(.caption)
      .foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Picker("By", selection: $measure) {
          Text("Plays").tag(RankingMeasure.plays.rawValue)
          Text("Play Time").tag(RankingMeasure.playTime.rawValue)
        }
        if let copy { Button("Copy", action: copy) }
        if let export { Button("Export…", action: export) }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      Chart {
        ForEach(years) { year in
          if let estimate = estimates[year.year] {
            // The plays that have a date, with the estimate of the others on top of them.
            let parts = values(of: estimate)
            BarMark(
              x: .value("Year", String(year.year)), yStart: .value("From", 0),
              yEnd: .value("Dated", parts.dated)
            )
            .accessibilityLabel(String(year.year))
            .accessibilityValue("\(estimate.datedPlays.formatted()) plays that have a date")
            BarMark(
              x: .value("Year", String(year.year)), yStart: .value("Dated", parts.dated),
              yEnd: .value("Estimated", parts.dated + parts.estimated)
            )
            .foregroundStyle(estimatedStyle())
            .accessibilityLabel(String(year.year))
            .accessibilityValue(
              "\(Int(estimate.estimatedPlays.rounded()).formatted()) plays estimated")
          } else {
            BarMark(
              x: .value("Year", String(year.year)),
              y: .value(selectedMeasure == .plays ? "Plays" : "Hours", value(of: year))
            )
            .accessibilityLabel(String(year.year))
            .accessibilityValue(
              selectedMeasure == .plays
                ? "\(year.plays.formatted()) plays" : year.formattedPlayTime())
          }
        }
      }
      // The bars grow or shrink to the other measure. Reduce Motion is respected by the system.
      .animation(.smooth, value: measure)
      .chartXAxis { AxisMarks(values: labelledYears) }
      .chartYAxis { yAxis }
      .chartYAxisLabel(selectedMeasure == .plays ? "Plays" : "Hours")
      .barHover { Self.playsTooltip(for: $0, in: years, estimates: estimates) }
      .frame(minHeight: 160, maxHeight: 280)
      if !estimates.isEmpty { estimateNote }
      if showSnapshots {
        // How often the archive was read in each year, to compare with the plays above. A year
        // with few snapshots has its plays dated by few readings.
        Chart(years) { year in
          BarMark(
            x: .value("Year", String(year.year)), y: .value("Snapshots", Double(year.snapshots))
          )
          .foregroundStyle(.secondary)
          .accessibilityLabel(String(year.year))
          .accessibilityValue("\(year.snapshots.formatted()) snapshots")
        }
        .chartXAxis { AxisMarks(values: labelledYears) }
        .chartYAxis { yAxis }
        .chartYAxisLabel("Snapshots")
        .barHover { Self.snapshotsTooltip(for: $0, in: years) }
        .frame(height: 100)
      }
      List(years.reversed()) { year in
        HStack {
          Text(String(year.year)).monospacedDigit()
          Spacer()
          VStack(alignment: .trailing) {
            let estimate = estimates[year.year]
            let plays = Text(
              estimate.map { Int($0.totalPlays.rounded()) }.map { $0.formatted() }
                ?? year.plays.formatted())
            let time = Text(
              estimate.map { PlayTime.format(milliseconds: Int($0.totalPlayTime)) }
                ?? year.formattedPlayTime())
            if selectedMeasure == .plays {
              plays
              time.font(.caption).foregroundStyle(.secondary)
            } else {
              time
              plays.font(.caption).foregroundStyle(.secondary)
            }
            if let estimate {
              Text(
                "\(estimate.datedPlays.formatted()) dated + \(Int(estimate.estimatedPlays.rounded()).formatted()) estimated"
              )
              .font(.caption).foregroundStyle(.secondary)
            }
            if showSnapshots {
              Text("\(year.snapshots.formatted()) snapshots")
                .font(.caption).foregroundStyle(.secondary)
            }
          }
          .monospacedDigit()
        }
      }
    }
  }
}

#Preview("Plays per year") {
  PlaysPerYearContent(
    years: [
      YearPlays(year: 2022, plays: 900, playTime: 216_000_000, snapshots: 12),
      YearPlays(year: 2023, plays: 0, playTime: 0, snapshots: 0),
      YearPlays(year: 2024, plays: 1500, playTime: 360_000_000, snapshots: 300),
    ], estimates: [:], failure: nil, showSnapshots: false, measure: .constant("plays"), copy: {},
    export: {})
}

#Preview("With the estimate") {
  PlaysPerYearContent(
    years: [
      YearPlays(year: 2004, plays: 0, playTime: 0, snapshots: 0),
      YearPlays(year: 2005, plays: 5000, playTime: 1_200_000_000, snapshots: 1),
      YearPlays(year: 2006, plays: 900, playTime: 216_000_000, snapshots: 12),
    ],
    estimates: [
      2004: YearEstimate(
        year: 2004, datedPlays: 0, estimatedPlays: 1800, datedPlayTime: 0,
        estimatedPlayTime: 432_000_000),
      2005: YearEstimate(
        year: 2005, datedPlays: 60, estimatedPlays: 2100, datedPlayTime: 14_000_000,
        estimatedPlayTime: 500_000_000),
      2006: YearEstimate(
        year: 2006, datedPlays: 700, estimatedPlays: 400, datedPlayTime: 168_000_000,
        estimatedPlayTime: 96_000_000),
    ], failure: nil, showSnapshots: false, measure: .constant("plays"), copy: {}, export: {})
}

#Preview("With the snapshots") {
  PlaysPerYearContent(
    years: [
      YearPlays(year: 2022, plays: 900, playTime: 216_000_000, snapshots: 12),
      YearPlays(year: 2023, plays: 0, playTime: 0, snapshots: 0),
      YearPlays(year: 2024, plays: 1500, playTime: 360_000_000, snapshots: 300),
    ], estimates: [:], failure: nil, showSnapshots: true, measure: .constant("plays"), copy: {},
    export: {})
}

#Preview("Failed") {
  PlaysPerYearContent(
    years: [], estimates: [:], failure: "The archive was left in the middle of an update.",
    showSnapshots: false, measure: .constant("time"), copy: nil, export: nil)
}

/// A tile of diagonal stripes, for the fill of what is estimated.
private struct StripeTile: View {
  static let side: CGFloat = 8

  var body: some View {
    Canvas { context, size in
      let side = size.width
      context.fill(
        Path(CGRect(origin: .zero, size: size)), with: .color(.accentColor.opacity(0.15)))
      // Lines that go up to the right: one through the middle of the tile and one through each of
      // the two corners that it does not touch. They go past the tile at both ends, so that no
      // stripe has an end in it, and the stripes continue from tile to tile with no gap.
      var lines = Path()
      for offset in [0, side, 2 * side] {
        lines.move(to: CGPoint(x: offset - 2 * side, y: 2 * side))
        lines.addLine(to: CGPoint(x: offset + side, y: -side))
      }
      context.stroke(lines, with: .color(.accentColor.opacity(0.65)), lineWidth: 2.5)
    }
    .frame(width: Self.side, height: Self.side)
  }
}

/// The tile as a paint that repeats, made once for each appearance.
@MainActor
private enum StripePaint {
  private static var paints = [ColorScheme: ImagePaint]()

  static func paint(for scheme: ColorScheme) -> ImagePaint {
    if let paint = paints[scheme] { return paint }
    let renderer = ImageRenderer(content: StripeTile().environment(\.colorScheme, scheme))
    renderer.scale = 2
    let image =
      renderer.cgImage.map { Image(decorative: $0, scale: 2) } ?? Image(systemName: "square")
    let paint = ImagePaint(image: image)
    paints[scheme] = paint
    return paint
  }
}
