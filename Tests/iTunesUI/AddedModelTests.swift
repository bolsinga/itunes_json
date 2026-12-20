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
      AddedWording.soFar(AdditionsSoFar(year: 2026, songs: 1, lastYearSongs: 210))
        == "1 song so far this year; 210 by this date last year")
    let tooltip = try #require(AddedWording.tooltip(for: "2019", in: [year], locale: english))
    #expect(tooltip.lines.first == "1,204 songs added")
    #expect(AddedWording.tooltip(for: "2020", in: [year]) == nil)
    #expect(ListeningWording(measure: .additions).unit == "Songs")
    #expect(ListeningWording(measure: .plays).count(1) == "1 play")
  }

  @Test func theMarkdownHasTheYearsNewestFirst() {
    let markdown = AddedMarkdown(locale: english).format(
      AddedMarkdown.Input(
        years: [
          YearAdditions(year: 2003, songs: 10, albums: 2, newArtists: 1, duration: 3_600_000),
          YearAdditions(year: 2004, songs: 5, albums: 1, newArtists: 0, duration: 0),
        ], soFar: AdditionsSoFar(year: 2004, songs: 5, lastYearSongs: 7)))
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# Songs added each year")
    #expect(lines[2] == "5 songs so far this year; 7 by this date last year")
    #expect(lines[6] == "| 2004 | 5 | 1 | 0 | 0 hours |")
    #expect(lines[7] == "| 2003 | 10 | 2 | 1 | 1 hour |")
    #expect(!markdown.localizedCaseInsensitiveContains("play"))
  }
}
