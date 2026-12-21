//
//  NewOrOldTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

/// New music or old favorites (RFC 0008, Step 7): its model, its words and its Markdown.
@MainActor
struct NewOrOldTests {
  private let policy = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let english = Locale(identifier: "en_US")
  private let songs = (0..<2).map {
    ListeningHistory.Song(id: String($0), name: "S", duration: 1000, artist: 0, album: 0)
  }
  private let albums = [ListeningHistory.Album(name: "A", owner: 0, compilation: false)]

  private func plays(_ rows: [(String, Int, Int)]) throws -> ListeningHistory {
    var builder = ListeningHistory.Builder(
      policy: policy, songs: songs, albums: albums, artists: ["X"], snapshotDates: [nil])
    for (date, song, count) in rows {
      builder.append(date: try #require(date.iso8601Date), song: song, plays: count, snapshot: 0)
    }
    return builder.finish()
  }

  private func additions(_ rows: [(String, Int)]) throws -> ListeningHistory {
    var builder = ListeningHistory.Builder(
      additionsIn: .gmt, songs: songs, albums: albums, artists: ["X"])
    for (date, song) in rows {
      builder.appendAddition(date: try #require(date.iso8601Date), song: song)
    }
    return builder.finish()
  }

  // MARK: The model

  @Test func showsThePlaysOfEachYearByWhenTheirSongsWereAdded() async throws {
    let reader = StubReader()
    await reader.set(
      try plays([("2024-02-01T00:00:00Z", 0, 3), ("2025-02-01T00:00:00Z", 1, 1)]), for: policy)
    await reader.setAdditions(
      try additions([("2020-01-01T00:00:00Z", 0), ("2025-01-01T00:00:00Z", 1)]))
    let model = NewOrOldModel(store: ListeningHistoryStore(reader: reader))
    let now = try #require("2025-06-01T00:00:00Z".iso8601Date)
    await model.load(policy: policy, counts: nil, now: now)
    #expect(
      model.years == [
        YearPlaysByAdded(year: 2024, addedThatYear: 0, addedYearBefore: 0, addedEarlier: 1),
        YearPlaysByAdded(year: 2025, addedThatYear: 1, addedYearBefore: 0, addedEarlier: 0),
      ])
    #expect(model.undated == 2 && model.partialYear == 2025 && model.failure == nil)
    #expect(await reader.asked == [policy])
    #expect(await reader.askedAdditions == [.gmt])
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = NewOrOldModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil)
    #expect(model.failure != nil && model.years.isEmpty)
  }

  // MARK: The words

  private let years = [
    YearPlaysByAdded(year: 2024, addedThatYear: 30, addedYearBefore: 20, addedEarlier: 50),
    YearPlaysByAdded(year: 2025, addedThatYear: 0, addedYearBefore: 0, addedEarlier: 0),
  ]

  @Test func theHeadlineIsOfTheNewestYearThatHasPlays() {
    #expect(
      NewOrOldWording.headline(years, partialYear: nil, locale: english)
        == "In 2024, 30% of your plays were of music added that year.")
    #expect(
      NewOrOldWording.headline(Array(years.prefix(1)), partialYear: 2024, locale: english)
        == "So far in 2024, 30% of your plays are of music added this year.")
    #expect(NewOrOldWording.headline(Array(years.suffix(1)), partialYear: nil) == nil)
  }

  @Test func aYearSaysItsShares() throws {
    #expect(
      NewOrOldWording.details(of: years[0], locale: english)
        == "30% added that year, 20% the year before, 50% earlier")
    #expect(NewOrOldWording.details(of: years[1], locale: english) == nil)
    let tooltip = try #require(NewOrOldWording.tooltip(for: "2024", in: years, locale: english))
    #expect(
      tooltip.lines == [
        "100 plays", "30% added that year", "20% added the year before", "50% added earlier",
      ])
    #expect(
      NewOrOldWording.value(of: .yearBefore, in: years[0], locale: english)
        == "20 plays of songs added the year before")
  }

  @Test func theNotesSayWhatIsLeftOut() {
    let notes = NewOrOldWording.notes(undated: 1_204, noDateAdded: 1, locale: english)
    #expect(notes[0] == "Left out: 1,204 plays with no time.")
    #expect(
      notes[1]
        == "When a song is played more than once between two snapshots, Music keeps the time of only the last play."
    )
    #expect(notes[2] == "Left out: 1 play of songs with no date added.")
    #expect(NewOrOldWording.notes(undated: 0, noDateAdded: 0, locale: english).count == 2)
  }

  @Test func theMarkdownHasTheYearsNewestFirst() {
    let markdown = NewOrOldMarkdown(locale: english).format(
      NewOrOldMarkdown.Input(years: years, undated: 0, partialYear: nil))
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# New music or old favorites")
    #expect(lines[2] == "In 2024, 30% of your plays were of music added that year.")
    #expect(lines[4].hasPrefix("| Year | Plays | Added That Year | The Year Before | Earlier"))
    #expect(lines[6].hasPrefix("| 2025 | 0 | – | – | –"))
    #expect(lines[7].hasPrefix("| 2024 | 100 | 30% | 20% | 50%"))
  }
}
