//
//  ReturnsView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import SwiftUI
import iTunesArchive

/// Which albums are gone back to again and again, which stay, and which peaked once (RFC 0008,
/// Step 5).
struct ReturnsView: View {
  /// A change of the start or of the archive finds the runs again. The kind and the limit only
  /// choose what is shown, so they do not.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// These are per window, so they are `@SceneStorage`. The kind is stored as its raw value.
  @SceneStorage("returns.kind") private var kind = AlbumReturn.Kind.comesBack.rawValue
  @SceneStorage("returns.limit") private var limit = ReturnsContent.defaultLimit

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  /// The color of the charts, unless another is given.
  static let defaultColor = Color.teal

  @State private var model: ReturnsModel
  private let counts: ArchiveCounts?
  private let color: Color

  /// - Parameter color: The color of the charts.
  init(
    history: ListeningHistoryStore, counts: ArchiveCounts? = nil,
    color: Color = ReturnsView.defaultColor
  ) {
    _model = State(initialValue: ReturnsModel(store: history))
    self.counts = counts
    self.color = color
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  private var shownLimit: Int { ReturnsContent.validLimit(limit) }
  private var shownKind: AlbumReturn.Kind { ReturnsContent.validKind(kind) }

  var body: some View {
    ReturnsContent(
      returns: model.returns, failure: model.failure, kind: shownKind, limit: shownLimit,
      timeZone: policy.timeZone,
      selectedKind: $kind.showing { ReturnsContent.validKind($0).rawValue },
      selectedLimit: $limit.showing { ReturnsContent.validLimit($0) },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } },
      color: color
    )
    .task(id: LoadID(policy: policy, counts: counts)) {
      await model.load(policy: policy, counts: counts)
    }
  }

  private var markdown: String {
    model.returns.map {
      ReturnsMarkdown(limit: shownLimit, timeZone: policy.timeZone, locale: locale).format($0)
    } ?? ""
  }
}

/// The controls and the list, from values only.
private struct ReturnsContent: View {
  static let limits = [10, 20, 40]
  static let defaultLimit = 20

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.locale) private var locale

  let returns: AlbumReturns?
  let failure: String?
  let kind: AlbumReturn.Kind
  /// How many albums are shown.
  let limit: Int
  let timeZone: TimeZone
  @Binding var selectedKind: String
  @Binding var selectedLimit: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?
  var color = ReturnsView.defaultColor

  /// A stored limit that is not offered is the default.
  static func validLimit(_ stored: Int) -> Int {
    limits.contains(stored) ? stored : defaultLimit
  }

  /// A stored kind that is not known is the first.
  static func validKind(_ stored: String) -> AlbumReturn.Kind {
    AlbumReturn.Kind(rawValue: stored) ?? .comesBack
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Picker(selection: $selectedKind) {
          ForEach(AlbumReturn.Kind.allCases, id: \.self) {
            Text(ReturnsWording.name(of: $0)).tag($0.rawValue)
          }
        } label: {
          Text(
            "Albums", bundle: #bundle,
            comment: "The label of the picker of which kind of albums is shown.")
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        Picker(selection: $selectedLimit) {
          ForEach(Self.limits, id: \.self) { Text($0.formatted(.number.locale(locale))).tag($0) }
        } label: {
          Text(
            "Top", bundle: #bundle,
            comment: "The label of the picker of how many albums are shown.")
        }
        .fixedSize()
        if let copy, returns != nil {
          Button(action: copy) {
            Text("Copy", bundle: #bundle, comment: "A button that copies the report as Markdown.")
          }
        }
        if let export, returns != nil {
          Button(action: export) {
            Text(
              "Export…", bundle: #bundle, comment: "A button that saves the report as Markdown.")
          }
        }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let returns {
        if returns.window == nil {
          ContentUnavailableView {
            Label {
              Text(
                "Not Enough History", bundle: #bundle,
                comment: "The title shown when the history does not reach back far enough.")
            } icon: {
              Image(systemName: "calendar.badge.exclamationmark")
            }
          } description: {
            Text(ReturnsWording.tooShort(locale: locale))
          }
        } else {
          report(of: returns)
        }
      }
    }
  }

  private func report(of returns: AlbumReturns) -> some View {
    let albums = returns.albums(kind)
    return ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(ReturnsWording.title(of: returns, timeZone: timeZone, locale: locale)).font(.headline)
        if let warning = ReturnsWording.warning(for: returns, locale: locale) {
          Label(warning, systemImage: "exclamationmark.triangle")
            .foregroundStyle(.orange)
        }
        Text(ReturnsWording.about(kind, locale: locale))
        if kind == .comesBack, let typical = ReturnsWording.typical(of: returns, locale: locale) {
          Text(typical)
        }
        if albums.isEmpty {
          Text(
            "No albums are of this kind.", bundle: #bundle,
            comment:
              "Shown in place of a list of albums that is empty, in which albums are gone back to."
          )
          .foregroundStyle(.secondary)
        }
        VStack(alignment: .leading, spacing: 6) {
          ForEach(Array(albums.prefix(limit).enumerated()), id: \.element.id) { index, album in
            row(album, place: index + 1)
          }
          if let more = ReturnsWording.more(albums.count - min(albums.count, limit), locale: locale)
          {
            Text(more).font(.caption).foregroundStyle(.secondary)
          }
        }
        VStack(alignment: .leading, spacing: 2) {
          ForEach(ReturnsWording.notes(for: returns, locale: locale), id: \.self) { Text($0) }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, 4)
    }
    // Nothing animates when the kind or the limit changes.
    .transaction { $0.animation = nil }
  }

  private let chartSize = CGSize(width: 140, height: 30)

  private func row(_ album: AlbumReturn, place: Int) -> some View {
    let name = VStack(alignment: .leading, spacing: 0) {
      Text(album.title).lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
      if let artist = album.artist {
        Text(artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
      }
    }
    let headline = Text(ReturnsWording.headline(of: album, timeZone: timeZone, locale: locale))
    let detail = ReturnsWording.detail(of: album, timeZone: timeZone, locale: locale).map {
      Text($0).font(.caption).foregroundStyle(.secondary)
    }
    let plays = Text(ReturnsWording.playsAndFrom(of: album, timeZone: timeZone, locale: locale))
      .monospacedDigit()
      .font(.caption).foregroundStyle(.secondary)
    let chart = ShareSparkline(
      shares: album.shares, fitted: album.shares.map { $0.map { _ in album.usual } },
      color: color, shaded: album.episodes.map(\.months)
    )
    .frame(width: chartSize.width, height: chartSize.height)
    return Group {
      if dynamicTypeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 4) {
          HStack(alignment: .firstTextBaseline) {
            Text(RowWording.place(place, locale: locale)).foregroundStyle(.secondary)
            name
          }
          headline
          detail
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
            headline
            detail
            plays
          }
          chart
        }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      RowWording.accessibilityLabel(
        place: place, title: album.title, artist: album.artist, locale: locale)
    )
    .accessibilityValue(
      ReturnsWording.accessibilityValue(for: album, timeZone: timeZone, locale: locale))
  }
}

private func sample(estimatedShare: Double = 0.02) -> AlbumReturns {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  let start = calendar.date(from: DateComponents(year: 2020, month: 1, day: 1)) ?? .now
  let end = calendar.date(from: DateComponents(year: 2025, month: 1, day: 1)) ?? .now
  func date(_ month: Int) -> Date {
    calendar.date(byAdding: .month, value: month, to: start) ?? start
  }
  func album(
    _ id: Int, _ title: String, _ artist: String, kind: AlbumReturn.Kind, from: Int,
    runs: [Range<Int>], usual: Double, playedThrough: Double = 0.1
  ) -> AlbumReturn {
    let months = 60 - from
    // Runs well above a usual share, with some wobble, the same each time the preview is drawn.
    let shares = (0..<months).map { month -> Double? in
      let high = runs.contains { $0.contains(month) }
      return (high ? 0.03 : usual) * (1 + 0.3 * sin(Double(month) * 1.7 + Double(id)))
    }
    let episodes = runs.map {
      AlbumReturn.Episode(
        months: $0,
        interval: DateInterval(start: date(from + $0.lowerBound), end: date(from + $0.upperBound)),
        plays: 120)
    }
    return AlbumReturn(
      id: id, title: title, artist: artist, kind: kind, from: date(from), months: months,
      plays: 480, episodes: episodes, usual: usual, playedThrough: playedThrough, shares: shares)
  }
  return AlbumReturns(
    window: DateInterval(start: start, end: end), estimatedShare: estimatedShare,
    albums: [
      .comesBack: [
        album(
          1, "Dots and Loops", "Stereolab", kind: .comesBack, from: 2,
          runs: [0..<2, 14..<16, 27..<28, 41..<43], usual: 0.001),
        album(
          2, "Haha Sound", "Broadcast", kind: .comesBack, from: 10, runs: [0..<3, 30..<31],
          usual: 0.0),
      ],
      .stays: [
        album(
          3, "Emperor Tomato Ketchup", "Stereolab", kind: .stays, from: 0, runs: [],
          usual: 0.01, playedThrough: 0.8)
      ],
      .peakedOnce: [
        album(
          4, "Tender Buttons", "Broadcast", kind: .peakedOnce, from: 6, runs: [0..<3], usual: 0)
      ],
    ], typicalReturn: 14, others: 812, tooFew: 41)
}

#Preview("Going Back") {
  ReturnsContent(
    returns: sample(), failure: nil, kind: .comesBack, limit: 20, timeZone: .gmt,
    selectedKind: .constant(AlbumReturn.Kind.comesBack.rawValue), selectedLimit: .constant(20),
    copy: {}, export: {}
  )
  .padding()
}

#Preview("Peaked once") {
  ReturnsContent(
    returns: sample(estimatedShare: 0.3), failure: nil, kind: .peakedOnce, limit: 20,
    timeZone: .gmt, selectedKind: .constant(AlbumReturn.Kind.peakedOnce.rawValue),
    selectedLimit: .constant(20), copy: nil, export: nil, color: .purple
  )
  .padding()
}

#Preview("Not enough history") {
  ReturnsContent(
    returns: AlbumReturns(window: nil), failure: nil, kind: .comesBack, limit: 20,
    timeZone: .gmt, selectedKind: .constant(AlbumReturn.Kind.comesBack.rawValue),
    selectedLimit: .constant(20), copy: nil, export: nil)
}
