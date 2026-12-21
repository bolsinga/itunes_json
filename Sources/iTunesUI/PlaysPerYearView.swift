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
  @Environment(\.locale) private var locale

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
        title: PlaysPerYearContent.title(of: selectedMeasure, locale: locale), locale: locale,
        showsSnapshots: showSnapshots, estimates: model.estimates))
  }
}

/// The controls and the chart, from values only.
struct PlaysPerYearContent: View {
  let years: [YearPlays]
  /// The estimate of each year, which is empty when the plays that have no time are not estimated.
  let estimates: [Int: YearEstimate]
  let failure: String?
  let showSnapshots: Bool
  @Binding var measure: String
  let copy: (() -> Void)?
  let export: (() -> Void)?

  @Environment(\.locale) private var locale

  private var selectedMeasure: RankingMeasure {
    RankingMeasure(rawValue: measure) ?? .plays
  }

  /// The heading of the Markdown, and the name of the chart.
  static func title(of measure: RankingMeasure, locale: Locale = .current) -> String {
    switch measure {
    case .plays:
      String(
        localized: LocalizedStringResource(
          "Plays per year", locale: locale, bundle: #bundle,
          comment: "The title of the report of the times that songs were played in each year."))
    case .playTime:
      String(
        localized: LocalizedStringResource(
          "Play time per year", locale: locale, bundle: #bundle,
          comment: "The title of the report of how long songs were played in each year."))
    }
  }

  /// What the pointer on the bar of a year says in the chart of plays, from the year.
  static func playsTooltip(
    for key: String, in years: [YearPlays], estimates: [Int: YearEstimate] = [:],
    locale: Locale = .current
  ) -> ChartTooltipContent? {
    years.first { String($0.year) == key }.map { year in
      guard let estimate = estimates[year.year] else {
        return ChartTooltipContent(
          title: key,
          lines: [
            year.plays.formatted(.plays.locale(locale)),
            ReportWording.playTime(year.formattedPlayTime(locale: locale), locale: locale),
          ])
      }
      return ChartTooltipContent(
        title: key,
        lines: [
          Int(estimate.totalPlays.rounded()).formatted(.plays.locale(locale)),
          ReportWording.datedAndEstimated(
            dated: estimate.datedPlays, estimated: estimate.estimatedPlays, locale: locale),
          ReportWording.playTime(
            PlayTime.format(milliseconds: Int(estimate.totalPlayTime), locale: locale),
            locale: locale),
        ])
    }
  }

  /// How wide a bar is when the estimate is on, as a share of the width of its year. The stripes
  /// are drawn over the bar, so they need the width.
  private static let barWidth = 0.8

  /// What the pointer on the bar of a year says in the chart of snapshots, from the year.
  static func snapshotsTooltip(for key: String, in years: [YearPlays], locale: Locale = .current)
    -> ChartTooltipContent?
  {
    years.first { String($0.year) == key }.map {
      ChartTooltipContent(title: key, lines: [$0.snapshots.formatted(.snapshots.locale(locale))])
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
          Text(number, format: .number.notation(.compactName).locale(locale))
            .frame(width: 40, alignment: .trailing)
        }
      }
    }
  }

  /// The stripes of the estimated plays, drawn as lines over the part of each bar that is estimated.
  /// They are at one slope and one distance in every bar, whatever its size, and are sharp at any
  /// scale, since they are not a picture.
  private func stripes(over proxy: ChartProxy) -> some View {
    GeometryReader { geometry in
      if let plot = proxy.plotFrame {
        let frame = geometry[plot]
        let rects: [CGRect] = years.compactMap { year in
          guard let estimate = estimates[year.year],
            let band = proxy.positionRange(forX: String(year.year))
          else { return nil }
          let parts = values(of: estimate)
          guard let top = proxy.position(forY: parts.dated + parts.estimated),
            let bottom = proxy.position(forY: parts.dated)
          else { return nil }
          let width = (band.upperBound - band.lowerBound) * Self.barWidth
          return CGRect(
            x: frame.minX + (band.lowerBound + band.upperBound) / 2 - width / 2,
            y: frame.minY + min(top, bottom), width: width, height: abs(bottom - top))
        }
        Canvas { context, _ in
          for rect in rects { StripedFill.draw(stripes: rect, in: context) }
        }
      }
    }
    .allowsHitTesting(false)
  }

  /// What the stripes are, and that they are a model.
  private var estimateNote: some View {
    HStack(alignment: .top, spacing: 8) {
      StripedSwatch().frame(width: 14, height: 14).accessibilityHidden(true)
      Text(
        "Striped plays are an estimate. Music did not date them, so they are spread over the time since the snapshot before them or since the song was added. A year that has snapshots far apart is less sure.",
        bundle: #bundle,
        comment: "A note under the chart of the plays of each year, with the estimate."
      )
      .font(.caption)
      .foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Picker(selection: $measure) {
          ForEach(RankingMeasure.allCases, id: \.self) {
            Text(ReportWording.measure($0, locale: locale)).tag($0.rawValue)
          }
        } label: {
          Text(
            "By", bundle: #bundle,
            comment: "The label of the picker of whether a report is by plays or by play time.")
        }
        MarkdownButtons(copy: copy, export: export)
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
              x: .value(ChartLabels.year, String(year.year)), yStart: .value(ChartLabels.start, 0),
              yEnd: .value(ChartLabels.dated, parts.dated), width: .ratio(Self.barWidth)
            )
            .cornerRadius(0)
            .accessibilityLabel(String(year.year))
            .accessibilityValue(ReportWording.datedPlays(estimate.datedPlays, locale: locale))
            // The light fill under the stripes, which are drawn over it by the chart.
            BarMark(
              x: .value(ChartLabels.year, String(year.year)),
              yStart: .value(ChartLabels.dated, parts.dated),
              yEnd: .value(ChartLabels.estimated, parts.dated + parts.estimated),
              width: .ratio(Self.barWidth)
            )
            .cornerRadius(0)
            .foregroundStyle(StripedFill.base)
            .accessibilityLabel(String(year.year))
            .accessibilityValue(
              ReportWording.estimatedPlays(estimate.estimatedPlays, locale: locale))
          } else {
            BarMark(
              x: .value(ChartLabels.year, String(year.year)),
              y: .value(
                selectedMeasure == .plays ? ChartLabels.plays : ChartLabels.hours, value(of: year))
            )
            .accessibilityLabel(String(year.year))
            .accessibilityValue(
              selectedMeasure == .plays
                ? year.plays.formatted(.plays.locale(locale))
                : year.formattedPlayTime(locale: locale))
          }
        }
      }
      // The bars grow or shrink to the other measure, which Reduce Motion respects. With the
      // estimate the stripes are drawn over the bars and would not move with them, so it does not.
      .animation(estimates.isEmpty ? .smooth : nil, value: measure)
      .chartXAxis { AxisMarks(values: labelledYears) }
      .chartYAxis { yAxis }
      .chartYAxisLabel {
        Text(selectedMeasure == .plays ? ChartLabels.plays : ChartLabels.hours)
      }
      .chartOverlay { proxy in stripes(over: proxy) }
      .barHover { Self.playsTooltip(for: $0, in: years, estimates: estimates, locale: locale) }
      .frame(minHeight: 160, maxHeight: 280)
      if !estimates.isEmpty { estimateNote }
      if showSnapshots {
        // How often the archive was read in each year, to compare with the plays above. A year
        // with few snapshots has its plays dated by few readings.
        Chart(years) { year in
          BarMark(
            x: .value(ChartLabels.year, String(year.year)),
            y: .value(ChartLabels.snapshots, Double(year.snapshots))
          )
          .foregroundStyle(.secondary)
          .accessibilityLabel(String(year.year))
          .accessibilityValue(year.snapshots.formatted(.snapshots.locale(locale)))
        }
        .chartXAxis { AxisMarks(values: labelledYears) }
        .chartYAxis { yAxis }
        .chartYAxisLabel { Text(ChartLabels.snapshots) }
        .barHover { Self.snapshotsTooltip(for: $0, in: years, locale: locale) }
        .frame(height: 100)
      }
      List(years.reversed()) { year in
        HStack {
          Text(String(year.year)).monospacedDigit()
          Spacer()
          VStack(alignment: .trailing) {
            let estimate = estimates[year.year]
            let plays = Text(
              (estimate.map { Int($0.totalPlays.rounded()) } ?? year.plays).formatted(
                .number.locale(locale)))
            let time = Text(
              estimate.map { PlayTime.format(milliseconds: Int($0.totalPlayTime), locale: locale) }
                ?? year.formattedPlayTime(locale: locale))
            if selectedMeasure == .plays {
              plays
              time.font(.caption).foregroundStyle(.secondary)
            } else {
              time
              plays.font(.caption).foregroundStyle(.secondary)
            }
            if let estimate {
              Text(
                ReportWording.datedAndEstimated(
                  dated: estimate.datedPlays, estimated: estimate.estimatedPlays, locale: locale)
              )
              .font(.caption).foregroundStyle(.secondary)
            }
            if showSnapshots {
              Text(year.snapshots.formatted(.snapshots.locale(locale)))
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
