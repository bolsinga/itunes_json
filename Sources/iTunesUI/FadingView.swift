//
//  FadingView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import SwiftUI
import iTunesArchive

/// How fast each album added during the history fades (RFC 0008, Step 5).
public struct FadingView: View {
  /// A change of the start or of the archive fits the albums again. The limit only cuts the list,
  /// so it does not.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// This is per window, so it is `@SceneStorage`.
  @SceneStorage("fading.limit") private var limit = FadingContent.defaultLimit

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  /// The color of the charts, unless another is given.
  public static let defaultColor = Color.orange

  @State private var model: FadingModel
  private let counts: ArchiveCounts?
  private let color: Color

  /// - Parameter color: The color of the charts.
  public init(
    history: ListeningHistoryStore, counts: ArchiveCounts? = nil,
    color: Color = FadingView.defaultColor
  ) {
    _model = State(initialValue: FadingModel(store: history))
    self.counts = counts
    self.color = color
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  private var shownLimit: Int { FadingContent.validLimit(limit) }

  public var body: some View {
    FadingContent(
      fading: model.fading, failure: model.failure, limit: shownLimit,
      timeZone: policy.timeZone,
      selectedLimit: $limit.showing { FadingContent.validLimit($0) },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } },
      color: color
    )
    .task(id: LoadID(policy: policy, counts: counts)) {
      await model.load(policy: policy, counts: counts)
    }
  }

  private var markdown: String {
    model.fading.map {
      FadingMarkdown(limit: shownLimit, timeZone: policy.timeZone, locale: locale).format($0)
    } ?? ""
  }
}

/// The controls and the list, from values only.
struct FadingContent: View {
  static let limits = [10, 20, 40]
  static let defaultLimit = 20

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.locale) private var locale

  let fading: AlbumFading?
  let failure: String?
  /// How many albums are shown.
  let limit: Int
  let timeZone: TimeZone
  @Binding var selectedLimit: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?
  var color = FadingView.defaultColor

  /// A stored limit that is not offered is the default.
  static func validLimit(_ stored: Int) -> Int {
    limits.contains(stored) ? stored : defaultLimit
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Picker(selection: $selectedLimit) {
          ForEach(Self.limits, id: \.self) { Text($0.formatted(.number.locale(locale))).tag($0) }
        } label: {
          Text(
            "Top", bundle: #bundle,
            comment: "The label of the picker of how many albums are shown.")
        }
        .fixedSize()
        if let copy, fading != nil {
          Button(action: copy) {
            Text("Copy", bundle: #bundle, comment: "A button that copies the report as Markdown.")
          }
        }
        if let export, fading != nil {
          Button(action: export) {
            Text(
              "Export…", bundle: #bundle, comment: "A button that saves the report as Markdown.")
          }
        }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let fading {
        if fading.window == nil {
          ContentUnavailableView {
            Label {
              Text(
                "Not Enough History", bundle: #bundle,
                comment: "The title shown when the history does not reach back far enough.")
            } icon: {
              Image(systemName: "calendar.badge.exclamationmark")
            }
          } description: {
            Text(FadingWording.tooShort(locale: locale))
          }
        } else if fading.albums.isEmpty {
          ContentUnavailableView {
            Label {
              Text(
                "No Albums to Fit", bundle: #bundle,
                comment: "The title shown when no album added during the history can be fitted.")
            } icon: {
              Image(systemName: "chart.line.downtrend.xyaxis")
            }
          } description: {
            Text(
              "No album added during the history that is shown has enough months and plays to fit.",
              bundle: #bundle, comment: "Why how fast albums fade is empty.")
          }
        } else {
          report(of: fading)
        }
      }
    }
  }

  private func report(of fading: AlbumFading) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(FadingWording.title(of: fading, timeZone: timeZone, locale: locale)).font(.headline)
        if let warning = FadingWording.warning(for: fading, locale: locale) {
          Label(warning, systemImage: "exclamationmark.triangle")
            .foregroundStyle(.orange)
        }
        if let typical = FadingWording.typical(of: fading, locale: locale) {
          Text(typical)
        }
        VStack(alignment: .leading, spacing: 6) {
          ForEach(Array(fading.albums.prefix(limit).enumerated()), id: \.element.id) {
            index, album in
            row(album, place: index + 1, level: fading.level)
          }
          if let more = FadingWording.more(
            fading.albums.count - min(fading.albums.count, limit), locale: locale)
          {
            Text(more).font(.caption).foregroundStyle(.secondary)
          }
        }
        VStack(alignment: .leading, spacing: 2) {
          ForEach(FadingWording.notes(for: fading, locale: locale), id: \.self) { Text($0) }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, 4)
    }
    // Nothing animates when the limit changes.
    .transaction { $0.animation = nil }
  }

  private let chartSize = CGSize(width: 140, height: 30)

  private func row(_ album: AlbumFade, place: Int, level: Double) -> some View {
    let name = VStack(alignment: .leading, spacing: 0) {
      Text(album.title).lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
      if let artist = album.artist {
        Text(artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
      }
    }
    let halfLife = Text(FadingWording.halfLife(of: album, locale: locale))
      .foregroundStyle(album.isKnown ? .primary : .secondary)
    let settles = Text(FadingWording.settles(album, locale: locale))
      .font(.caption).foregroundStyle(.secondary)
    let plays = Text(FadingWording.playsAndAdded(of: album, timeZone: timeZone, locale: locale))
      .monospacedDigit()
      .font(.caption).foregroundStyle(.secondary)
    let chart = ShareSparkline(shares: album.shares, fitted: album.fitted, color: color)
      .frame(width: chartSize.width, height: chartSize.height)
    return Group {
      if dynamicTypeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 4) {
          HStack(alignment: .firstTextBaseline) {
            Text(RowWording.place(place, locale: locale)).foregroundStyle(.secondary)
            name
          }
          halfLife
          settles
          plays
          chart
        }
      } else {
        HStack(alignment: .center) {
          Text(RowWording.place(place, locale: locale)).monospacedDigit().foregroundStyle(
            .secondary
          )
          .frame(minWidth: 28, alignment: .trailing)
          name
          Spacer(minLength: 8)
          VStack(alignment: .trailing, spacing: 0) {
            halfLife
            settles
            plays
          }
          chart
        }
      }
    }
    .help(FadingWording.words(for: album, level: level, locale: locale))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      RowWording.accessibilityLabel(
        place: place, title: album.title, artist: album.artist, locale: locale)
    )
    .accessibilityValue(
      FadingWording.accessibilityValue(for: album, level: level, timeZone: timeZone, locale: locale)
    )
  }
}

private func sample(estimatedShare: Double = 0.02) -> AlbumFading {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  let start = calendar.date(from: DateComponents(year: 2020, month: 1, day: 1)) ?? .now
  let end = calendar.date(from: DateComponents(year: 2025, month: 1, day: 1)) ?? .now
  func album(
    _ id: Int, _ title: String, _ artist: String, month: Int, plays: Double, halfLife: Double,
    range: ClosedRange<Double>, floor: Double
  ) -> AlbumFade {
    let added = calendar.date(byAdding: .month, value: month, to: start) ?? start
    let months = 60 - month
    // A fade with some wobble around it, the same each time the preview is drawn.
    let fitted = (0..<months).map { age -> Double? in
      0.03 * pow(0.5, (Double(age) + 0.5) / halfLife) + floor
    }
    let shares = fitted.enumerated().map { index, value in
      value.map { $0 * (1 + 0.35 * sin(Double(index) * 1.9 + Double(id))) }
    }
    return AlbumFade(
      id: id, title: title, artist: artist, added: added, months: months, plays: plays,
      halfLife: halfLife, range: range, settles: floor / (0.03 + floor), shares: shares,
      fitted: fitted)
  }
  return AlbumFading(
    window: DateInterval(start: start, end: end), level: 0.95, typicalHalfLife: 3.8,
    estimatedShare: estimatedShare,
    albums: [
      album(
        1, "Dots and Loops", "Stereolab", month: 2, plays: 1_204, halfLife: 3.1, range: 2.2...4.6,
        floor: 0.004),
      album(
        2, "Haha Sound", "Broadcast", month: 10, plays: 610, halfLife: 7.4, range: 4.1...14,
        floor: 0.0001),
      album(
        3, "Tender Buttons", "Broadcast", month: 30, plays: 98, halfLife: 5, range: 0.8...26,
        floor: 0.002),
    ], addedBefore: 812, tooFew: 341)
}

#Preview("Fading") {
  FadingContent(
    fading: sample(), failure: nil, limit: 20, timeZone: .gmt, selectedLimit: .constant(20),
    copy: {}, export: {}
  )
  .padding()
}

#Preview("Many estimated") {
  FadingContent(
    fading: sample(estimatedShare: 0.3), failure: nil, limit: 2, timeZone: .gmt,
    selectedLimit: .constant(10), copy: nil, export: nil, color: .purple
  )
  .padding()
}

#Preview("Not enough history") {
  FadingContent(
    fading: AlbumFading(window: nil, level: 0.95), failure: nil, limit: 20, timeZone: .gmt,
    selectedLimit: .constant(20), copy: nil, export: nil)
}
