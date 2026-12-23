//
//  OrderView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import SwiftUI
import iTunesArchive

/// Which albums are played in order and which are shuffled (RFC 0008, Step 6).
struct OrderView: View {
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
  @SceneStorage("order.kind") private var kind = AlbumOrder.Kind.inOrder.rawValue
  @SceneStorage("order.limit") private var limit = OrderContent.defaultLimit

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: OrderModel
  private let counts: ArchiveCounts?

  init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: OrderModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  private var shownLimit: Int { OrderContent.validLimit(limit) }
  private var shownKind: AlbumOrder.Kind { OrderContent.validKind(kind) }

  var body: some View {
    OrderContent(
      order: model.order, failure: model.failure, kind: shownKind, limit: shownLimit,
      timeZone: policy.timeZone,
      selectedKind: $kind.showing { OrderContent.validKind($0).rawValue },
      selectedLimit: $limit.showing { OrderContent.validLimit($0) },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(id: LoadID(policy: policy, counts: counts)) {
      await model.load(policy: policy, counts: counts)
    }
  }

  private var markdown: String {
    model.order.map {
      OrderMarkdown(limit: shownLimit, timeZone: policy.timeZone, locale: locale).format($0)
    } ?? ""
  }
}

/// The controls and the list, from values only.
private struct OrderContent: View {
  static let limits = [10, 20, 40]
  static let defaultLimit = 20
  /// The colors of the runs in order and of the shuffled runs.
  static let inOrderColor = Color.teal
  static let shuffledColor = Color.orange

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.locale) private var locale

  let order: AlbumOrder?
  let failure: String?
  let kind: AlbumOrder.Kind
  /// How many albums are shown.
  let limit: Int
  let timeZone: TimeZone
  @Binding var selectedKind: String
  @Binding var selectedLimit: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?

  /// A stored limit that is not offered is the default.
  static func validLimit(_ stored: Int) -> Int {
    limits.contains(stored) ? stored : defaultLimit
  }

  /// A stored kind that is not known is the first.
  static func validKind(_ stored: String) -> AlbumOrder.Kind {
    AlbumOrder.Kind(rawValue: stored) ?? .inOrder
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Picker(selection: $selectedKind) {
          ForEach(AlbumOrder.Kind.allCases, id: \.self) {
            Text(OrderWording.name(of: $0)).tag($0.rawValue)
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
        if let copy, order != nil {
          Button(action: copy) {
            Text("Copy", bundle: #bundle, comment: "A button that copies the report as Markdown.")
          }
        }
        if let export, order != nil {
          Button(action: export) {
            Text(
              "Export…", bundle: #bundle, comment: "A button that saves the report as Markdown.")
          }
        }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let order {
        if order.window == nil {
          unavailable(SessionsWording.noDays(locale: locale))
        } else if !order.split {
          unavailable(OrderWording.noSessions(locale: locale))
        } else if order.runs == 0 {
          unavailable(OrderWording.noRuns(locale: locale))
        } else {
          report(of: order)
        }
      }
    }
  }

  private func unavailable(_ description: String) -> some View {
    ContentUnavailableView {
      Label {
        Text(
          "No Runs of Albums", bundle: #bundle,
          comment:
            "The title shown when no songs of one album were played one after another in a session."
        )
      } icon: {
        Image(systemName: "list.number")
      }
    } description: {
      Text(description)
    }
  }

  private func report(of order: AlbumOrder) -> some View {
    let albums = order.albums(by: kind, limit: .max)
    return ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(OrderWording.title(of: order, timeZone: timeZone, locale: locale)).font(.headline)
        if let warning = OrderWording.warning(for: order, locale: locale) {
          Label(warning, systemImage: "exclamationmark.triangle")
            .foregroundStyle(.orange)
        }
        ForEach(OrderWording.summaries(of: order, locale: locale), id: \.self) { Text($0) }
        Text(OrderWording.about(kind, locale: locale)).font(.subheadline.bold())
        if albums.isEmpty {
          Text(
            "No albums are of this kind.", bundle: #bundle,
            comment:
              "Shown in place of a list of albums that is empty, in which albums are played in order."
          )
          .foregroundStyle(.secondary)
        }
        VStack(alignment: .leading, spacing: 6) {
          ForEach(Array(albums.prefix(limit).enumerated()), id: \.element.id) { index, album in
            row(album, place: index + 1)
          }
          if let more = FadingWording.more(albums.count - min(albums.count, limit), locale: locale)
          {
            Text(more).font(.caption).foregroundStyle(.secondary)
          }
        }
        VStack(alignment: .leading, spacing: 2) {
          ForEach(OrderWording.notes(for: order, locale: locale), id: \.self) { Text($0) }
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

  /// A bar of the runs of an album: in order, then shuffled.
  private func bar(of album: AlbumRuns) -> some View {
    GeometryReader { proxy in
      HStack(spacing: 1) {
        Rectangle().fill(Self.inOrderColor)
          .frame(width: proxy.size.width * album.inOrderShare)
        Rectangle().fill(Self.shuffledColor)
      }
    }
    .frame(width: 120, height: 8)
    .clipShape(Capsule())
  }

  private func row(_ album: AlbumRuns, place: Int) -> some View {
    let name = VStack(alignment: .leading, spacing: 0) {
      Text(album.title).lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
      if let artist = album.artist {
        Text(artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
      }
    }
    let headline = Text(OrderWording.headline(of: album, kind: kind, locale: locale))
    let detail = Text(OrderWording.detail(of: album, timeZone: timeZone, locale: locale))
      .monospacedDigit()
      .font(.caption).foregroundStyle(.secondary)
    return Group {
      if dynamicTypeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 4) {
          HStack(alignment: .firstTextBaseline) {
            Text(RowWording.place(place, locale: locale)).foregroundStyle(.secondary)
            name
          }
          headline
          detail
          bar(of: album)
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
          }
          bar(of: album)
        }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      RowWording.accessibilityLabel(
        place: place, title: album.title, artist: album.artist, locale: locale)
    )
    .accessibilityValue(
      OrderWording.accessibilityValue(for: album, kind: kind, timeZone: timeZone, locale: locale))
  }
}

private func sample(undatedShare: Double = 0.02) -> AlbumOrder {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  let start = calendar.date(from: DateComponents(year: 2022, month: 1, day: 2)) ?? .now
  let end = calendar.date(from: DateComponents(year: 2026, month: 12, day: 22)) ?? .now
  func album(
    _ id: Int, _ title: String, _ artist: String?, runs: Int, inOrder: Int, whole: Int
  ) -> AlbumRuns {
    AlbumRuns(
      id: id, title: title, artist: artist, trackCount: 10, runs: runs, inOrder: inOrder,
      shuffled: runs - inOrder, whole: whole, songs: runs * 7,
      latest: start.addingTimeInterval(Double(id) * 40 * 86_400))
  }
  return AlbumOrder(
    window: DateInterval(start: start, end: end), days: 1_815, split: true, songs: 40_000,
    runs: 2_400, inOrder: 1_900, shuffled: 500, whole: 610, inOrderSongs: 15_000,
    shuffledSongs: 3_000, chanceInOrder: 0.021, unnumbered: 12,
    albums: [
      album(1, "Dots and Loops", "Stereolab", runs: 40, inOrder: 39, whole: 22),
      album(2, "Haha Sound", "Broadcast", runs: 25, inOrder: 20, whole: 9),
      album(3, "Emperor Tomato Ketchup", "Stereolab", runs: 31, inOrder: 12, whole: 2),
      album(4, "Now That's What I Call Music", nil, runs: 12, inOrder: 1, whole: 0),
    ], undatedShare: undatedShare)
}

#Preview("In Order") {
  OrderContent(
    order: sample(), failure: nil, kind: .inOrder, limit: 20, timeZone: .gmt,
    selectedKind: .constant(AlbumOrder.Kind.inOrder.rawValue), selectedLimit: .constant(20),
    copy: {}, export: {}
  )
  .padding()
  .frame(width: 720, height: 640)
}

#Preview("Shuffled") {
  OrderContent(
    order: sample(undatedShare: 0.3), failure: nil, kind: .shuffled, limit: 20, timeZone: .gmt,
    selectedKind: .constant(AlbumOrder.Kind.shuffled.rawValue), selectedLimit: .constant(20),
    copy: nil, export: nil
  )
  .padding()
}

#Preview("No sessions") {
  OrderContent(
    order: AlbumOrder(window: DateInterval(start: .now, duration: 86_400 * 30), days: 30),
    failure: nil, kind: .inOrder, limit: 20, timeZone: .gmt,
    selectedKind: .constant(AlbumOrder.Kind.inOrder.rawValue), selectedLimit: .constant(20),
    copy: nil, export: nil)
}
