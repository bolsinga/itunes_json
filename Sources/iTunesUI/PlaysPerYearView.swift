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

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown

  @State private var model: PlaysPerYearModel
  /// The counts of the archive when the chart was asked for. A change of them reads it again.
  private let counts: ArchiveCounts?

  public init(reader: any ArchiveReading, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: PlaysPerYearModel(reader: reader))
    self.counts = counts
  }

  private var selectedMeasure: RankingMeasure {
    RankingMeasure(rawValue: measure) ?? .plays
  }

  public var body: some View {
    PlaysPerYearContent(
      years: model.years, failure: model.failure, showSnapshots: showSnapshots,
      measure: $measure.showing { RankingMeasure.validRaw($0, fallback: .plays) },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(id: counts) { await model.load() }
  }

  private var markdown: String {
    model.years.formatted(
      .markdown(
        title: PlaysPerYearContent.title(of: selectedMeasure), showsSnapshots: showSnapshots))
  }
}

/// The controls and the chart, from values only.
struct PlaysPerYearContent: View {
  let years: [YearPlays]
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
  static func playsTooltip(for key: String, in years: [YearPlays]) -> ChartTooltipContent? {
    years.first { String($0.year) == key }.map {
      ChartTooltipContent(
        title: key,
        lines: ["\($0.plays.formatted()) plays", "Play time: \($0.formattedPlayTime())"])
    }
  }

  /// What the pointer on the bar of a year says in the chart of snapshots, from the year.
  static func snapshotsTooltip(for key: String, in years: [YearPlays]) -> ChartTooltipContent? {
    years.first { String($0.year) == key }.map {
      ChartTooltipContent(title: key, lines: ["\($0.snapshots.formatted()) snapshots"])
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
      Chart(years) { year in
        BarMark(
          x: .value("Year", String(year.year)),
          y: .value(selectedMeasure == .plays ? "Plays" : "Hours", value(of: year))
        )
        .accessibilityLabel(String(year.year))
        .accessibilityValue(
          selectedMeasure == .plays
            ? "\(year.plays.formatted()) plays" : year.formattedPlayTime())
      }
      // The bars grow or shrink to the other measure. Reduce Motion is respected by the system.
      .animation(.smooth, value: measure)
      .chartXAxis { AxisMarks(values: labelledYears) }
      .chartYAxis { yAxis }
      .chartYAxisLabel(selectedMeasure == .plays ? "Plays" : "Hours")
      .barHover { Self.playsTooltip(for: $0, in: years) }
      .frame(minHeight: 160, maxHeight: 280)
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
            let plays = Text(year.plays.formatted())
            let time = Text(year.formattedPlayTime())
            if selectedMeasure == .plays {
              plays
              time.font(.caption).foregroundStyle(.secondary)
            } else {
              time
              plays.font(.caption).foregroundStyle(.secondary)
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
    ], failure: nil, showSnapshots: false, measure: .constant("plays"), copy: {}, export: {})
}

#Preview("With the snapshots") {
  PlaysPerYearContent(
    years: [
      YearPlays(year: 2022, plays: 900, playTime: 216_000_000, snapshots: 12),
      YearPlays(year: 2023, plays: 0, playTime: 0, snapshots: 0),
      YearPlays(year: 2024, plays: 1500, playTime: 360_000_000, snapshots: 300),
    ], failure: nil, showSnapshots: true, measure: .constant("plays"), copy: {}, export: {})
}

#Preview("Failed") {
  PlaysPerYearContent(
    years: [], failure: "The archive was left in the middle of an update.", showSnapshots: false,
    measure: .constant("time"), copy: nil, export: nil)
}
