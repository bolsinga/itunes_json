//
//  AddedModelTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

/// The Added report (RFC 0008, Step 7): the store's place for the songs added, the model, and its
/// words.
@MainActor
struct AddedModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2020)
  private let now = Date(timeIntervalSince1970: 1_800_000_000)
  private let counts = ArchiveCounts(artists: 1, songs: 1, albums: 1, plays: 1)

  private func additions(_ dates: [String]) throws -> ListeningHistory {
    var builder = ListeningHistory.Builder(
      additionsIn: .gmt,
      songs: [ListeningHistory.Song(id: "1", name: "S", duration: 3_600_000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)], artists: ["X"])
    for date in dates {
      builder.appendAddition(date: try #require(date.iso8601Date), song: 0)
    }
    return builder.finish()
  }

  // MARK: The store

  @Test func theSongsAddedAreReadOnceWhileCallersWait() async throws {
    let reader = StubReader()
    let gate = Gate()
    await reader.holdAdditions(at: gate)
    let store = ListeningHistoryStore(reader: reader)
    let one = Task { try await store.history(.additions, policy: first, counts: nil) }
    let other = Task { try await store.history(.additions, policy: first, counts: nil) }
    await gate.waitForArrival()
    await gate.open()
    #expect(try await one.value.measure == .additions)
    #expect(try await other.value.measure == .additions)
    #expect(await reader.askedAdditions == [.gmt])
    #expect(await reader.asked.isEmpty)
  }

  @Test func theSongsAddedAreNotThePlaysOfTheEstimate() async throws {
    // The estimate reads the plays of all of the history, whose policy is the same as the one of
    // the songs added.
    let reader = StubReader()
    let store = ListeningHistoryStore(reader: reader)
    let all = ListeningPolicy.all(timeZone: .gmt)
    let plays = try await store.history(policy: all, counts: nil)
    let added = try await store.history(.additions, policy: all, counts: nil)
    #expect(plays.measure == .plays && added.measure == .additions)
    #expect(await reader.asked == [all])
    #expect(await reader.askedAdditions == [.gmt])
  }

  @Test func theStartOfThePolicyIsNotUsedForTheSongsAdded() async throws {
    let reader = StubReader()
    let store = ListeningHistoryStore(reader: reader)
    _ = try await store.history(.additions, policy: first, counts: nil)
    _ = try await store.history(.additions, policy: second, counts: nil)
    #expect(await reader.askedAdditions == [.gmt])
    // Another archive is read again.
    _ = try await store.history(.additions, policy: second, counts: counts)
    #expect(await reader.askedAdditions == [.gmt, .gmt])
  }

  @Test func theSongsAddedDoNotPushOutTheHistoriesOfPlays() async throws {
    let reader = StubReader()
    let store = ListeningHistoryStore(reader: reader)
    _ = try await store.history(policy: first, counts: nil)
    _ = try await store.history(policy: second, counts: nil)
    _ = try await store.history(.additions, policy: first, counts: nil)
    _ = try await store.history(policy: first, counts: nil)
    _ = try await store.history(policy: second, counts: nil)
    _ = try await store.history(.additions, policy: first, counts: nil)
    #expect(await reader.asked == [first, second])
    #expect(await reader.askedAdditions == [.gmt])
  }

  // MARK: The model

  @Test func showsTheSongsAddedEachYear() async throws {
    let reader = StubReader()
    await reader.setAdditions(
      try additions(["2020-01-01T00:00:00Z", "2020-05-01T00:00:00Z", "2022-01-01T00:00:00Z"]))
    let model = AddedModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    #expect(model.years.map(\.year) == [2020, 2021, 2022])
    #expect(model.years.map(\.songs) == [2, 0, 1])
    #expect(model.measure == .additions && model.failure == nil)
    // `now` is in 2027, which has none so far, and neither had 2026.
    #expect(model.soFar == AdditionsSoFar(year: 2027, songs: 0, lastYearSongs: 0))
  }

  @Test func theSongsNoLongerInTheLibraryAreCountedAndSaid() async throws {
    var builder = ListeningHistory.Builder(
      additionsIn: .gmt,
      songs: [
        ListeningHistory.Song(id: "1", name: "S", duration: 1, artist: 0, album: 0),
        ListeningHistory.Song(id: "2", name: "T", duration: 1, artist: 0, album: 0, gone: true),
      ],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)], artists: ["X"])
    builder.appendAddition(date: try #require("2020-01-01T00:00:00Z".iso8601Date), song: 0)
    builder.appendAddition(date: try #require("2020-02-01T00:00:00Z".iso8601Date), song: 1)
    let reader = StubReader()
    await reader.setAdditions(builder.finish())
    let model = AddedModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    #expect(model.years.map(\.songs) == [2] && model.gone == 1)
    #expect(
      AddedWording.notes(gone: 312, locale: english)[1]
        == "Counted: 312 songs no longer in the library.")
    #expect(AddedWording.notes(locale: english).count == 2)
    let markdown = AddedMarkdown(locale: english).format(
      AddedMarkdown.Input(years: model.years, soFar: nil, gone: model.gone))
    #expect(markdown.contains("- Counted: 1 song no longer in the library."))
  }

  @Test func theSongsNoLongerInTheLibraryCanBeLeftOut() async throws {
    var builder = ListeningHistory.Builder(
      additionsIn: .gmt,
      songs: [
        ListeningHistory.Song(id: "1", name: "S", duration: 1, artist: 0, album: 0),
        ListeningHistory.Song(id: "2", name: "T", duration: 1, artist: 0, album: 0, gone: true),
      ],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)], artists: ["X"])
    builder.appendAddition(date: try #require("2020-01-01T00:00:00Z".iso8601Date), song: 0)
    builder.appendAddition(date: try #require("2021-02-01T00:00:00Z".iso8601Date), song: 1)
    let reader = StubReader()
    await reader.setAdditions(builder.finish())
    let store = ListeningHistoryStore(reader: reader)
    let model = AddedModel(store: store)
    await model.load(policy: first, counts: nil, inLibrary: true, now: now)
    #expect(model.years.map(\.year) == [2020] && model.years.map(\.songs) == [1])
    #expect(model.gone == 1 && model.inLibrary)
    #expect(
      AddedWording.notes(gone: 312, inLibrary: true, locale: english)[1]
        == "Left out: 312 songs no longer in the library.")
    let markdown = AddedMarkdown(locale: english).format(
      AddedMarkdown.Input(
        years: model.years, soFar: nil, gone: model.gone, inLibrary: model.inLibrary))
    #expect(markdown.contains("- Left out: 1 song no longer in the library."))

    // Counting them again needs no read, and the other views leave them out too.
    await model.load(policy: first, counts: nil, now: now)
    #expect(model.years.map(\.songs) == [1, 1] && !model.inLibrary)
    let months = AddedMonthsModel(store: store)
    await months.load(policy: first, counts: nil, inLibrary: true, year: 2021, now: now)
    #expect(months.years == [2020])
    #expect(await reader.askedAdditions == [.gmt])
  }

  @Test func aLoadThatIsNotTheLastDoesNotShowItsResult() async throws {
    let reader = StubReader()
    await reader.setAdditions(try additions(["2010-01-01T00:00:00Z"]))
    let gate = Gate()
    await reader.holdAdditions(at: gate)
    let model = AddedModel(store: ListeningHistoryStore(reader: reader))
    let stale = Task { await model.load(policy: first, counts: nil, now: now) }
    await gate.waitForArrival()
    // Nothing is shown while it is read.
    #expect(model.years.isEmpty && model.measure == nil)
    // The archive changes, and its read is not held.
    await reader.setAdditions(try additions(["2021-01-01T00:00:00Z"]))
    await model.load(policy: first, counts: counts, now: now)
    #expect(model.years.map(\.year) == [2021])
    await gate.open()
    await stale.value
    #expect(model.years.map(\.year) == [2021])
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = AddedModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    #expect(model.failure != nil && model.years.isEmpty)
  }

  // MARK: The words

  private let english = Locale(identifier: "en_US")

  @Test func theWordsCountSongsAndNeverPlays() throws {
    let year = YearAdditions(
      year: 2019, songs: 1_204, albums: 96, newArtists: 1, duration: 3_600_000 * 76)
    let summary = AddedWording.summary(of: year, locale: english)
    #expect(summary == "1,204 songs, 96 albums, 1 new artist, 3 days, 4 hours of music")
    #expect(
      AddedWording.soFar(AdditionsSoFar(year: 2026, songs: 1, lastYearSongs: 210), locale: english)
        == "1 song so far this year; 210 by this date last year")
    let tooltip = try #require(AddedWording.tooltip(for: "2019", in: [year], locale: english))
    #expect(tooltip.lines.first == "1,204 songs added")
    #expect(AddedWording.tooltip(for: "2020", in: [year], locale: english) == nil)
    #expect(ListeningWording(measure: .additions, locale: english).unit == "Songs")
    #expect(ListeningWording(measure: .plays, locale: english).count(1) == "1 play")
  }

  @Test func theMarkdownHasTheYearsNewestFirst() {
    let markdown = AddedMarkdown(locale: english).format(
      AddedMarkdown.Input(
        years: [
          YearAdditions(
            year: 2003, songs: 210, albums: 2, newArtists: 1, duration: 3_600_000,
            bulkSongs: 200, bulkDays: 1),
          YearAdditions(year: 2004, songs: 5, albums: 1, newArtists: 0, duration: 0),
        ], soFar: AdditionsSoFar(year: 2004, songs: 5, lastYearSongs: 7)))
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# Songs added each year")
    #expect(lines[2] == "5 songs so far this year; 7 by this date last year")
    #expect(lines[6] == "| 2004 | 5 | 0 | 1 | 0 | 0 hours |")
    #expect(lines[7] == "| 2003 | 210 | 200 | 2 | 1 | 1 hour |")
    #expect(
      lines[9] == "- Added in bulk (100+ songs in a day, and at least 2% of the library then)")
    #expect(!markdown.localizedCaseInsensitiveContains("play"))
  }

  // MARK: Bulk days

  private func year(_ year: Int, songs: Int, bulk: Int = 0, days: Int = 0) -> YearAdditions {
    YearAdditions(
      year: year, songs: songs, albums: 0, newArtists: 0, duration: 0, bulkSongs: bulk,
      bulkDays: days)
  }

  @Test func aYearThatTheBulkDaysMakeTowerOverTheOthersIsCut() throws {
    let years = [
      year(2003, songs: 4_000, bulk: 4_000, days: 2), year(2004, songs: 2_700, bulk: 2_000),
      year(2005, songs: 1_000), year(2006, songs: 1_400, bulk: 300, days: 1),
    ]
    let scale = try #require(AddedScale(years))
    // The scale is set by the most songs not added in bulk: 1,100 in 2006.
    #expect(scale.songs == 1_100)
    // 2006 is less than 1.5 times that, so it is drawn as it is.
    #expect(scale.cut == [2003, 2004])
    #expect(scale.height(of: years[0]) == 1_100 * AddedScale.cutHeight)
    #expect(scale.height(of: years[3]) == 1_400)
    #expect(scale.axisTop > scale.height(of: years[0]))
  }

  @Test func noYearIsCutWhenNoneTowers() {
    #expect(
      AddedScale([year(2010, songs: 900, bulk: 300, days: 1), year(2011, songs: 700)]) == nil)
    // Nothing that is not in bulk leaves nothing to scale by.
    #expect(AddedScale([year(2003, songs: 4_000, bulk: 4_000, days: 1)]) == nil)
    #expect(AddedScale([YearAdditions]()) == nil)
  }

  @Test func theBulkWordsSayHowManyAndOnHowManyDays() throws {
    #expect(AddedWording.bulk(of: year(2004, songs: 10), locale: english) == nil)
    #expect(
      AddedWording.bulk(of: year(2004, songs: 2_731, bulk: 2_034, days: 12), locale: english)
        == "2,034 added in bulk, on 12 days")
    #expect(
      AddedWording.bulk(of: year(2005, songs: 721, bulk: 149, days: 1), locale: english)
        == "149 added in bulk, on 1 day")
    let cut = [
      year(2003, songs: 4_129, bulk: 4_129, days: 2),
      year(2004, songs: 2_731, bulk: 2_034, days: 12),
    ]
    let note = try #require(AddedWording.cutNote(cut, first: 2003, locale: english))
    #expect(
      note.hasPrefix(
        "In 2003 and 2004, 6,163 songs were added in bulk, probably when the library was first set up."
      ))
    #expect(note.contains("their bars are cut"))
    let later = try #require(AddedWording.cutNote([cut[1]], first: 2003, locale: english))
    #expect(!later.contains("first set up") && later.contains("its bar is cut"))
    #expect(AddedWording.cutNote([], first: 2003, locale: english) == nil)
    let tooltip = try #require(AddedWording.tooltip(for: "2004", in: cut, locale: english))
    #expect(tooltip.lines.last == "2,034 added in bulk, on 12 days")
  }
}
