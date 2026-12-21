//
//  AddedOnThisDateTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

/// On This Date of the Added report (RFC 0008, Step 7): its model, its words and its Markdown.
@MainActor
struct AddedOnThisDateTests {
  private let policy = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let english = Locale(identifier: "en_US")

  private func additions(_ dates: [String]) throws -> ListeningHistory {
    var builder = ListeningHistory.Builder(
      additionsIn: .gmt,
      songs: [ListeningHistory.Song(id: "1", name: "S", duration: 1000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)], artists: ["X"])
    for date in dates {
      builder.appendAddition(date: try #require(date.iso8601Date), song: 0)
    }
    return builder.finish()
  }

  private let years = [
    DateAdditions(
      year: 2003, songs: 412, albumCount: 31,
      albums: [AddedAlbum(id: 0, title: "Blue", artist: "Joni Mitchell", songs: 10)], bulk: true),
    DateAdditions(
      year: 2009, songs: 24, albumCount: 2,
      albums: [
        AddedAlbum(id: 1, title: "Kind of Blue", artist: "Miles Davis", songs: 14),
        AddedAlbum(id: 2, title: "Hits", songs: 10),
      ]),
  ]

  private var date: OnThisDate { OnThisDate(month: 12, day: 20, in: .gmt) }

  // MARK: The model

  @Test func showsTheYearsThatAddedSongsOnTheDate() async throws {
    let reader = StubReader()
    await reader.setAdditions(
      try additions(["2003-12-20T10:00:00Z", "2003-12-20T11:00:00Z", "2005-12-20T00:00:00Z"]))
    let model = AddedOnThisDateModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil, month: 12, day: 20)
    #expect(model.years.map(\.year) == [2003, 2005])
    #expect(model.years.map(\.songs) == [2, 1])
    #expect(model.anyAdded && model.failure == nil)
    // Another date reads the same history.
    await model.load(policy: policy, counts: nil, month: 1, day: 1)
    #expect(model.years.isEmpty && model.anyAdded)
    #expect(await reader.askedAdditions == [.gmt])
  }

  @Test func anArchiveWithNoSongsAddedSaysSo() async throws {
    let reader = StubReader()
    await reader.setAdditions(try additions([]))
    let model = AddedOnThisDateModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil, month: 12, day: 20)
    #expect(model.years.isEmpty && !model.anyAdded && model.failure == nil)
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = AddedOnThisDateModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil, month: 12, day: 20)
    #expect(model.failure != nil && model.years.isEmpty)
  }

  // MARK: The words

  @Test func theWordsSayTheDateAndEachYear() {
    #expect(AddedOnThisDateWording.title(date, locale: english) == "Added on December 20")
    #expect(
      AddedOnThisDateWording.heading(of: years[1], locale: english) == "2009: 2 albums, 24 songs")
    #expect(
      AddedOnThisDateWording.heading(of: years[0], locale: english) == "2003: 31 albums, 412 songs")
    #expect(
      AddedOnThisDateWording.shown(of: years[0], locale: english) == "Showing 1 of 31 albums")
    #expect(AddedOnThisDateWording.shown(of: years[1], locale: english) == nil)
    #expect(AddedOnThisDateWording.nothingAdded(locale: english) == "Nothing added on this date.")
  }

  // MARK: The Markdown

  @Test func theMarkdownHasTheYearsNewestFirst() {
    let markdown = AddedOnThisDateMarkdown(date: date, locale: english).format(years)
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# Added on December 20")
    #expect(lines[2] == "## 2009: 2 albums, 24 songs")
    #expect(lines[4].hasPrefix("| Album"))
    #expect(lines[6].hasPrefix("| Kind of Blue (Miles Davis) | 14"))
    #expect(lines[7].hasPrefix("| Hits | 10"))
    #expect(lines[9] == "## 2003: 31 albums, 412 songs")
    #expect(lines[11] == "*Added in bulk*")
    #expect(lines.contains("*Showing 1 of 31 albums*"))
    #expect(lines.last?.hasPrefix("- ") == true)
  }

  @Test func theMarkdownOfADateWithNothingAddedSaysSo() {
    let markdown = AddedOnThisDateMarkdown(date: date, locale: english).format([])
    #expect(markdown == "# Added on December 20\n\nNothing added on this date.")
  }
}
