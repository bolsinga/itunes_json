//
//  AddedMonthsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

/// The months of the Added report (RFC 0008, Step 7): its model, its words and its Markdown.
@MainActor
struct AddedMonthsTests {
  private let policy = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let now = Date(timeIntervalSince1970: 1_800_000_000)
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

  /// 2003 in UTC: 3,900 songs in January, 3,700 of them in bulk, the first month of the library,
  /// then 120 in February, and 60 in each other month.
  private func months(partialMonth: Int? = nil) -> AddedMonths {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return AddedMonths(
      year: 2003,
      months: (1...12).map { month in
        let songs = month == 1 ? 3_900 : (month == 2 ? 120 : 60)
        return MonthAdditions(
          month: month,
          start: calendar.date(from: DateComponents(year: 2003, month: month)) ?? .now,
          songs: songs, albums: songs / 10, newArtists: 2, duration: 3_600_000,
          bulkSongs: month == 1 ? 3_700 : 0, bulkDays: month == 1 ? 1 : 0)
      }, partialMonth: partialMonth, firstMonth: 1)
  }

  // MARK: The model

  @Test func showsTheMonthsOfTheYearAskedFor() async throws {
    let reader = StubReader()
    await reader.setAdditions(
      try additions(["2020-01-01T10:00:00Z", "2020-03-01T11:00:00Z", "2022-03-01T00:00:00Z"]))
    let model = AddedMonthsModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil, year: 2020, now: now)
    #expect(model.years == [2020, 2022])
    #expect(model.months?.year == 2020)
    #expect(model.months?.months.prefix(3).map(\.songs) == [1, 0, 1])
    #expect(model.failure == nil)
    // A year with none, such as 0 for the newest, shows the newest.
    await model.load(policy: policy, counts: nil, year: 0, now: now)
    #expect(model.months?.year == 2022)
    #expect(await reader.askedAdditions == [.gmt])
  }

  @Test func anArchiveWithNoSongsAddedHasNoMonths() async throws {
    let reader = StubReader()
    await reader.setAdditions(try additions([]))
    let model = AddedMonthsModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil, year: 0, now: now)
    #expect(model.months == nil && model.years.isEmpty && model.failure == nil)
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = AddedMonthsModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: policy, counts: nil, year: 0, now: now)
    #expect(model.failure != nil && model.months == nil)
  }

  // MARK: The scale

  @Test func aBulkMonthIsCut() throws {
    let scale = try #require(AddedScale(months().months))
    #expect(scale.cut == [1] && scale.songs == 200)
    #expect(months().cutMonths.map(\.month) == [1])
  }

  // MARK: The words

  @Test func theWordsSayTheYearAndItsMonths() throws {
    let year = months()
    #expect(year.title(locale: english) == "Songs added by month, 2003")
    #expect(year.headline(locale: english) == "4,620 songs added in 2003")
    #expect(
      months(partialMonth: 2).headline(locale: english) == "4,620 songs added so far in 2003")
    #expect(AddedMonths.narrowName(of: "March", locale: english) == "M")
    let tooltip = try #require(year.tooltip(for: "January", timeZone: .gmt, locale: english))
    #expect(tooltip.title == "January 2003")
    #expect(
      tooltip.lines == [
        "3,900 songs added", "390 albums", "2 new artists", "1 hour of music",
        "3,700 added in bulk, on 1 day",
      ])
    let partial = try #require(
      months(partialMonth: 2).tooltip(for: "February", timeZone: .gmt, locale: english))
    #expect(partial.lines.first == "120 songs added so far")
    // A month that has not happened has no tooltip.
    #expect(months(partialMonth: 2).tooltip(for: "March", timeZone: .gmt, locale: english) == nil)
  }

  @Test func theNotesSayWhatIsCutAndWhatIsNotOver() {
    let notes = months(partialMonth: 2).notes(timeZone: .gmt, locale: english)
    #expect(
      notes[0]
        == "In January, 3,700 songs were added in bulk, probably when the library was first set up. The scale leaves them out so the other months can be read, and its bar is cut with the real number on top."
    )
    #expect(notes[1] == "February 2003 is not over.")
    #expect(
      notes.last == "Albums and new artists are those whose first song was added in the month.")
  }

  // MARK: The Markdown

  @Test func theMarkdownHasTheMonthsThatHappened() {
    let markdown = AddedMonthsMarkdown(timeZone: .gmt, locale: english).format(
      months(partialMonth: 2))
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines[0] == "# Songs added by month, 2003")
    #expect(lines[2] == "4,620 songs added so far in 2003")
    #expect(lines[4].hasPrefix("| Month | Songs | In Bulk | Albums | New Artists | Music"))
    #expect(lines[6].hasPrefix("| January | 3,900 | 3,700 | 390 | 2 |"))
    #expect(lines[7].hasPrefix("| February | 120 | 0 | 12 | 2 |"))
    #expect(lines[8] == "")
    #expect(lines[9].hasPrefix("- Added in bulk"))
  }
}
