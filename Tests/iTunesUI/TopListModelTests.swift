//
//  TopListModelTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

/// Records what it was asked for.
private final class RecordingReader: ArchiveReading, @unchecked Sendable {
  var years: [Int]
  var asked: [(RankingSubject, PlayPeriod, Int, RankingMeasure)] = []
  /// The released year of each question.
  var askedReleased: [Int?] = []
  var failure: (any Error)?

  init(years: [Int]) { self.years = years }

  func counts() async throws -> ArchiveCounts {
    ArchiveCounts(artists: 0, songs: 0, albums: 0, plays: 0)
  }
  func top(
    _ subject: RankingSubject, by measure: RankingMeasure, in period: PlayPeriod, released: Int?,
    limit: Int
  ) async throws -> [RankedItem] {
    if let failure { throw failure }
    asked.append((subject, period, limit, measure))
    askedReleased.append(released)
    return [RankedItem(id: 1, rank: 1, title: "Title", plays: 5)]
  }
  func playYears() async throws -> [Int] { years }
  func playsPerYear() async throws -> [YearPlays] {
    if let failure { throw failure }
    return [YearPlays(year: 2024, plays: 3, playTime: 3000)]
  }
}

struct TopListSelectionTests {
  @Test func storedValuesThatDoNotFitAreReplaced() {
    let selection = TopListSelection(subject: "podcast", year: -3, limit: 7)
    #expect(selection == TopListSelection(subject: .artist, year: 0, limit: 25))
  }

  @Test func aStoredMeasureThatIsNotOneIsPlays() {
    #expect(
      TopListSelection(subject: "song", measure: "minutes", year: 0, limit: 25).measure == .plays)
    #expect(
      TopListSelection(subject: "song", measure: "time", year: 0, limit: 25).measure == .time)
  }

  @Test func theSongsOfTheYearNeedAYearAndARankingOfTheArchive() {
    #expect(
      TopListSelection(subject: .song, year: 2026, sameYear: true, limit: 25).released == 2026)
    #expect(TopListSelection(subject: .song, year: 0, sameYear: true, limit: 25).released == nil)
    #expect(TopListSelection(subject: .song, year: 2026, limit: 25).released == nil)
    let through = TopListSelection(
      subject: .album, measure: .through, year: 2026, sameYear: true, limit: 25)
    #expect(through.released == nil && !through.offersSameYear)
    // A year with no plays is all time, which leaves out the songs of the year.
    let restored = TopListSelection(subject: .song, year: 1999, sameYear: true, limit: 25)
    #expect(restored.valid(in: [2026]).released == nil)
  }

  @Test func theTitleSaysOnlyTheSongsOfTheYearCount() {
    let english = Locale(identifier: "en_US")
    #expect(
      TopListSelection(subject: .album, year: 2026, sameYear: true, limit: 25).title(
        locale: english) == "Top 25 albums of 2026, only songs from that year")
    #expect(
      TopListSelection(subject: .song, measure: .time, year: 2025, sameYear: true, limit: 10)
        .title(locale: english) == "Top 10 songs by play time of 2025, only songs from that year")
    #expect(
      TopListSelection(subject: .artist, year: 0, sameYear: true, limit: 10).title(
        locale: english) == "Top 10 artists of all time")
  }

  @Test func onlyAlbumsAreRankedByThrough() {
    #expect(
      TopListSelection(subject: "album", measure: "through", year: 0, limit: 25).measure == .through
    )
    #expect(
      TopListSelection(subject: "song", measure: "through", year: 0, limit: 25).measure == .plays)
    #expect(
      TopListSelection(subject: .artist, measure: .through, year: 0, limit: 25).measure == .plays)
  }

  @Test func theTitleNamesTheAlbumsPlayedThrough() {
    let english = Locale(identifier: "en_US")
    #expect(
      TopListSelection(subject: .album, measure: .through, year: 0, limit: 10).title(
        locale: english) == "Top 10 albums played through of all time")
    #expect(
      TopListSelection(subject: .album, measure: .through, year: 2026, limit: 25).title(
        locale: english) == "Top 25 albums played through of 2026")
  }

  @Test func storedValuesThatFitAreKept() {
    let selection = TopListSelection(subject: "song", year: 2024, limit: 50)
    #expect(selection == TopListSelection(subject: .song, year: 2024, limit: 50))
    #expect(selection.period == .year(2024))
  }

  @Test func aYearWithNoPlaysBecomesAllTime() {
    let selection = TopListSelection(subject: .song, year: 1999, limit: 25)
    #expect(selection.valid(in: [2023, 2024]).year == 0)
    #expect(selection.valid(in: [1999, 2024]).year == 1999)
  }

  @Test func theYearPickerAlwaysHasATagForItsSelection() {
    // Before the years are read, a stored year is the only one there is.
    #expect(TopListSelection.yearOptions([], including: 2024) == [2024])
    #expect(TopListSelection.yearOptions([], including: 0).isEmpty)
    #expect(TopListSelection.yearOptions([2023, 2024], including: 2024) == [2024, 2023])
    #expect(TopListSelection.yearOptions([2022, 2024], including: 2023) == [2024, 2023, 2022])
    #expect(TopListSelection.yearOptions([2023], including: 0) == [2023])
  }
}

@MainActor
struct TopListModelTests {
  @Test func loadsTheItemsAndTheYears() async {
    let reader = RecordingReader(years: [2023, 2024])
    let model = TopListModel(reader: reader, history: ListeningHistoryStore(reader: reader))
    let valid = await model.load(
      TopListSelection(subject: .album, year: 2024, limit: 10), policy: .all(timeZone: .gmt),
      counts: nil)
    #expect(valid.year == 2024)
    #expect(model.years == [2023, 2024])
    #expect(model.items.count == 1)
    #expect(reader.asked.count == 1)
    #expect(
      reader.asked[0].0 == .album && reader.asked[0].1 == .year(2024) && reader.asked[0].2 == 10)
    #expect(reader.asked[0].3 == .plays)
  }

  @Test func theSongsOfTheYearAreAskedForOnlyWithAYear() async {
    let reader = RecordingReader(years: [2025, 2026])
    let model = TopListModel(reader: reader, history: ListeningHistoryStore(reader: reader))
    await model.load(
      TopListSelection(subject: .album, year: 2026, sameYear: true, limit: 25),
      policy: .all(timeZone: .gmt), counts: nil)
    await model.load(
      TopListSelection(subject: .album, year: 0, sameYear: true, limit: 25),
      policy: .all(timeZone: .gmt), counts: nil)
    await model.load(
      TopListSelection(subject: .album, year: 2026, limit: 25), policy: .all(timeZone: .gmt),
      counts: nil)
    #expect(reader.askedReleased == [2026, nil, nil])
  }

  @Test func theMeasureIsAskedFor() async {
    let reader = RecordingReader(years: [])
    let model = TopListModel(reader: reader, history: ListeningHistoryStore(reader: reader))
    await model.load(
      TopListSelection(subject: .song, measure: .time, year: 0, limit: 25),
      policy: .all(timeZone: .gmt), counts: nil)
    #expect(reader.asked[0].3 == .playTime)
  }

  @Test func aRestoredYearWithNoPlaysIsAskedForAsAllTime() async {
    let reader = RecordingReader(years: [2024])
    let model = TopListModel(reader: reader, history: ListeningHistoryStore(reader: reader))
    let valid = await model.load(
      TopListSelection(subject: .song, year: 1999, limit: 25), policy: .all(timeZone: .gmt),
      counts: nil)
    #expect(valid.year == 0)
    #expect(reader.asked[0].1 == .allTime)
  }

  @Test func aFailureIsShownAndKeepsNoItems() async {
    let reader = RecordingReader(years: [])
    reader.failure = ArchiveReadError.interruptedUpdate(path: "/tmp/none.db")
    let model = TopListModel(reader: reader, history: ListeningHistoryStore(reader: reader))
    await model.load(
      TopListSelection(subject: .artist, year: 0, limit: 25), policy: .all(timeZone: .gmt),
      counts: nil)
    #expect(model.failure?.contains("middle of an update") == true)
    #expect(model.items.isEmpty)
  }
}

@MainActor
struct PlaysPerYearModelTests {
  @Test func loadsTheYears() async {
    let model = PlaysPerYearModel(reader: RecordingReader(years: [2024]))
    await model.load()
    #expect(model.years == [YearPlays(year: 2024, plays: 3, playTime: 3000)])
    #expect(model.failure == nil)
  }

  @Test func aFailureIsShownAndTheNextLoadClearsIt() async {
    let reader = RecordingReader(years: [])
    reader.failure = ArchiveReadError.interruptedUpdate(path: "/tmp/none.db")
    let model = PlaysPerYearModel(reader: reader)
    await model.load()
    #expect(model.failure?.contains("middle of an update") == true)
    #expect(model.years.isEmpty)

    reader.failure = nil
    await model.load()
    #expect(model.failure == nil)
    #expect(model.years.count == 1)
  }
}

/// January 2, 2022.
private let firstDay = Date(timeIntervalSince1970: 1_641_081_600)

/// The albums played through, which the listening history gives.
@MainActor
struct TopListPlayedThroughTests {
  private let policy = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  /// Daily snapshots through March 2022, and an album of 6 tracks played in order each morning and
  /// evening for 60 days.
  private func history() -> ListeningHistory {
    let snapshots = (-1..<89).map { firstDay.addingTimeInterval(Double($0) * 86_400) }
    var builder = ListeningHistory.Builder(
      policy: policy,
      songs: (1...6).map {
        ListeningHistory.Song(
          id: "\($0)", name: "S\($0)", duration: 200_000, artist: 0, album: 0, disc: 1, track: $0)
      },
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false, trackCount: 6)],
      artists: ["Artist"], snapshotDates: snapshots)
    for day in 0..<60 {
      for hour in [9, 21] {
        for song in 0..<6 {
          // Gaps of 3 to 33 seconds inside a session.
          let offset = Double(song) * 200 + Double(song * (3 + (day + song) % 31))
          builder.append(
            date: firstDay.addingTimeInterval(
              Double(day) * 86_400 + Double(hour) * 3_600 + Double(day % 7) * 300 + offset),
            song: song, plays: 1, snapshot: snapshots.count - 1)
        }
      }
    }
    return builder.finish()
  }

  private func model(years: [Int]) async -> (TopListModel, StubReader) {
    let reader = StubReader()
    await reader.set(history(), for: policy)
    await reader.setYears(years)
    return (TopListModel(reader: reader, history: ListeningHistoryStore(reader: reader)), reader)
  }

  @Test func theAlbumsPlayedThroughComeFromTheHistory() async throws {
    let (model, reader) = await model(years: [2022])
    let selection = TopListSelection(subject: .album, measure: .through, year: 0, limit: 10)
    await model.load(selection, policy: policy, counts: nil, now: now)
    #expect(model.failure == nil)
    #expect(model.items.map(\.title) == ["A"])
    #expect(model.items.first?.plays == 120 && model.items.first?.artist == "Artist")
    guard case .days(let days) = try #require(model.playedThroughDays) else {
      Issue.record("The days are not shown.")
      return
    }
    #expect(days.start >= firstDay.addingTimeInterval(-86_400))
    #expect(await reader.asked == [policy])
  }

  @Test func aYearWithNoPlaysWithTimesSaysSo() async {
    let (model, _) = await model(years: [2021, 2022])
    let selection = TopListSelection(subject: .album, measure: .through, year: 2021, limit: 10)
    let valid = await model.load(selection, policy: policy, counts: nil, now: now)
    #expect(valid.year == 2021)
    #expect(model.items.isEmpty)
    #expect(model.playedThroughDays == .noneIn(year: 2021))
  }

  @Test func theOtherMeasuresShowNoDays() async {
    let (model, _) = await model(years: [2022])
    await model.load(
      TopListSelection(subject: .album, measure: .through, year: 0, limit: 10), policy: policy,
      counts: nil, now: now)
    await model.load(
      TopListSelection(subject: .album, year: 0, limit: 10), policy: policy, counts: nil, now: now)
    #expect(model.playedThroughDays == nil)
  }

  @Test func theDaysSayWhatTheListCovers() {
    let english = Locale(identifier: "en_US")
    let days = DateInterval(start: firstDay, duration: 3 * 86_400)
    #expect(
      PlayedThroughDays.days(days).text(timeZone: .gmt, locale: english)
        == "Albums played through in order, from the plays with times, Jan 2\u{2009}–\u{2009}4, 2022."
    )
    #expect(
      PlayedThroughDays.noneIn(year: 2015).text(timeZone: .gmt, locale: english)
        == "No plays of 2015 have times, so the order they were played in is not known.")
    #expect(
      PlayedThroughDays.noSessions.text(timeZone: .gmt, locale: english)
        == "Too few plays have times to know the order they were played in.")
  }
}
