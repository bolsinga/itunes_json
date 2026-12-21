//
//  DayLikelihoodView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import SwiftUI
import iTunesArchive

/// How much more or less likely than usual each weekday, each month and the days after plays, or
/// after none, are to have a play of an artist or album (RFC 0008, Step 4). The Chance report
/// shows it in a sheet for the row that is chosen.
struct DayLikelihoodView: View {
  /// A change of the start, of the archive or of what is asked fits the days again.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
    let subject: RankingSubject
    let index: Int
    let days: Int?
  }

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale
  @Environment(\.dismiss) private var dismiss

  @State private var model: DayLikelihoodModel
  private let policy: ListeningPolicy
  private let counts: ArchiveCounts?
  private let subject: RankingSubject
  private let item: ItemDayChance
  private let days: Int?

  init(
    history: ListeningHistoryStore, policy: ListeningPolicy, counts: ArchiveCounts?,
    subject: RankingSubject, item: ItemDayChance, days: Int?
  ) {
    _model = State(initialValue: DayLikelihoodModel(store: history))
    self.policy = policy
    self.counts = counts
    self.subject = subject
    self.item = item
    self.days = days
  }

  var body: some View {
    NavigationStack {
      DayLikelihoodContent(
        likelihood: model.likelihood, failure: model.failure, name: item.title,
        timeZone: policy.timeZone,
        copy: copyMarkdown.map { action in { action.perform(markdown) } },
        export: exportMarkdown.map { action in { action.perform(markdown) } }
      )
      .padding()
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button {
            dismiss()
          } label: {
            Text("Done", bundle: #bundle, comment: "A button that closes the sheet.")
          }
        }
      }
    }
    #if os(macOS)
      .frame(minWidth: 560, idealWidth: 640, minHeight: 480, idealHeight: 640)
    #endif
    .task(
      id: LoadID(policy: policy, counts: counts, subject: subject, index: item.id, days: days)
    ) {
      await model.load(
        policy: policy, counts: counts, subject: subject, index: item.id, days: days)
    }
  }

  private var markdown: String {
    model.likelihood.map {
      DayLikelihoodMarkdown(timeZone: policy.timeZone, locale: locale).format($0)
    } ?? ""
  }
}

/// The usual day and the lists, from values only.
struct DayLikelihoodContent: View {
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.locale) private var locale
  @Environment(\.calendar) private var calendar

  let likelihood: DayLikelihood?
  let failure: String?
  /// The name shown while the days are fitted.
  let name: String
  let timeZone: TimeZone
  let copy: (() -> Void)?
  let export: (() -> Void)?

  private let barWidth: CGFloat = 200

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text(title).font(.headline)
        Spacer()
        MarkdownButtons(
          copy: likelihood != nil ? copy : nil, export: likelihood != nil ? export : nil)
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let likelihood {
        if let reason = DayLikelihoodWording.unavailable(likelihood, locale: locale) {
          ContentUnavailableView {
            Label {
              Text(
                "Nothing to Compare", bundle: #bundle,
                comment: "The title shown when kinds of day cannot be compared.")
            } icon: {
              Image(systemName: "calendar.badge.exclamationmark")
            }
          } description: {
            Text(reason)
          }
        } else {
          report(of: likelihood)
        }
      } else if failure == nil {
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
  }

  private var title: String {
    likelihood.map { DayLikelihoodWording.title(of: $0, timeZone: timeZone, locale: locale) }
      ?? name
  }

  private func report(of likelihood: DayLikelihood) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(DayLikelihoodWording.usual(of: likelihood, locale: locale))
        ForEach(DayLikelihoodSection.allCases, id: \.self) { section in
          let factors = section.factors(of: likelihood, firstWeekday: calendar.firstWeekday)
          if !factors.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
              HStack {
                Text(DayLikelihoodWording.heading(of: section, locale: locale))
                  .font(.subheadline.bold())
                Spacer()
                if !dynamicTypeSize.isAccessibilitySize {
                  ChangeScaleHeader().frame(width: barWidth)
                }
              }
              ForEach(factors) { row($0, level: likelihood.level) }
            }
          }
        }
        if !likelihood.grid.isEmpty {
          VStack(alignment: .leading, spacing: 6) {
            Text(DayLikelihoodWording.gridHeading(locale: locale)).font(.subheadline.bold())
            DayChanceGrid(likelihood: likelihood, firstWeekday: calendar.firstWeekday)
            Text(DayLikelihoodWording.gridNote(locale: locale))
              .font(.caption).foregroundStyle(.secondary)
          }
        }
        VStack(alignment: .leading, spacing: 2) {
          ForEach(DayLikelihoodWording.notes(for: likelihood, locale: locale), id: \.self) {
            Text($0)
          }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, 4)
    }
    // Nothing animates when the days are fitted again.
    .transaction { $0.animation = nil }
  }

  /// More likely is blue, less likely orange, and not clearly different gray.
  private func color(of factor: FactorLikelihood) -> Color {
    guard factor.differs else { return .secondary }
    return factor.ratio > 1 ? .blue : .orange
  }

  private func row(_ factor: FactorLikelihood, level: Double) -> some View {
    let name = Text(DayLikelihoodWording.name(of: factor.factor, locale: locale))
      .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
    let words = VStack(alignment: .trailing, spacing: 0) {
      Text(DayLikelihoodWording.likely(factor, locale: locale))
        .foregroundStyle(factor.differs ? .primary : .secondary)
      Text(DayLikelihoodWording.days(factor.played, of: factor.days, locale: locale))
        .font(.caption).foregroundStyle(.secondary)
    }
    .monospacedDigit()
    let bar = ChangeRangeBar(ratio: factor.ratio, range: factor.range, color: color(of: factor))
      .help(DayLikelihoodWording.range(of: factor, level: level, locale: locale))
    return Group {
      if dynamicTypeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 4) {
          name
          words
          bar
        }
      } else {
        HStack(alignment: .center) {
          name
          Spacer(minLength: 8)
          words
          bar.frame(width: barWidth)
        }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(DayLikelihoodWording.name(of: factor.factor, locale: locale))
    .accessibilityValue(
      DayLikelihoodWording.accessibilityValue(for: factor, level: level, locale: locale))
  }
}

private func sample(months: Bool = false) -> DayLikelihood {
  let end = Date(timeIntervalSince1970: 1_797_638_400)
  func factor(_ factor: DayFactor, _ ratio: Double, _ spread: Double, days: Int = 52)
    -> FactorLikelihood
  {
    FactorLikelihood(
      factor: factor, days: days, played: Int(Double(days) * 0.25 * ratio), ratio: ratio,
      range: (ratio / spread)...(ratio * spread))
  }
  let weekdays = [0.8, 0.9, 1.0, 0.95, 1.1, 1.3, 2.1].enumerated().map {
    factor(.weekday($0.offset + 1), $0.element, $0.offset == 6 ? 1.4 : 1.6)
  }
  return DayLikelihood(
    subject: .artist, id: 0, title: "Stereolab",
    window: DateInterval(start: end.addingTimeInterval(-365 * 86_400), end: end), days: 365,
    played: 91, level: 0.99, weekdays: weekdays,
    months: months ? (1...12).map { factor(.month($0), 1, 1.8, days: 31) } : [],
    lately: [factor(.afterPlay, 2.6, 1.3, days: 90), factor(.afterQuiet, 0.3, 1.7, days: 60)],
    grid: (1...7).flatMap { weekday in
      (1...12).map { month in
        DayGridCell(
          weekday: weekday, month: month, days: 4 + (month + weekday) % 2,
          played: weekday == 7 ? 3 : (month * weekday) % 3)
      }
    })
}

#Preview("Factors") {
  DayLikelihoodContent(
    likelihood: sample(), failure: nil, name: "Stereolab", timeZone: .gmt, copy: {}, export: {}
  )
  .padding()
  .frame(width: 640, height: 640)
}

#Preview("Too few days") {
  DayLikelihoodContent(
    likelihood: DayLikelihood(
      subject: .artist, id: 0, title: "Stereolab",
      window: DateInterval(start: .now.addingTimeInterval(-30 * 86_400), end: .now), days: 30,
      played: 4, level: 0.99),
    failure: nil, name: "Stereolab", timeZone: .gmt, copy: nil, export: nil
  )
  .padding()
}

#Preview("Grid") {
  DayChanceGrid(likelihood: sample(), firstWeekday: 1)
    .padding()
    .frame(width: 640)
}
