//
//  SessionsView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Charts
import SwiftUI
import iTunesArchive

/// The sessions of songs played one after another (RFC 0008, Step 6).
struct SessionsView: View {
  /// A change of the start or of the archive finds the sessions again.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: SessionsModel
  private let counts: ArchiveCounts?

  init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: SessionsModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  var body: some View {
    SessionsContent(
      sessions: model.sessions, failure: model.failure, timeZone: policy.timeZone,
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(id: LoadID(policy: policy, counts: counts)) {
      await model.load(policy: policy, counts: counts)
    }
  }

  private var markdown: String {
    model.sessions.map { SessionsMarkdown(timeZone: policy.timeZone, locale: locale).format($0) }
      ?? ""
  }
}

/// The chart of the gaps, the summaries, the table of lengths and the longest sessions, from
/// values only.
private struct SessionsContent: View {
  /// The gaps marked on the axis of the chart, in seconds: a second to a week.
  static let ticks: [TimeInterval] = [1, 10, 60, 600, 3_600, 6 * 3_600, 86_400, 7 * 86_400]

  @Environment(\.locale) private var locale

  let sessions: ListeningSessions?
  let failure: String?
  let timeZone: TimeZone
  let copy: (() -> Void)?
  let export: (() -> Void)?

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        if let copy, sessions != nil {
          Button(action: copy) {
            Text("Copy", bundle: #bundle, comment: "A button that copies the report as Markdown.")
          }
        }
        if let export, sessions != nil {
          Button(action: export) {
            Text(
              "Export…", bundle: #bundle, comment: "A button that saves the report as Markdown.")
          }
        }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let sessions {
        if sessions.window == nil {
          unavailable(SessionsWording.noDays(locale: locale))
        } else if sessions.gaps < ListeningHistory.sessionMinimumGaps {
          unavailable(SessionsWording.tooFewGaps(sessions.gaps, locale: locale))
        } else if sessions.fit == nil {
          unavailable(SessionsWording.noGroups(locale: locale))
        } else {
          report(of: sessions)
        }
      }
    }
  }

  private func unavailable(_ description: String) -> some View {
    ContentUnavailableView {
      Label {
        Text(
          "No Sessions", bundle: #bundle,
          comment: "The title shown when no sessions of songs played one after another are found.")
      } icon: {
        Image(systemName: "waveform.path")
      }
    } description: {
      Text(description)
    }
  }

  private func report(of sessions: ListeningSessions) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(SessionsWording.title(of: sessions, timeZone: timeZone, locale: locale))
          .font(.headline)
        if let warning = SessionsWording.warning(for: sessions, locale: locale) {
          Label(warning, systemImage: "exclamationmark.triangle")
            .foregroundStyle(.orange)
        }
        ForEach(SessionsWording.summaries(of: sessions, locale: locale), id: \.self) { Text($0) }
        chart(of: sessions)
          .frame(minHeight: 220)
          .padding(.top, 12)
          .accessibilityHidden(true)
        table(of: sessions)
        if !sessions.longest.isEmpty {
          Text(SessionsWording.longestHeading(locale: locale)).font(.subheadline.bold())
          VStack(alignment: .leading, spacing: 2) {
            ForEach(sessions.longest) {
              Text(SessionsWording.about($0, timeZone: timeZone, locale: locale))
            }
          }
          .monospacedDigit()
          .font(.caption)
        }
        VStack(alignment: .leading, spacing: 2) {
          ForEach(SessionsWording.notes(for: sessions, locale: locale), id: \.self) { Text($0) }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, 4)
    }
  }

  private func chart(of sessions: ListeningSessions) -> some View {
    let inside = SessionsChartLabels.insideName(locale: locale)
    let between = SessionsChartLabels.betweenName(locale: locale)
    let top = sessions.bins.last?.upper ?? 1
    return Chart {
      ForEach(sessions.bins, id: \.lower) { bin in
        RectangleMark(
          xStart: .value(SessionsChartLabels.gap, bin.lower),
          xEnd: .value(SessionsChartLabels.gap, bin.upper),
          yStart: .value(SessionsChartLabels.gaps, 0),
          yEnd: .value(SessionsChartLabels.gaps, bin.count)
        )
        .foregroundStyle(.gray.opacity(0.4))
      }
      ForEach(sessions.bins, id: \.lower) { bin in
        LineMark(
          x: .value(SessionsChartLabels.gap, (bin.lower + bin.upper) / 2),
          y: .value(SessionsChartLabels.gaps, bin.inside),
          series: .value(SessionsChartLabels.kind, inside)
        )
        .foregroundStyle(by: .value(SessionsChartLabels.kind, inside))
        .interpolationMethod(.catmullRom)
        LineMark(
          x: .value(SessionsChartLabels.gap, (bin.lower + bin.upper) / 2),
          y: .value(SessionsChartLabels.gaps, bin.between),
          series: .value(SessionsChartLabels.kind, between)
        )
        .foregroundStyle(by: .value(SessionsChartLabels.kind, between))
        .interpolationMethod(.catmullRom)
      }
      if let fit = sessions.fit {
        RuleMark(x: .value(SessionsChartLabels.gap, fit.crossing))
          .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
          .foregroundStyle(.secondary)
          .annotation(position: .top, alignment: .leading) {
            Text(SessionsWording.length(fit.limit, locale: locale))
              .font(.caption2)
              .foregroundStyle(.secondary)
          }
      }
    }
    .chartForegroundStyleScale(domain: [inside, between], range: [Color.teal, Color.orange])
    .chartXScale(domain: 0...top)
    .chartXAxis {
      AxisMarks(values: Self.ticks.map { log($0) }) { value in
        AxisGridLine()
        AxisValueLabel {
          if let gap = value.as(Double.self) {
            Text(SessionsWording.length(exp(gap), locale: locale))
          }
        }
      }
    }
    .chartXAxisLabel {
      Text(
        "Gap between songs", bundle: #bundle,
        comment:
          "The label of the axis of the time from the end of one song to the start of the next, in a chart."
      )
    }
  }

  private func table(of sessions: ListeningSessions) -> some View {
    Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 2) {
      GridRow {
        Text(SessionsWording.lengthHeading(locale: locale)).gridColumnAlignment(.leading)
        Text(SessionsWording.sessionsHeading(locale: locale))
        Text(SessionsWording.shareHeading(locale: locale))
      }
      .font(.caption.bold())
      ForEach(sessions.lengths, id: \.upTo) { bin in
        GridRow {
          Text(SessionsWording.name(of: bin, locale: locale))
          Text(bin.sessions.formatted(.number.locale(locale)))
          Text(SessionsWording.share(of: bin, in: sessions, locale: locale))
        }
        .monospacedDigit()
        .font(.caption)
      }
    }
  }
}

/// The labels of the values of the chart.
private enum SessionsChartLabels {
  static let gap = LocalizedStringResource(
    "Gap between songs", bundle: #bundle,
    comment:
      "The label of the axis of the time from the end of one song to the start of the next, in a chart."
  )
  static let gaps = LocalizedStringResource(
    "Gaps", bundle: #bundle,
    comment: "The label of the axis of the number of gaps between songs, in a chart.")
  static let kind = LocalizedStringResource(
    "Kind", bundle: #bundle,
    comment: "The label of the curves of a chart: gaps inside a session or between sessions.")

  static func insideName(locale: Locale) -> String {
    String(
      localized: LocalizedStringResource(
        "Inside a session", locale: locale, bundle: #bundle,
        comment: "The name of the curve of the short gaps between songs of one session, in a chart."
      ))
  }

  static func betweenName(locale: Locale) -> String {
    String(
      localized: LocalizedStringResource(
        "Between sessions", locale: locale, bundle: #bundle,
        comment: "The name of the curve of the long gaps between sessions, in a chart."))
  }
}

/// Sessions with gaps of about 10 seconds inside and about 14 hours between.
private func sample(undatedShare: Double = 0.02) -> ListeningSessions {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  let start = calendar.date(from: DateComponents(year: 2022, month: 1, day: 2)) ?? .now
  let end = calendar.date(from: DateComponents(year: 2026, month: 12, day: 22)) ?? .now
  let fit = SessionGapFit(
    insideMean: log(10), insideDeviation: 1.1, insideWeight: 0.9, betweenMean: log(14 * 3_600),
    betweenDeviation: 1.4, crossing: log(25 * 60), overlap: 0.012)
  let count = 40_000
  let bins = (0..<30).map { index -> ListeningSessions.GapBin in
    let lower = Double(index) * 0.5
    let expected = fit.expected(from: lower, to: lower + 0.5, count: count)
    return ListeningSessions.GapBin(
      lower: lower, upper: lower + 0.5,
      count: Int((expected.inside + expected.between).rounded()), inside: expected.inside,
      between: expected.between)
  }
  let longest = (0..<10).map { index in
    let begin = start.addingTimeInterval(Double(index) * 40 * 86_400 + 19 * 3_600)
    return ListeningSession(
      start: begin, end: begin.addingTimeInterval(Double(6 - index / 3) * 3_600),
      songs: 90 - index * 4, artist: index.isMultiple(of: 3) ? nil : "Artist \(index)")
  }
  return ListeningSessions(
    window: DateInterval(start: start, end: end), days: 1_815, daysPlayed: 1_420, gaps: count,
    fit: fit, bins: bins, sessions: 4_100, medianLength: 48 * 60, medianSongs: 11,
    lengths: [
      .init(upTo: 15 * 60, sessions: 900), .init(upTo: 30 * 60, sessions: 700),
      .init(upTo: 60 * 60, sessions: 1_000), .init(upTo: 120 * 60, sessions: 900),
      .init(upTo: 240 * 60, sessions: 500), .init(upTo: nil, sessions: 100),
    ], longest: longest, undatedShare: undatedShare)
}

#Preview("Sessions") {
  SessionsContent(sessions: sample(), failure: nil, timeZone: .gmt, copy: {}, export: {})
    .padding()
    .frame(width: 640, height: 820)
}

#Preview("Many undated") {
  SessionsContent(
    sessions: sample(undatedShare: 0.3), failure: nil, timeZone: .gmt, copy: nil, export: nil
  )
  .padding()
}

#Preview("Too few gaps") {
  SessionsContent(
    sessions: ListeningSessions(
      window: DateInterval(start: .now.addingTimeInterval(-30 * 86_400), end: .now), days: 30,
      gaps: 40), failure: nil, timeZone: .gmt, copy: nil, export: nil)
}
