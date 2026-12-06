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
  var failure: (any Error)?

  init(years: [Int]) { self.years = years }

  func counts() async throws -> ArchiveCounts {
    ArchiveCounts(artists: 0, songs: 0, albums: 0, plays: 0)
  }
  func top(_ subject: RankingSubject, by measure: RankingMeasure, in period: PlayPeriod, limit: Int)
    async throws -> [RankedItem]
  {
    if let failure { throw failure }
    asked.append((subject, period, limit, measure))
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
      TopListSelection(subject: "song", measure: "time", year: 0, limit: 25).measure == .playTime)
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
    let model = TopListModel(reader: reader)
    let valid = await model.load(TopListSelection(subject: .album, year: 2024, limit: 10))
    #expect(valid.year == 2024)
    #expect(model.years == [2023, 2024])
    #expect(model.items.count == 1)
    #expect(reader.asked.count == 1)
    #expect(
      reader.asked[0].0 == .album && reader.asked[0].1 == .year(2024) && reader.asked[0].2 == 10)
    #expect(reader.asked[0].3 == .plays)
  }

  @Test func theMeasureIsAskedFor() async {
    let reader = RecordingReader(years: [])
    let model = TopListModel(reader: reader)
    await model.load(
      TopListSelection(subject: .song, measure: .playTime, year: 0, limit: 25))
    #expect(reader.asked[0].3 == .playTime)
  }

  @Test func aRestoredYearWithNoPlaysIsAskedForAsAllTime() async {
    let reader = RecordingReader(years: [2024])
    let model = TopListModel(reader: reader)
    let valid = await model.load(TopListSelection(subject: .song, year: 1999, limit: 25))
    #expect(valid.year == 0)
    #expect(reader.asked[0].1 == .allTime)
  }

  @Test func aFailureIsShownAndKeepsNoItems() async {
    let reader = RecordingReader(years: [])
    reader.failure = ArchiveReadError.interruptedUpdate(path: "/tmp/none.db")
    let model = TopListModel(reader: reader)
    await model.load(TopListSelection(subject: .artist, year: 0, limit: 25))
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
