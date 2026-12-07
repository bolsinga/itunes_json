//
//  OnThisDateView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import SwiftUI
import iTunesArchive

/// What was played on a date in each year of the history (RFC 0008, Step 1).
public struct OnThisDateView: View {
  /// A change of the archive or of what is asked reads again.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
    let month: Int
    let day: Int
    let subject: String
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// These are per window, so they are `@SceneStorage`. 0 is today, which is the date until one is
  /// chosen.
  @SceneStorage("onThisDate.month") private var month = 0
  @SceneStorage("onThisDate.day") private var day = 0
  @SceneStorage("onThisDate.subject") private var subject = RankingSubject.artist.rawValue

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown

  @State private var model: OnThisDateModel
  private let counts: ArchiveCounts?

  public init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: OnThisDateModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  /// The date that is shown: what is stored if it is a date, and today's month or day if not.
  private var date: OnThisDate {
    OnThisDate(month: month, day: day, in: policy.timeZone)
  }

  public var body: some View {
    OnThisDateContent(
      date: date, years: model.years, failure: model.failure, timeZone: policy.timeZone,
      month: $month.showing { OnThisDate(month: $0, day: day, in: policy.timeZone).month },
      day: $day.showing { OnThisDate(month: month, day: $0, in: policy.timeZone).day },
      subject: $subject.showing { RankingSubject.validRaw($0, fallback: .artist) },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(
      id: LoadID(policy: policy, counts: counts, month: date.month, day: date.day, subject: subject)
    ) {
      await model.load(
        policy: policy, counts: counts, month: date.month, day: date.day,
        subject: RankingSubject(rawValue: subject) ?? .artist)
    }
  }

  private var markdown: String {
    model.years.formatted(
      .markdown(title: "On this date, \(date.formatted(in: policy.timeZone))"))
  }
}

/// A month and a day, of any year. A month or day that is not one is today's.
struct OnThisDate: Hashable {
  var month: Int
  var day: Int

  /// - Parameter month: 1 to 12, or another number for today's month.
  /// - Parameter day: 1 to the days of the month (29 for February), or another number for today's
  ///   day, or the last day of the month if that is past it.
  init(month: Int, day: Int, in timeZone: TimeZone, now: Date = .now) {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let today = calendar.dateComponents([.month, .day], from: now)
    self.month = (1...12).contains(month) ? month : (today.month ?? 1)
    let days = Self.days(in: self.month)
    let chosen = (1...days).contains(day) ? day : (day == 0 ? (today.day ?? 1) : days)
    self.day = min(chosen, days)
  }

  /// The days of a month in a leap year, so that February 29 can be chosen.
  static func days(in month: Int) -> Int {
    switch month {
    case 2: 29
    case 4, 6, 9, 11: 30
    default: 31
    }
  }

  func formatted(in timeZone: TimeZone) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let date = calendar.date(from: DateComponents(year: 2024, month: month, day: day)) ?? .now
    return date.formatted(Date.FormatStyle(timeZone: timeZone).month(.wide).day())
  }
}

/// The controls and the lists, from values only.
struct OnThisDateContent: View {
  let date: OnThisDate
  let years: [DatePlays]
  let failure: String?
  let timeZone: TimeZone
  @Binding var month: Int
  @Binding var day: Int
  @Binding var subject: String
  let copy: (() -> Void)?
  let export: (() -> Void)?

  /// The name of a month in the language of the person. A calendar that has no locale names a
  /// month "M12".
  static func monthName(_ month: Int, timeZone: TimeZone, locale: Locale = .current) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    calendar.locale = locale
    return calendar.monthSymbols[month - 1]
  }

  /// A row is of a year and of an artist, album or song. The same one is in the lists of more than
  /// one year, so the year is part of what tells a row apart, or the list shows a row of one year
  /// where another year's is.
  struct Row: Identifiable {
    struct ID: Hashable {
      let year: Int
      let item: Int
    }

    let id: ID
    /// The rank of the row in its year: 1 for the first.
    let rank: Int
    let item: DatePlay
  }

  static func rows(of year: DatePlays) -> [Row] {
    year.items.enumerated().map {
      Row(id: Row.ID(year: year.year, item: $0.element.id), rank: $0.offset + 1, item: $0.element)
    }
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Picker("Month", selection: $month) {
          ForEach(1...12, id: \.self) { Text(Self.monthName($0, timeZone: timeZone)).tag($0) }
        }
        Picker("Day", selection: $day) {
          ForEach(1...OnThisDate.days(in: date.month), id: \.self) { Text($0.formatted()).tag($0) }
        }
        Picker("Show", selection: $subject) {
          Text("Artists").tag(RankingSubject.artist.rawValue)
          Text("Albums").tag(RankingSubject.album.rawValue)
          Text("Songs").tag(RankingSubject.song.rawValue)
        }
        if let copy, !years.isEmpty { Button("Copy", action: copy) }
        if let export, !years.isEmpty { Button("Export…", action: export) }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if years.isEmpty && failure == nil {
        ContentUnavailableView(
          "No Plays", systemImage: "calendar",
          description: Text("There are no plays with a time in the history that is shown."))
      } else {
        List {
          ForEach(years.reversed()) { year in
            Section {
              if year.items.isEmpty {
                Text("No plays").foregroundStyle(.secondary)
              }
              ForEach(Self.rows(of: year)) { row in
                HStack {
                  Text("\(row.rank)").monospacedDigit().foregroundStyle(.secondary)
                  VStack(alignment: .leading) {
                    Text(row.item.title)
                    if let detail = Self.detail(of: row.item) {
                      Text(detail).font(.caption).foregroundStyle(.secondary)
                    }
                  }
                  Spacer()
                  Text(row.item.plays.formatted()).monospacedDigit()
                }
              }
            } header: {
              header(of: year)
            }
          }
        }
      }
    }
  }

  /// The year, how many plays it has on the date, and the share of the year's plays that have no
  /// time, since some of those may have been on the date.
  private func header(of year: DatePlays) -> some View {
    HStack {
      Text(String(year.year)).font(.headline)
      Text("\(year.plays.formatted()) plays").foregroundStyle(.secondary)
      Spacer()
      if year.undatedShare >= 0.005 {
        let share = year.undatedShare.formatted(.percent.precision(.fractionLength(0)))
        let detail =
          "\(share) of this year's plays have no time, because Music does not say when they were played. They are not in the counts of this date or of any other."
        Text(share)
          .font(.caption)
          .foregroundStyle(.secondary)
          // The hover shows what the number is. VoiceOver reads the same text.
          .help(detail)
          .accessibilityLabel(detail)
      }
    }
  }

  /// The artist of an album, and the artist and album of a song.
  private static func detail(of item: DatePlay) -> String? {
    let parts = [item.artist, item.album].compactMap { $0 }
    return parts.isEmpty ? nil : parts.joined(separator: " — ")
  }
}

private let sample = [
  DatePlays(
    year: 2022, plays: 12,
    items: [
      DatePlay(id: 1, title: "Song", artist: "Artist", album: "Album", plays: 4),
      DatePlay(id: 2, title: "Other", artist: "Artist", album: "Album", plays: 2),
    ], undatedShare: 0.04),
  DatePlays(year: 2023, plays: 0, items: [], undatedShare: 0.08),
  DatePlays(
    year: 2024, plays: 9, items: [DatePlay(id: 3, title: "Third", plays: 9)], undatedShare: 0.01),
]

#Preview("Three years") {
  OnThisDateContent(
    date: OnThisDate(month: 12, day: 6, in: .gmt), years: sample, failure: nil, timeZone: .gmt,
    month: .constant(12), day: .constant(6), subject: .constant("artist"), copy: {}, export: {})
}

#Preview("No plays") {
  OnThisDateContent(
    date: OnThisDate(month: 12, day: 6, in: .gmt), years: [], failure: nil, timeZone: .gmt,
    month: .constant(12), day: .constant(6), subject: .constant("artist"), copy: nil, export: nil)
}

#Preview("Failed") {
  OnThisDateContent(
    date: OnThisDate(month: 12, day: 6, in: .gmt), years: [],
    failure: "The archive was left in the middle of an update.", timeZone: .gmt,
    month: .constant(12), day: .constant(6), subject: .constant("artist"), copy: nil, export: nil)
}
