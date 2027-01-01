//
//  ArchiveStoreTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ArchiveStoreTests {
  private static let pacific = TimeZone(identifier: "America/Los_Angeles") ?? .gmt

  private func makeDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "ArchiveStoreTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
  }

  private func track(
    id: UInt, name: String = "Song", album: String = "Album", artist: String = "Artist",
    compilation: Bool? = nil, trackNumber: Int? = nil, playCount: Int? = nil,
    playDate: String? = nil, duration: Int = 1000, year: Int = 2000
  ) -> Track {
    Track(
      album: album, artist: artist, compilation: compilation,
      dateAdded: "2020-01-01T00:00:00Z", name: name, persistentID: id, playCount: playCount,
      playDateUTC: playDate, totalTime: duration, trackCount: 3,
      trackNumber: trackNumber ?? Int(id),
      year: year)
  }

  /// A file archive made by the fold from `snapshots`, closed so it can be read.
  @discardableResult
  private func makeArchive(
    _ snapshots: [(String, [Track])], named name: String = "archive.db", in directory: URL
  ) async throws -> URL {
    let url = directory.appending(path: name)
    let db = try Database(context: Database.Context(storage: .file(url), loggingToken: nil))
    try await db.prepareArchive()
    var state = ArchiveState()
    for (tag, tracks) in snapshots {
      try await db.writeArchive(state.apply(iTunesArchive.Tag(tag: tag, item: tracks)))
    }
    await db.close()
    return url
  }

  /// Songs of two artists, a tie, a compilation and plays in 2025 and 2026.
  private var plays: [(String, [Track])] {
    [
      (
        "t1",
        [
          track(
            id: 1, name: "Big", album: "X", artist: "A", playCount: 10,
            playDate: "2026-03-01T10:21:22Z"),
          track(
            id: 2, name: "Small", album: "X", artist: "A", playCount: 5,
            playDate: "2026-02-03T10:11:12Z"),
          track(
            id: 3, name: "Old", album: "Y", artist: "B", playCount: 7,
            playDate: "2025-06-01T10:31:32Z"),
          track(
            id: 4, name: "Zed", album: "Z", artist: "D", playCount: 5,
            playDate: "2026-04-01T10:41:42Z"),
          track(
            id: 5, name: "Comp", album: "Hits", artist: "C", compilation: true, playCount: 4,
            playDate: "2026-05-01T10:51:52Z"),
          track(id: 6, name: "Unplayed", album: "Y", artist: "B"),
        ]
      )
    ]
  }

  // MARK: Counts

  @Test func theCountsHaveTheVersionOfTheFile() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeArchive(plays, in: directory)
    let store = try ArchiveStore(file: url)
    let first = try await store.counts()
    #expect(first.version != nil)
    #expect(try await store.counts() == first)
    await store.close()
  }

  @Test func anArchiveMadeAgainWithTheSameCountsHasAnotherVersion() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeArchive(plays, in: directory)
    let store = try ArchiveStore(file: url)
    let before = try await store.counts()

    // A create makes a new file and renames it over the old one.
    let again = try await makeArchive(plays, named: "again.db", in: directory)
    #expect(rename(again.path, url.path) == 0)

    let after = try await store.counts()
    #expect(after.numbers == before.numbers)
    #expect(after != before)
    await store.close()
  }

  @Test func countsAreWhatAPersonSees() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(plays, in: directory))

    #expect(
      try await store.counts().numbers == ArchiveCounts(artists: 4, songs: 6, albums: 4, plays: 31))
    await store.close()
  }

  @Test func anEmptyArchiveAnswersEveryQuestion() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive([], in: directory))

    #expect(
      try await store.counts().numbers == ArchiveCounts(artists: 0, songs: 0, albums: 0, plays: 0))
    for subject in RankingSubject.allCases {
      #expect(try await store.top(subject, in: .allTime, limit: 10).isEmpty)
      #expect(try await store.top(subject, in: .year(2026), limit: 10).isEmpty)
    }
    #expect(try await store.playYears().isEmpty)
    #expect(try await store.playsPerYear().isEmpty)
    await store.close()
  }

  // MARK: Rankings

  @Test func songsAreRankedByPlaysAndTiesByName() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(plays, in: directory))

    let top = try await store.top(.song, in: .allTime, limit: 10)
    #expect(top.map(\.title) == ["Big", "Old", "Small", "Zed", "Comp"])
    #expect(top.map(\.rank) == [1, 2, 3, 4, 5])
    #expect(top.map(\.plays) == [10, 7, 5, 5, 4])
    #expect(top[0].artist == "A")
    #expect(top[0].album == "X")
    #expect(Set(top.map(\.id)).count == top.count)
    await store.close()
  }

  @Test func artistsAddTheirSongsPlays() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(plays, in: directory))

    let top = try await store.top(.artist, in: .allTime, limit: 10)
    #expect(top.map(\.title) == ["A", "B", "D", "C"])
    #expect(top.map(\.plays) == [15, 7, 5, 4])
    #expect(top.allSatisfy { $0.artist == nil && $0.album == nil })
    await store.close()
  }

  @Test func aCompilationIsReportedWithNoArtistAndItsSongKeepsItsOwn() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(plays, in: directory))

    let albums = try await store.top(.album, in: .allTime, limit: 10)
    #expect(albums.map(\.title) == ["X", "Y", "Z", "Hits"])
    #expect(albums.map(\.artist) == ["A", "B", "D", nil])
    #expect(albums.map(\.plays) == [15, 7, 5, 4])

    let song = try #require(
      try await store.top(.song, in: .allTime, limit: 10).first { $0.title == "Comp" })
    #expect(song.artist == "C")
    #expect(song.album == "Hits")
    await store.close()
  }

  @Test func theLimitCutsTheList() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(plays, in: directory))

    #expect(try await store.top(.song, in: .allTime, limit: 2).map(\.title) == ["Big", "Old"])
    #expect(try await store.top(.song, in: .allTime, limit: 0).isEmpty)
    #expect(try await store.top(.song, in: .allTime, limit: -1).isEmpty)
    await store.close()
  }

  @Test func aReleasedYearOnlyCountsTheSongsOfThatYear() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    // Big and Zed are from 2026, and Small, on Big's album, is from 2025.
    let snapshots = [
      (
        "t1",
        [
          track(
            id: 1, name: "Big", album: "X", artist: "A", playCount: 10,
            playDate: "2026-03-01T10:21:22Z", year: 2026),
          track(
            id: 2, name: "Small", album: "X", artist: "A", playCount: 5,
            playDate: "2026-02-03T10:11:12Z", year: 2025),
          track(
            id: 4, name: "Zed", album: "Z", artist: "D", playCount: 3,
            playDate: "2026-04-01T10:41:42Z", year: 2026),
        ]
      )
    ]
    let store = try ArchiveStore(
      file: try await makeArchive(snapshots, in: directory), timeZone: .gmt)

    let albums = try await store.top(
      .album, by: .plays, in: .year(2026), released: 2026, limit: 10)
    #expect(albums.map(\.title) == ["X", "Z"] && albums.map(\.plays) == [10, 3])
    #expect(
      try await store.top(.song, by: .plays, in: .year(2026), released: 2025, limit: 10).map(
        \.title) == ["Small"])
    #expect(
      try await store.top(.artist, by: .playTime, in: .allTime, released: 2026, limit: 10).map(
        \.plays) == [10, 3])
    #expect(
      try await store.top(.album, by: .plays, in: .year(2026), released: 2024, limit: 10).isEmpty)
    // Without a released year, every song counts.
    #expect(try await store.top(.album, in: .year(2026), limit: 10).map(\.plays) == [15, 3])
    await store.close()
  }

  @Test func theTotalOfAYearOrAMonthCountsItsPlays() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(
      file: try await makeArchive(plays, in: directory), timeZone: .gmt)

    // Big 10 in March, Small 5 in February, Zed 5 in April and Comp 4 in May, of 1 second each.
    #expect(
      try await store.plays(in: 2026) == PeriodPlays(year: 2026, plays: 24, playTime: 24_000))
    #expect(
      try await store.plays(in: 2026, month: 3)
        == PeriodPlays(year: 2026, month: 3, plays: 10, playTime: 10_000))
    #expect(try await store.plays(in: 2026, month: 1).plays == 0)
    #expect(try await store.plays(in: 2025).plays == 7)
    var months = 0
    for month in 1...12 { months += try await store.plays(in: 2026, month: month).plays }
    #expect(months == 24)
    await #expect(throws: ArchiveReadError.self) { try await store.plays(in: 2026, month: 13) }
    await store.close()
  }

  @Test func theTotalsOfAPeriodCountItsPlaysAndArtists() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(
      file: try await makeArchive(plays, in: directory), timeZone: .gmt)

    // A has Big and Small, B has Old, D has Zed, and C has Comp, of 1 second each.
    #expect(
      try await store.totals(in: .allTime)
        == PeriodTotals(period: .allTime, plays: 31, playTime: 31_000, artists: 4))
    #expect(
      try await store.totals(in: .year(2026))
        == PeriodTotals(period: .year(2026), plays: 24, playTime: 24_000, artists: 3))
    #expect(
      try await store.totals(in: .month(year: 2026, month: 3))
        == PeriodTotals(
          period: .month(year: 2026, month: 3), plays: 10, playTime: 10_000, artists: 1))
    #expect(
      try await store.totals(in: .month(year: 2026, month: 1))
        == PeriodTotals(period: .month(year: 2026, month: 1), plays: 0, playTime: 0, artists: 0))
    await #expect(throws: ArchiveReadError.self) {
      try await store.totals(in: .month(year: 2026, month: 13))
    }
    await store.close()
  }

  @Test func aRankingCanBeOfAMonth() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(
      file: try await makeArchive(plays, in: directory), timeZone: .gmt)
    let february = try await store.top(.song, in: .month(year: 2026, month: 2), limit: 10)
    #expect(february.map(\.title) == ["Small"] && february.map(\.plays) == [5])
    #expect(try await store.top(.artist, in: .month(year: 2026, month: 5), limit: 10).count == 1)
    await store.close()
  }

  @Test func aMonthIsInTheTimeZoneOfTheStore() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeArchive(
      [("t1", [track(id: 1, name: "Late", playCount: 1, playDate: "2026-04-01T03:00:00Z")])],
      in: directory)
    // 03:00 on April 1 in UTC is still March 31 in Los Angeles.
    let utc = try ArchiveStore(file: url, timeZone: .gmt)
    #expect(try await utc.plays(in: 2026, month: 4).plays == 1)
    await utc.close()
    let pacific = try ArchiveStore(file: url, timeZone: Self.pacific)
    #expect(try await pacific.plays(in: 2026, month: 3).plays == 1)
    #expect(try await pacific.plays(in: 2026, month: 4).plays == 0)
    await pacific.close()
  }

  @Test func aYearOnlyCountsItsPlays() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(
      file: try await makeArchive(plays, in: directory), timeZone: .gmt)

    #expect(
      try await store.top(.song, in: .year(2026), limit: 10).map(\.title)
        == ["Big", "Small", "Zed", "Comp"])
    #expect(try await store.top(.song, in: .year(2025), limit: 10).map(\.title) == ["Old"])
    #expect(try await store.top(.artist, in: .year(2025), limit: 10).map(\.plays) == [7])
    #expect(try await store.top(.song, in: .year(2024), limit: 10).isEmpty)
    #expect(try await store.playYears() == [2025, 2026])
    await store.close()
  }

  @Test func aYearIsInTheStoresTimeZone() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    // 3 am UTC on January 1 is the evening of December 31 in Los Angeles.
    let url = try await makeArchive(
      [("t1", [track(id: 1, name: "Midnight", playCount: 3, playDate: "2026-01-01T03:04:05Z")])],
      in: directory)

    let utc = try ArchiveStore(file: url, timeZone: .gmt)
    #expect(try await utc.top(.song, in: .year(2026), limit: 10).map(\.title) == ["Midnight"])
    #expect(try await utc.top(.song, in: .year(2025), limit: 10).isEmpty)
    #expect(try await utc.playYears() == [2026])
    await utc.close()

    let pacific = try ArchiveStore(file: url, timeZone: Self.pacific)
    #expect(try await pacific.top(.song, in: .year(2026), limit: 10).isEmpty)
    #expect(try await pacific.top(.song, in: .year(2025), limit: 10).map(\.title) == ["Midnight"])
    #expect(try await pacific.playYears() == [2025])
    await pacific.close()
  }

  // MARK: Play time

  /// Plays and durations that order the songs differently by plays and by time.
  private var timed: [(String, [Track])] {
    [
      (
        "t1",
        [
          track(
            id: 1, name: "Short", album: "X", artist: "A", playCount: 10,
            playDate: "2026-03-01T10:21:22Z", duration: 60_000),
          track(
            id: 2, name: "Long", album: "Y", artist: "B", playCount: 3,
            playDate: "2026-02-03T10:11:12Z", duration: 600_000),
          track(
            id: 3, name: "Tied", album: "Z", artist: "C", playCount: 3,
            playDate: "2026-04-01T10:41:42Z", duration: 600_000),
          track(
            id: 4, name: "Other", album: "X", artist: "A", playCount: 1,
            playDate: "2026-05-01T10:51:52Z", duration: 300_000),
          track(
            id: 5, name: "Old", album: "W", artist: "D", playCount: 5,
            playDate: "2025-06-01T10:31:32Z", duration: 1_000_000),
          track(id: 6, name: "Unplayed", album: "W", artist: "D", duration: 1_000_000),
        ]
      )
    ]
  }

  @Test func songsAreRankedByTimeAndTheOrderDiffersFromPlays() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(timed, in: directory))

    let byPlays = try await store.top(.song, by: .plays, in: .allTime, limit: 10)
    #expect(byPlays.map(\.title) == ["Short", "Old", "Long", "Tied", "Other"])
    #expect(byPlays.map(\.plays) == [10, 5, 3, 3, 1])
    #expect(byPlays.map(\.playTime) == [600_000, 5_000_000, 1_800_000, 1_800_000, 300_000])

    // Ties in time are in plays, and then by name.
    let byTime = try await store.top(.song, by: .playTime, in: .allTime, limit: 10)
    #expect(byTime.map(\.title) == ["Old", "Long", "Tied", "Short", "Other"])
    #expect(byTime.map(\.rank) == [1, 2, 3, 4, 5])
    #expect(byTime.map(\.playTime) == [5_000_000, 1_800_000, 1_800_000, 600_000, 300_000])
    #expect(byTime.map(\.plays) == [5, 3, 3, 10, 1])
    #expect(Set(byTime.map(\.id)).count == byTime.count)
    await store.close()
  }

  @Test func artistsAndAlbumsAddTheTimeOfTheirSongs() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(timed, in: directory))

    let artists = try await store.top(.artist, by: .playTime, in: .allTime, limit: 10)
    #expect(artists.map(\.title) == ["D", "B", "C", "A"])
    #expect(artists.map(\.playTime) == [5_000_000, 1_800_000, 1_800_000, 900_000])
    #expect(artists.map(\.plays) == [5, 3, 3, 11])

    let albums = try await store.top(.album, by: .playTime, in: .allTime, limit: 10)
    #expect(albums.map(\.title) == ["W", "Y", "Z", "X"])
    #expect(albums.map(\.playTime) == [5_000_000, 1_800_000, 1_800_000, 900_000])
    await store.close()
  }

  @Test func timeIsOfTheYearsPlays() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(timed, in: directory), timeZone: .gmt)

    let year = try await store.top(.song, by: .playTime, in: .year(2026), limit: 10)
    #expect(year.map(\.title) == ["Long", "Tied", "Short", "Other"])
    #expect(
      try await store.top(.artist, by: .playTime, in: .year(2025), limit: 10).map(\.playTime) == [
        5_000_000
      ])
    #expect(try await store.top(.song, by: .playTime, in: .year(2024), limit: 10).isEmpty)
    #expect(
      try await store.top(.song, by: .playTime, in: .allTime, limit: 2).map(\.title) == [
        "Old", "Long",
      ])
    await store.close()
  }

  // MARK: Plays per year

  @Test func eachYearHasItsPlaysAndTime() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(timed, in: directory), timeZone: .gmt)

    #expect(
      try await store.playsPerYear() == [
        YearPlays(year: 2025, plays: 5, playTime: 5_000_000),
        YearPlays(year: 2026, plays: 17, playTime: 4_500_000),
      ])
    let counts = try await store.counts()
    #expect(try await store.playsPerYear().map(\.plays).reduce(0, +) == counts.plays)
    await store.close()
  }

  @Test func aYearWithNoPlaysBetweenTwoYearsIsZero() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeArchive(
      [
        (
          "t1",
          [
            track(id: 1, name: "A", playCount: 2, playDate: "2023-05-01T10:00:00Z"),
            track(id: 2, name: "B", playCount: 1, playDate: "2026-05-01T10:00:00Z"),
          ]
        )
      ], in: directory)
    let store = try ArchiveStore(file: url, timeZone: .gmt)

    let years = try await store.playsPerYear()
    #expect(years.map(\.year) == [2023, 2024, 2025, 2026])
    #expect(years.map(\.plays) == [2, 0, 0, 1])
    #expect(years.map(\.playTime) == [2000, 0, 0, 1000])
    await store.close()
  }

  @Test func playsPerYearAreInTheStoresTimeZone() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    // 3 am UTC on January 1 is the evening of December 31 in Los Angeles. A play at the very start
    // of a local year is in that year.
    let url = try await makeArchive(
      [
        (
          "t1",
          [
            track(id: 1, name: "Midnight", playCount: 3, playDate: "2026-01-01T03:04:05Z"),
            track(id: 2, name: "Start", playCount: 1, playDate: "2026-01-01T08:00:00Z"),
          ]
        )
      ], in: directory)

    let utc = try ArchiveStore(file: url, timeZone: .gmt)
    #expect(try await utc.playsPerYear() == [YearPlays(year: 2026, plays: 4, playTime: 4000)])
    await utc.close()

    let pacific = try ArchiveStore(file: url, timeZone: Self.pacific)
    #expect(
      try await pacific.playsPerYear() == [
        YearPlays(year: 2025, plays: 3, playTime: 3000),
        YearPlays(year: 2026, plays: 1, playTime: 1000),
      ])
    await pacific.close()
  }

  @Test func snapshotsAreCountedInTheYearOfTheirTag() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    // The first snapshot is in 2006, and the play in it is dated 2004. The tags of 2007 have a
    // second tag of one day, and a tag that is not a structured tag has no year.
    let url = try await makeArchive(
      [
        (
          "iTunes-V40-2006-01-01",
          [track(id: 1, name: "Old", playCount: 4, playDate: "2004-05-01T10:00:00Z")]
        ),
        (
          "iTunes-V40-2007-03-01",
          [track(id: 1, name: "Old", playCount: 4, playDate: "2004-05-01T10:00:00Z")]
        ),
        (
          "iTunes-V40-2007-03-01.01",
          [track(id: 1, name: "Old", playCount: 5, playDate: "2007-03-01T10:00:00Z")]
        ),
        ("later", [track(id: 1, name: "Old", playCount: 5, playDate: "2007-03-01T10:00:00Z")]),
      ], in: directory)
    let store = try ArchiveStore(file: url, timeZone: .gmt)

    // 2005 is between the first play and the first snapshot, and has neither.
    #expect(
      try await store.playsPerYear() == [
        YearPlays(year: 2004, plays: 4, playTime: 4000, snapshots: 0),
        YearPlays(year: 2005, plays: 0, playTime: 0, snapshots: 0),
        YearPlays(year: 2006, plays: 0, playTime: 0, snapshots: 1),
        YearPlays(year: 2007, plays: 1, playTime: 1000, snapshots: 2),
      ])
    await store.close()
  }

  @Test func yearsRunToTheFirstSnapshotWhenThereAreNoPlays() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeArchive(
      [
        ("iTunes-V40-2020-06-01", [track(id: 1)]),
        ("iTunes-V40-2022-06-01", [track(id: 1)]),
      ], in: directory)
    let store = try ArchiveStore(file: url, timeZone: .gmt)

    #expect(try await store.playYears().isEmpty)
    #expect(
      try await store.playsPerYear().map(\.snapshots) == [1, 0, 1])
    await store.close()
  }

  @Test func aYearEndsAtItsLastSecond() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeArchive(
      [
        (
          "t1",
          [
            track(id: 1, name: "Last", playCount: 2, playDate: "2025-12-31T23:59:59Z"),
            track(id: 2, name: "First", playCount: 1, playDate: "2026-01-01T00:00:00Z"),
          ]
        )
      ], in: directory)
    let store = try ArchiveStore(file: url, timeZone: .gmt)

    #expect(
      try await store.playsPerYear() == [
        YearPlays(year: 2025, plays: 2, playTime: 2000),
        YearPlays(year: 2026, plays: 1, playTime: 1000),
      ])
    await store.close()
  }

  // MARK: Successors

  @Test func aSongThatASuccessorReplacedIsNotCounted() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    // Song 20 is replaced by song 21, which carries its plays.
    let url = try await makeArchive(
      [
        (
          "t1",
          [
            track(
              id: 20, name: "Moved", artist: "M", trackNumber: 1, playCount: 3,
              playDate: "2026-01-15T10:51:52Z")
          ]
        ),
        ("t2", [track(id: 21, name: "Moved", artist: "M", trackNumber: 1)]),
        (
          "t3",
          [
            track(
              id: 21, name: "Moved", artist: "M", trackNumber: 1, playCount: 1,
              playDate: "2026-02-20T10:01:02Z")
          ]
        ),
      ], in: directory)
    let store = try ArchiveStore(file: url)

    let successors = try Database(
      context: Database.Context(storage: .file(url), loggingToken: nil, readOnly: true))
    let replaced = try await successors.query("SELECT COUNT(*) AS n FROM successors")
    #expect(try replaced[0].int("n") == 1)
    await successors.close()

    let counts = try await store.counts()
    #expect(counts.songs == 1)
    #expect(counts.artists == 1)
    let top = try await store.top(.song, in: .allTime, limit: 10)
    #expect(top.count == 1)
    #expect(top[0].plays == counts.plays)
    // Every track lasts a second, so the carried plays are in the time once.
    #expect(top[0].playTime == counts.plays * 1000)
    #expect(try await store.playsPerYear().map(\.plays).reduce(0, +) == counts.plays)
    #expect(try await store.top(.artist, in: .allTime, limit: 10).map(\.plays) == [counts.plays])
    #expect(
      try await store.top(.song, by: .playTime, in: .allTime, limit: 10).map(\.playTime)
        == [counts.plays * 1000])
    await store.close()
  }

  /// The `carried` of each row of `successors`, oldest first.
  private func carried(in url: URL) async throws -> [Int] {
    let database = try Database(
      context: Database.Context(storage: .file(url), loggingToken: nil, readOnly: true))
    let rows = try await database.query("SELECT carried FROM successors ORDER BY rowid")
    let carried = try rows.map { try $0.int("carried") }
    await database.close()
    return carried
  }

  @Test func aChainOfSuccessorsIsCountedOnceWithTheCarriedPlays() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    // Song 30 is replaced by 31, and 31 by 32. The last song has the whole total.
    let url = try await makeArchive(
      [
        (
          "t1",
          [
            track(
              id: 30, name: "Moved", album: "Chain", artist: "C", trackNumber: 1, playCount: 3,
              playDate: "2026-01-15T10:51:52Z")
          ]
        ),
        ("t2", [track(id: 31, name: "Moved", album: "Chain", artist: "C", trackNumber: 1)]),
        ("t3", [track(id: 32, name: "Moved", album: "Chain", artist: "C", trackNumber: 1)]),
        (
          "t4",
          [
            track(
              id: 32, name: "Moved", album: "Chain", artist: "C", trackNumber: 1, playCount: 1,
              playDate: "2026-02-20T10:01:02Z")
          ]
        ),
      ], in: directory)
    // Each replaced song carries the whole total of the one before.
    #expect(try await carried(in: url) == [3, 3])

    let store = try ArchiveStore(file: url)
    let counts = try await store.counts()
    #expect(counts.numbers == ArchiveCounts(artists: 1, songs: 1, albums: 1, plays: 4))
    #expect(try await store.top(.song, in: .allTime, limit: 10).map(\.plays) == [4])
    #expect(try await store.top(.album, in: .allTime, limit: 10).map(\.plays) == [4])
    #expect(try await store.top(.artist, in: .allTime, limit: 10).map(\.plays) == [4])
    #expect(try await store.top(.song, in: .year(2026), limit: 10).map(\.plays) == [4])
    await store.close()
  }

  @Test func aCopyOfASongCarriesNothingAndIsNotCounted() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    // Song 40 is replaced by 41, which already has the date of the last play of 40 as a play
    // date, so the plays of 40 are the plays of 41 and nothing is carried.
    let url = try await makeArchive(
      [
        (
          "t1",
          [
            track(
              id: 40, name: "Copy", album: "Dup", artist: "D", trackNumber: 1, playCount: 2,
              playDate: "2026-01-15T10:51:52Z")
          ]
        ),
        (
          "t2",
          [
            track(
              id: 41, name: "Copy", album: "Dup", artist: "D", trackNumber: 1, playCount: 5,
              playDate: "2026-01-15T10:51:52Z")
          ]
        ),
      ], in: directory)
    #expect(try await carried(in: url) == [0])

    let store = try ArchiveStore(file: url)
    #expect(
      try await store.counts().numbers == ArchiveCounts(artists: 1, songs: 1, albums: 1, plays: 5))
    #expect(try await store.top(.song, in: .allTime, limit: 10).map(\.plays) == [5])
    #expect(try await store.top(.artist, in: .allTime, limit: 10).map(\.plays) == [5])
    await store.close()
  }

  // MARK: The file

  @Test func aMissingArchiveThrows() throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }

    #expect(throws: ArchiveRunError.self) {
      _ = try ArchiveStore(file: directory.appending(path: "missing.db"))
    }
  }

  // MARK: Hot journals

  /// The journal of an update that stopped. The header is valid and has no pages, and says the file
  /// had `pageCount` pages, so rolling it back leaves the file as it is.
  private func hotJournal(pageCount: Int) -> Data {
    var header = Data([0xd9, 0xd5, 0x05, 0xf9, 0x20, 0xa1, 0x63, 0xd7])
    func append(_ value: Int) {
      header.append(contentsOf: (0..<4).reversed().map { UInt8((value >> ($0 * 8)) & 0xff) })
    }
    append(0)  // Records.
    append(1)  // Nonce.
    append(pageCount)
    append(512)  // Sector size.
    append(4096)  // Page size.
    return header
  }

  private func pageCount(of url: URL) async throws -> Int {
    let database = try Database(
      context: Database.Context(storage: .file(url), loggingToken: nil, readOnly: true))
    let rows = try await database.query("SELECT page_count AS n FROM pragma_page_count()")
    let count = try rows[0].int("n")
    await database.close()
    return count
  }

  private func journal(of url: URL) -> URL { URL(fileURLWithPath: url.path + "-journal") }

  /// A read-write open reads, so it rolls back a hot journal, as `tunes archive` does.
  private func rollBack(_ url: URL) async throws {
    let database = try Database(context: Database.Context(storage: .file(url), loggingToken: nil))
    _ = try await database.query("SELECT COUNT(*) AS n FROM songs")
    await database.close()
  }

  @Test func aHotJournalIsReportedAsAnInterruptedUpdateBeforeTheFirstQuery() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeArchive(plays, in: directory)
    try hotJournal(pageCount: try await pageCount(of: url)).write(to: journal(of: url))
    let store = try ArchiveStore(file: url)

    let error = await #expect(throws: ArchiveReadError.self) { _ = try await store.counts() }
    guard case .interruptedUpdate(let path)? = error else {
      Issue.record("Expected interruptedUpdate, got \(String(describing: error))")
      return
    }
    #expect(path == url.path)
    #expect(error?.description.contains("Updating the archive repairs it.") == true)

    // The store did not change the file, so the journal is still there, and an update rolls it back.
    #expect(FileManager.default.fileExists(atPath: journal(of: url).path))
    try await rollBack(url)
    #expect(!FileManager.default.fileExists(atPath: journal(of: url).path))
    #expect(try await store.counts().songs == 6)
    await store.close()
  }

  @Test func aHotJournalThatAppearsAfterAQueryIsReportedAndThenTheStoreRecovers() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeArchive(plays, in: directory)
    let store = try ArchiveStore(file: url)
    // The connection has the schema now, so the failure is at the step and not at the prepare.
    #expect(try await store.counts().songs == 6)

    try hotJournal(pageCount: try await pageCount(of: url)).write(to: journal(of: url))
    await #expect(throws: ArchiveReadError.self) { _ = try await store.counts() }
    await #expect(throws: ArchiveReadError.self) {
      _ = try await store.top(.song, in: .allTime, limit: 5)
    }

    try await rollBack(url)
    #expect(try await store.counts().songs == 6)
    await store.close()
  }

  @Test func aJournalThatIsNotHotIsNotAProblem() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeArchive(plays, in: directory)
    let store = try ArchiveStore(file: url)
    let pages = try await pageCount(of: url)

    // An empty journal, and one whose header is zeroed, as before its first sync.
    var zeroed = hotJournal(pageCount: pages)
    zeroed.replaceSubrange(0..<12, with: Data(count: 12))
    for contents in [Data(), zeroed] {
      try contents.write(to: journal(of: url))
      #expect(try await store.counts().songs == 6)
      #expect(FileManager.default.fileExists(atPath: journal(of: url).path))
    }
    await store.close()
  }

  @Test func theStoreReadsTheFileThatReplacedItsFile() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeArchive(plays, in: directory)
    let store = try ArchiveStore(file: url)
    #expect(try await store.counts().songs == 6)

    let replacement = try await makeArchive(
      [("t1", [track(id: 1, playCount: 2, playDate: "2026-03-01T10:21:22Z")])],
      named: "replacement.db", in: directory)
    #expect(rename(replacement.path, url.path) == 0)

    #expect(
      try await store.counts().numbers == ArchiveCounts(artists: 1, songs: 1, albums: 1, plays: 2))
    await store.close()
  }

  @Test func theStoreDoesNotChangeTheFile() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeArchive(plays, in: directory)
    let before = try Data(contentsOf: url)

    let store = try ArchiveStore(file: url)
    _ = try await store.counts()
    _ = try await store.top(.song, in: .year(2026), limit: 3)
    _ = try await store.playYears()
    await store.close()

    #expect(try Data(contentsOf: url) == before)
    #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["archive.db"])
  }

  // MARK: Queries

  /// A renamed column or table fails here, and not in a window.
  @Test func everyQueryPreparesAgainstTheSchema() async throws {
    let db = try Database(context: Database.Context(storage: .memory, loggingToken: nil))
    try await db.prepareArchive()

    _ = try await db.query(Counts().sql)
    for subject in RankingSubject.allCases {
      for measure in RankingMeasure.allCases {
        for period in [PlayPeriod.allTime, .year(2026), .month(year: 2026, month: 3)] {
          let query = try TopPlays(subject: subject, measure: measure, period: period, limit: 5)
          _ = try await db.query(query.sql, arguments: query.arguments)
        }
      }
    }
    _ = try await db.query(PlayYears().sql)
    let perYear = try PlaysPerYear(years: 2024...2026)
    _ = try await db.query(perYear.sql, arguments: perYear.arguments)
    for month in [nil, 3] {
      let period = try PlaysInPeriod(year: 2026, month: month)
      _ = try await db.query(period.sql, arguments: period.arguments)
    }
    for period in [PlayPeriod.allTime, .year(2026), .month(year: 2026, month: 3)] {
      let totals = try TotalsInPeriod(period: period)
      _ = try await db.query(totals.sql, arguments: totals.arguments)
    }
    _ = try await db.query(SnapshotsPerYear().sql)
    await db.close()
  }

  @Test func theTopQueryLooksUpPlaysByIndex() async throws {
    let db = try Database(context: Database.Context(storage: .memory, loggingToken: nil))
    try await db.prepareArchive()
    for measure in RankingMeasure.allCases {
      let query = try TopPlays(subject: .song, measure: measure, period: .year(2026), limit: 5)

      let plan = try await db.query("EXPLAIN QUERY PLAN \(query.sql)", arguments: query.arguments)
      let details = try plan.map { try $0.string("detail") }
      #expect(details.contains { $0.hasPrefix("SEARCH p USING INDEX") })
    }
    await db.close()
  }

  @Test func playsPerYearReadsPlaysOnceAndMatchesYearsByTheirRange() async throws {
    let db = try Database(context: Database.Context(storage: .memory, loggingToken: nil))
    try await db.prepareArchive()
    let query = try PlaysPerYear(years: 2020...2026)

    let plan = try await db.query("EXPLAIN QUERY PLAN \(query.sql)", arguments: query.arguments)
    let details = try plan.map { try $0.string("detail") }
    #expect(details.filter { $0.hasPrefix("SCAN p") }.count == 1)
    #expect(details.contains { $0.hasPrefix("SEARCH s USING") })
    await db.close()
  }

  @Test func anotherSchemaVersionIsReportedAndNotReadAsData() async throws {
    let directory = try makeDirectory()
    let url = try await makeArchive(plays, in: directory)
    let writer = try Database(context: Database.Context(storage: .file(url), loggingToken: nil))
    try await writer.execute("UPDATE archivestate SET value = '1' WHERE key = 'schemaversion'")
    await writer.close()

    let store = try ArchiveStore(file: url, timeZone: Self.pacific)
    await #expect(throws: ArchiveReadError.self) { try await store.counts() }
    await store.close()
  }
}

extension ArchiveCounts {
  /// The counts without the version of the file, to compare what a person sees.
  fileprivate var numbers: ArchiveCounts {
    ArchiveCounts(artists: artists, songs: songs, albums: albums, plays: plays)
  }
}
