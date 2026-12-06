//
//  ArchiveStateTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ArchiveStateTests {
  // Minutes and seconds vary, because dates 1 to 4 whole hours apart read as the same date.
  private static let feb3 = "2026-02-03T10:11:12Z"
  private static let mar1 = "2026-03-01T10:21:22Z"
  private static let mar9 = "2026-03-09T10:31:32Z"
  private static let mar12 = "2026-03-12T10:41:42Z"

  private func track(
    id: UInt, name: String = "Song", artist: String? = "Artist", sortArtist: String? = nil,
    dateAdded: String? = "2020-01-01T00:00:00Z", releaseDate: String? = nil, playCount: Int? = nil,
    playDate: String? = nil, trackNumber: Int? = 1, trackCount: Int? = 2, year: Int? = 2000,
    totalTime: Int? = 1000, kind: String? = nil
  ) -> Track {
    Track(
      album: "Album", artist: artist, dateAdded: dateAdded, kind: kind, name: name,
      persistentID: id,
      playCount: playCount, playDateUTC: playDate, releaseDate: releaseDate, sortArtist: sortArtist,
      totalTime: totalTime, trackCount: trackCount, trackNumber: trackNumber, year: year)
  }

  private func snapshot(_ tag: String, _ tracks: [Track]) -> iTunesArchive.Tag<[Track]> {
    iTunesArchive.Tag(tag: tag, item: tracks)
  }

  // MARK: Timeline

  @Test func firstSnapshotWritesEverything() {
    var state = ArchiveState()
    let changes = state.apply(
      snapshot(
        "t1",
        [
          track(
            id: 2, releaseDate: "2019-05-05T05:05:05Z", playCount: 12, playDate: Self.feb3),
          track(id: 1),
        ]))
    #expect(changes.tag == "t1")
    #expect(changes.catalog.songs.map(\.persistentID) == [1, 2])
    #expect(
      changes.plays == [PlayRow(persistentID: 2, date: Self.feb3, delta: 12, count: 12, tag: "t1")])
    #expect(changes.playStates == [2: PlayState(seenCount: 12, seenDate: Self.feb3)])
    #expect(changes.added.map(\.persistentID) == [1, 2])
    #expect(changes.released == [DateRow(persistentID: 2, date: "2019-05-05T05:05:05Z")])
    #expect(changes.findings.isEmpty)
    #expect(state.lastSeen == [1: "t1", 2: "t1"])
  }

  @Test func laterSnapshotAddsTheDelta() {
    var state = ArchiveState()
    _ = state.apply(snapshot("t1", [track(id: 1, playCount: 40, playDate: Self.mar1)]))
    let changes = state.apply(snapshot("t2", [track(id: 1, playCount: 43, playDate: Self.mar9)]))
    #expect(
      changes.plays == [PlayRow(persistentID: 1, date: Self.mar9, delta: 3, count: 43, tag: "t2")])
    #expect(changes.added.isEmpty)
    #expect(changes.findings.isEmpty)
  }

  @Test func resetKeepsTheTotalGrowing() {
    var state = ArchiveState()
    _ = state.apply(snapshot("t1", [track(id: 1, playCount: 40, playDate: Self.mar1)]))
    let changes = state.apply(snapshot("t2", [track(id: 1, playCount: 3, playDate: Self.mar9)]))
    #expect(changes.plays.map(\.delta) == [3])
    #expect(changes.plays.map(\.count) == [43])
    #expect(changes.findings.map(\.code) == ["countReset"])
    #expect(changes.findings.first?.persistentID == 1)
  }

  @Test func totalIsTheRunningSumOfDeltas() {
    var state = ArchiveState()
    var plays = [PlayRow]()
    let steps: [(Int, String)] = [(5, Self.feb3), (7, Self.mar1), (2, Self.mar9), (3, Self.mar12)]
    for (index, step) in steps.enumerated() {
      plays +=
        state.apply(
          snapshot("t\(index)", [track(id: 1, playCount: step.0, playDate: step.1)])
        ).plays
    }
    var sum = 0
    for play in plays {
      sum += play.delta
      #expect(play.count == sum)
      #expect(play.count >= play.delta)
    }
    #expect(state.playTotals[1] == sum)
  }

  @Test func playStateIsNotInTheChangesWhenItDoesNotChange() {
    var state = ArchiveState()
    _ = state.apply(snapshot("t1", [track(id: 1, playCount: 40, playDate: Self.mar1)]))
    let changes = state.apply(snapshot("t2", [track(id: 1, playCount: 40, playDate: Self.mar1)]))
    #expect(changes.playStates.isEmpty)
    #expect(changes.plays.isEmpty)
  }

  @Test func addedAndReleasedKeepTheFirstValue() {
    var state = ArchiveState()
    _ = state.apply(
      snapshot("t1", [track(id: 1, dateAdded: "2020-01-01T00:00:00Z", releaseDate: nil)]))
    let changes = state.apply(
      snapshot(
        "t2",
        [track(id: 1, dateAdded: "2020-01-01T00:00:00Z", releaseDate: "2018-02-02T02:02:02Z")]))
    #expect(changes.added.isEmpty)
    #expect(changes.released == [DateRow(persistentID: 1, date: "2018-02-02T02:02:02Z")])
    let later = state.apply(
      snapshot("t3", [track(id: 1, releaseDate: "2001-01-01T01:01:01Z")]))
    #expect(later.released.isEmpty)
    #expect(state.released[1] == "2018-02-02T02:02:02Z")
  }

  @Test func dateAddedChangeIsAFinding() {
    var state = ArchiveState()
    _ = state.apply(snapshot("t1", [track(id: 1, dateAdded: "2020-01-01T00:00:01Z")]))
    let changes = state.apply(snapshot("t2", [track(id: 1, dateAdded: "2021-06-01T00:07:01Z")]))
    #expect(changes.added.isEmpty)
    #expect(changes.findings.map(\.code) == ["dateAddedChanged"])
    #expect(state.added[1] == "2020-01-01T00:00:01Z")
  }

  @Test func dateAddedChangeIsNotWrittenAgainAtADaylightSavingChange() {
    var state = ArchiveState()
    func written(_ tag: String, _ dateAdded: String) -> [String] {
      state.apply(snapshot(tag, [track(id: 1, dateAdded: dateAdded)])).findings.map(\.detail)
    }
    let first = "2020-01-01T00:00:01Z"
    #expect(written("t1", first).isEmpty)
    // A real change.
    let changed = "2021-06-01T00:07:01Z"
    #expect(written("t2", changed) == ["kept \(first), now \(changed)"])
    // The daylight saving changes move it by an hour, back and forth, and it is the same change.
    #expect(written("t3", "2021-06-01T01:07:01Z").isEmpty)
    #expect(written("t4", changed).isEmpty)
    #expect(written("t5", "2021-05-31T23:07:01Z").isEmpty)
    // Seconds are a different change, and so is a day.
    #expect(written("t6", "2021-06-01T01:07:05Z").count == 1)
    #expect(written("t7", "2021-06-02T01:07:05Z").count == 1)
    // And it is written once for the new date.
    #expect(written("t8", "2021-06-02T02:07:05Z").isEmpty)
  }

  @Test func purchasedTrackKeepsTheLatestDateAdded() {
    var state = ArchiveState()
    let kind = "Purchased AAC audio file"
    _ = state.apply(
      snapshot("t1", [track(id: 1, dateAdded: "2020-01-01T00:00:01Z", kind: kind)]))
    // Music changes it, and the change is logged.
    let changes = state.apply(
      snapshot("t2", [track(id: 1, dateAdded: "2020-01-01T00:00:05Z", kind: kind)]))
    #expect(changes.added == [DateRow(persistentID: 1, date: "2020-01-01T00:00:05Z")])
    #expect(changes.findings.map(\.code) == ["dateAddedChanged"])
    #expect(changes.dateAddedChanges.map(\.kept) == ["2020-01-01T00:00:01Z"])
    #expect(state.added[1] == "2020-01-01T00:00:05Z")
    // The same date again is not a change, and the next one is from the kept date.
    #expect(
      state.apply(snapshot("t3", [track(id: 1, dateAdded: "2020-01-01T00:00:05Z", kind: kind)]))
        .findings.isEmpty)
    let next = state.apply(
      snapshot("t4", [track(id: 1, dateAdded: "2021-02-03T04:05:06Z", kind: kind)]))
    #expect(next.dateAddedChanges.map(\.kept) == ["2020-01-01T00:00:05Z"])
    #expect(next.dateAddedChanges.map(\.previous) == ["2020-01-01T00:00:05Z"])
    #expect(state.added[1] == "2021-02-03T04:05:06Z")
  }

  @Test func protectedTrackIsPurchased() {
    var state = ArchiveState()
    let kind = "Protected AAC audio file"
    _ = state.apply(snapshot("t1", [track(id: 1, dateAdded: "2020-01-01T00:00:01Z", kind: kind)]))
    let changes = state.apply(
      snapshot("t2", [track(id: 1, dateAdded: "2020-01-01T00:00:00Z", kind: kind)]))
    #expect(changes.dateAddedChanges.map(\.adopted) == [true])
    #expect(state.added[1] == "2020-01-01T00:00:00Z")
  }

  @Test func purchasedTrackPlayedBeforeTheNewDateAddedKeepsTheKeptOne() {
    var state = ArchiveState()
    let kind = "Purchased AAC audio file"
    _ = state.apply(
      snapshot(
        "t1",
        [
          track(
            id: 1, dateAdded: "2005-01-25T00:00:00Z", playCount: 1,
            playDate: "2005-03-06T00:52:04Z",
            kind: kind)
        ]))
    // A reset that is after the first play is a change, and it is not kept.
    let reset = state.apply(
      snapshot(
        "t2",
        [
          track(
            id: 1, dateAdded: "2009-02-09T06:08:50Z", playCount: 1,
            playDate: "2005-03-06T00:52:04Z",
            kind: kind)
        ]))
    #expect(reset.added.isEmpty)
    #expect(reset.findings.map(\.code) == ["dateAddedChanged"])
    #expect(reset.dateAddedChanges.map(\.adopted) == [false])
    #expect(state.added[1] == "2005-01-25T00:00:00Z")
    // A change to a date that is before the first play is kept.
    let fix = state.apply(
      snapshot(
        "t3",
        [
          track(
            id: 1, dateAdded: "2005-01-25T00:00:09Z", playCount: 1,
            playDate: "2005-03-06T00:52:04Z",
            kind: kind)
        ]))
    #expect(fix.dateAddedChanges.map(\.adopted) == [true])
    #expect(state.added[1] == "2005-01-25T00:00:09Z")
  }

  @Test func trackThatIsNotPurchasedKeepsTheFirstDateAdded() {
    var state = ArchiveState()
    for kind in ["AAC audio file", "MPEG audio file"] {
      let id = UInt(kind.count)
      _ = state.apply(
        snapshot("t1", [track(id: id, dateAdded: "2020-01-01T00:00:01Z", kind: kind)]))
      let changes = state.apply(
        snapshot("t2", [track(id: id, dateAdded: "2021-01-01T00:00:01Z", kind: kind)]))
      #expect(changes.added.isEmpty)
      #expect(changes.dateAddedChanges.count == 1)
      #expect(state.added[id] == "2020-01-01T00:00:01Z")
    }
  }

  @Test func dateAddedChangeHasARowWithTheShift() {
    var state = ArchiveState()
    _ = state.apply(snapshot("t1", [track(id: 1, dateAdded: "2020-01-01T00:00:01Z")]))
    let changes = state.apply(snapshot("t2", [track(id: 1, dateAdded: "2020-01-02T00:00:01Z")]))
    #expect(changes.dateAddedChanges.count == 1)
    let row = changes.dateAddedChanges[0]
    #expect(row.kept == "2020-01-01T00:00:01Z" && row.previous == row.kept)
    #expect(row.shift == 86400 && row.hours == 24 && row.residual == 0)
    // A change that is not written has no row.
    let again = state.apply(snapshot("t3", [track(id: 1, dateAdded: "2020-01-02T01:00:01Z")]))
    #expect(again.dateAddedChanges.isEmpty)
  }

  @Test func dateAddedMovedByWholeHoursIsNotAFinding() {
    var state = ArchiveState()
    _ = state.apply(snapshot("t1", [track(id: 1, dateAdded: "2020-01-01T00:00:01Z")]))
    let changes = state.apply(snapshot("t2", [track(id: 1, dateAdded: "2020-01-01T01:00:01Z")]))
    #expect(changes.findings.isEmpty)
  }

  @Test func sharedPlayDateIsAFindingForTheLaterSong() {
    var state = ArchiveState()
    let changes = state.apply(
      snapshot(
        "t1",
        [
          track(id: 2, playCount: 1, playDate: Self.feb3),
          track(id: 1, playCount: 1, playDate: Self.feb3),
        ]))
    #expect(changes.plays.count == 2)
    let shared = changes.findings.filter { $0.code == "sharedPlayDate" }
    #expect(shared.map(\.persistentID) == [2])
    #expect(shared.first?.detail.contains("1") == true)
    // The date is stored as it is for both songs.
    #expect(Set(changes.plays.map(\.date)) == [Self.feb3])
  }

  @Test func songThatIsNoLongerInTheSnapshotKeepsItsState() {
    var state = ArchiveState()
    _ = state.apply(snapshot("t1", [track(id: 1, playCount: 5, playDate: Self.mar1)]))
    let changes = state.apply(snapshot("t2", [track(id: 2)]))
    #expect(changes.catalog.songs.map(\.persistentID) == [2])
    #expect(state.lastSeen[1] == "t1")
    #expect(state.playStates[1] == PlayState(seenCount: 5, seenDate: Self.mar1))
    let back = state.apply(snapshot("t3", [track(id: 1, playCount: 6, playDate: Self.mar9)]))
    #expect(back.plays.map(\.delta) == [1])
    #expect(state.lastSeen[1] == "t3")
  }

  @Test func onlyMusicIsArchived() {
    var state = ArchiveState()
    var podcast = track(id: 2, playCount: 3, playDate: Self.feb3)
    podcast.podcast = true
    var noArtist = track(id: 3, artist: nil)
    noArtist.albumArtist = nil
    let changes = state.apply(snapshot("t1", [track(id: 1), podcast, noArtist]))
    #expect(changes.catalog.songs.map(\.persistentID) == [1])
    #expect(changes.plays.isEmpty)
    #expect(changes.findings.isEmpty)
    #expect(state.lastSeen == [1: "t1"])
  }

  // MARK: Invalid tracks

  @Test func invalidTrackIsLeftOutAndReportedOnce() {
    var state = ArchiveState()
    let first = state.apply(
      snapshot("t1", [track(id: 1, playCount: 3, playDate: Self.mar1, year: 0)]))
    #expect(first.catalog.songs.isEmpty)
    #expect(first.plays.isEmpty)
    #expect(first.added.isEmpty)
    #expect(first.findings.map(\.code) == ["invalidTrack"])
    let second = state.apply(
      snapshot("t2", [track(id: 1, playCount: 4, playDate: Self.mar9, year: 0)]))
    #expect(second.findings.isEmpty)
    #expect(state.lastSeen[1] == nil)
  }

  @Test func invalidNumberTakesTheNewestValidValue() {
    var state = ArchiveState()
    _ = state.apply(snapshot("t1", [track(id: 1, year: 1999)]))
    let changes = state.apply(snapshot("t2", [track(id: 1, year: 0)]))
    #expect(changes.catalog.songs.first?.year == 1999)
    #expect(changes.findings.isEmpty)
  }

  @Test func numbersThatWereValidInDifferentSnapshotsAreCombined() {
    var state = ArchiveState()
    let first = state.apply(snapshot("t1", [track(id: 1, trackCount: nil, year: 1999)]))
    #expect(first.catalog.songs.isEmpty)
    let second = state.apply(snapshot("t2", [track(id: 1, trackCount: 9, year: 0)]))
    #expect(second.catalog.songs.first?.year == 1999)
    #expect(second.catalog.albums.first?.identity.trackCount == 9)
  }

  @Test func invalidTrackThatIsFixedGetsItsHistoryFolded() {
    var state = ArchiveState()
    let first = state.apply(
      snapshot(
        "t1",
        [
          track(
            id: 1, dateAdded: "2019-01-01T00:00:01Z", releaseDate: "2001-02-03T04:05:06Z",
            playCount: 5, playDate: Self.feb3, year: 0)
        ]))
    #expect(first.plays.isEmpty)
    #expect(first.pending[1]?.observations.count == 1)
    _ = state.apply(
      snapshot("t2", [track(id: 1, playCount: 6, playDate: Self.mar1, year: 0)]))
    // Fixed in Music, and the older snapshots are still as they were.
    let fixed = state.apply(
      snapshot(
        "t3", [track(id: 1, dateAdded: "2021-01-01T00:07:01Z", playCount: 7, playDate: Self.mar9)]))
    #expect(
      fixed.plays == [
        PlayRow(persistentID: 1, date: Self.feb3, delta: 5, count: 5, tag: "t1"),
        PlayRow(persistentID: 1, date: Self.mar1, delta: 1, count: 6, tag: "t2"),
        PlayRow(persistentID: 1, date: Self.mar9, delta: 1, count: 7, tag: "t3"),
      ])
    #expect(fixed.playStates == [1: PlayState(seenCount: 7, seenDate: Self.mar9)])
    // The first dates are the first the track had.
    #expect(fixed.added == [DateRow(persistentID: 1, date: "2019-01-01T00:00:01Z")])
    #expect(fixed.released == [DateRow(persistentID: 1, date: "2001-02-03T04:05:06Z")])
    #expect(fixed.findings.map(\.code) == ["dateAddedChanged"])
    #expect(fixed.pending.isEmpty)
    #expect(state.pending.isEmpty)
  }

  @Test func whatAnInvalidTrackShowsIsKeptOnlyWhenItChanges() {
    var state = ArchiveState()
    // Nothing is shown yet.
    _ = state.apply(snapshot("t1", [track(id: 1, year: 0)]))
    #expect(state.pending[1]?.observations.isEmpty == true)
    _ = state.apply(snapshot("t2", [track(id: 1, playCount: 5, playDate: Self.feb3, year: 0)]))
    _ = state.apply(snapshot("t3", [track(id: 1, playCount: 5, playDate: Self.feb3, year: 0)]))
    _ = state.apply(snapshot("t4", [track(id: 1, playCount: 6, playDate: Self.mar1, year: 0)]))
    #expect(
      state.pending[1]?.observations == [
        PendingTrack.Observation(tag: "t2", count: 5, date: Self.feb3),
        PendingTrack.Observation(tag: "t4", count: 6, date: Self.mar1),
      ])
  }

  @Test func replayedObservationsKeepTheirOwnTags() {
    var state = ArchiveState()
    // No play date at first, then one.
    _ = state.apply(snapshot("t1", [track(id: 1, playCount: 5, playDate: nil, year: 0)]))
    _ = state.apply(snapshot("t2", [track(id: 1, playCount: 5, playDate: Self.feb3, year: 0)]))
    let fixed = state.apply(snapshot("t3", [track(id: 1, playCount: 5, playDate: Self.feb3)]))
    #expect(
      fixed.plays == [PlayRow(persistentID: 1, date: Self.feb3, delta: 5, count: 5, tag: "t2")])
    let noPlayDate = fixed.findings.filter { $0.code == "noPlayDate" }
    #expect(noPlayDate.map(\.tag) == ["t1"])
  }

  @Test func invalidTrackWithNoFixKeepsWhatItShowedAndAddsNoPlays() {
    var state = ArchiveState()
    let changes = state.apply(
      snapshot("t1", [track(id: 1, playCount: 5, playDate: Self.feb3, year: 0)]))
    #expect(changes.plays.isEmpty)
    #expect(changes.playStates.isEmpty)
    #expect(changes.pending.keys.sorted() == [1])
    #expect(state.playStates.isEmpty)
  }

  // MARK: Findings

  @Test func repeatedSongFindingIsWrittenOnce() {
    var state = ArchiveState()
    _ = state.apply(snapshot("t1", [track(id: 1, playCount: 40, playDate: Self.mar1)]))
    let second = state.apply(snapshot("t2", [track(id: 1, playCount: 43, playDate: nil)]))
    #expect(second.findings.map(\.code) == ["countUpDateNotForward"])
    #expect(second.findings.first?.tag == "t2")
    let third = state.apply(snapshot("t3", [track(id: 1, playCount: 43, playDate: nil)]))
    #expect(third.findings.isEmpty)
    // A different observation is a new finding.
    let fourth = state.apply(snapshot("t4", [track(id: 1, playCount: 44, playDate: nil)]))
    #expect(fourth.findings.map(\.code) == ["countUpDateNotForward"])
    // And the baseline did not move, so a good observation counts all the plays.
    let fifth = state.apply(snapshot("t5", [track(id: 1, playCount: 44, playDate: Self.mar12)]))
    #expect(fifth.plays.map(\.delta) == [4])
  }

  @Test func playFindingIsNotWrittenAgainWhenItsDatesMovedByWholeHours() {
    var state = ArchiveState()
    func dateBackward(_ tag: String, _ date: String) -> Int {
      state.apply(snapshot(tag, [track(id: 1, playCount: 12, playDate: date)])).findings
        .filter { $0.code == "dateBackward" }.count
    }
    // The count dropped, and then the date is back while the count is the same.
    _ = state.apply(snapshot("t1", [track(id: 1, playCount: 13, playDate: Self.mar9)]))
    _ = state.apply(snapshot("t2", [track(id: 1, playCount: 12, playDate: Self.feb3)]))
    #expect(dateBackward("t3", "2026-02-03T11:11:12Z") == 1)
    // The same date, an hour later, is not new.
    #expect(dateBackward("t4", "2026-02-03T12:11:12Z") == 0)
    // A date that moved further is.
    #expect(dateBackward("t5", Self.mar1) == 1)
  }

  // MARK: Successors

  @Test func songThatIsGoneContinuesInTheSongThatReplacesIt() {
    var state = ArchiveState()
    _ = state.apply(snapshot("t1", [track(id: 1, playCount: 3, playDate: Self.mar1)]))
    _ = state.apply(snapshot("t2", [track(id: 9, name: "Other")]))
    let third = state.apply(snapshot("t3", [track(id: 2)]))
    #expect(
      third.successors == [SuccessorRow(persistentID: 1, successor: 2, tag: "t3", carried: 3)])
    #expect(
      third.plays == [PlayRow(persistentID: 2, date: Self.mar1, delta: 3, count: 3, tag: "t3")])
    let fourth = state.apply(snapshot("t4", [track(id: 2, playCount: 2, playDate: Self.mar9)]))
    #expect(fourth.plays.map(\.count) == [5])
    // It is linked once.
    #expect(
      state.apply(snapshot("t5", [track(id: 2, playCount: 2, playDate: Self.mar9)])).successors
        .isEmpty)
  }

  @Test func songWhosePlaysAreACopyOfTheSuccessorsAddsNone() {
    var state = ArchiveState()
    // Both are in the library, and both have the play at mar9.
    _ = state.apply(
      snapshot(
        "t1",
        [
          track(id: 1, playCount: 2, playDate: Self.mar9),
          track(id: 2, playCount: 3, playDate: Self.mar9),
        ]))
    let second = state.apply(snapshot("t2", [track(id: 2, playCount: 3, playDate: Self.mar9)]))
    #expect(
      second.successors == [SuccessorRow(persistentID: 1, successor: 2, tag: "t2", carried: 0)])
    #expect(second.plays.isEmpty)
  }

  @Test func trackWithMoreThanOneSongInTheLibraryIsNotLinked() {
    var state = ArchiveState()
    _ = state.apply(snapshot("t1", [track(id: 1, playCount: 2, playDate: Self.mar1)]))
    let second = state.apply(
      snapshot(
        "t2",
        [
          track(id: 2, playCount: 3, playDate: Self.mar9),
          track(id: 3, playCount: 1, playDate: Self.mar12),
        ]))
    #expect(second.successors.isEmpty)
    // One is removed, and then the other is the newest.
    let third = state.apply(snapshot("t3", [track(id: 3, playCount: 1, playDate: Self.mar12)]))
    #expect(Set(third.successors.map(\.persistentID)) == [1, 2])
    #expect(third.successors.allSatisfy { $0.successor == 3 })
    #expect(third.plays.map(\.delta).sorted() == [2, 3])
  }

  @Test func songsWithDifferentTracksAreNotLinked() {
    var state = ArchiveState()
    _ = state.apply(snapshot("t1", [track(id: 1, name: "One")]))
    #expect(state.apply(snapshot("t2", [track(id: 2, name: "Two")])).successors.isEmpty)
  }

  @Test func accentsInADecomposedFormAreTheSameTrack() {
    var state = ArchiveState()
    _ = state.apply(snapshot("t1", [track(id: 1, name: "Gholu\u{308}")]))
    let second = state.apply(snapshot("t2", [track(id: 2, name: "Ghol\u{FC}")]))
    #expect(second.successors.map(\.persistentID) == [1])
  }

  @Test func playBeforeTheDateAddedIsAFindingOnce() {
    var state = ArchiveState()
    func found(_ tag: String, _ tracks: [Track]) -> [String] {
      state.apply(snapshot(tag, tracks)).findings.filter { $0.code == "playBeforeAdded" }
        .map(\.detail)
    }
    let added = "2026-04-01T10:00:00Z"
    #expect(
      found("t1", [track(id: 1, dateAdded: added, playCount: 2, playDate: Self.mar1)]) == [
        "play at \(Self.mar1), added \(added)"
      ])
    // Later plays that are before it are not another finding.
    #expect(
      found("t2", [track(id: 1, dateAdded: added, playCount: 3, playDate: Self.mar9)]).isEmpty)
    #expect(
      found("t3", [track(id: 1, dateAdded: added, playCount: 4, playDate: Self.mar12)]).isEmpty)
  }

  @Test func playLessThanADayBeforeTheDateAddedIsNotAFinding() {
    var state = ArchiveState()
    let changes = state.apply(
      snapshot(
        "t1",
        [track(id: 1, dateAdded: "2026-03-01T22:21:22Z", playCount: 1, playDate: Self.mar1)]))
    #expect(changes.findings.filter { $0.code == "playBeforeAdded" }.isEmpty)
  }

  @Test func playsThatAreCarriedToASuccessorCanBeBeforeItsDateAdded() {
    var state = ArchiveState()
    _ = state.apply(snapshot("t1", [track(id: 1, playCount: 3, playDate: Self.mar1)]))
    let second = state.apply(
      snapshot("t2", [track(id: 2, dateAdded: "2026-06-01T10:00:00Z")]))
    #expect(second.findings.filter { $0.code == "playBeforeAdded" }.map(\.persistentID) == [2])
  }

  @Test func findingsWithDifferentCodesDoNotHideEachOther() {
    var state = ArchiveState()
    func tracks() -> [Track] {
      [track(id: 1, dateAdded: "2021-06-01T00:07:01Z", playCount: 8, playDate: nil)]
    }
    _ = state.apply(
      snapshot(
        "t1", [track(id: 1, dateAdded: "2020-01-01T00:00:01Z", playCount: 5, playDate: Self.mar1)]))
    // Two findings that go on in every later snapshot are each written once.
    let second = state.apply(snapshot("t2", tracks()))
    #expect(Set(second.findings.map(\.code)) == ["dateAddedChanged", "countUpDateNotForward"])
    let third = state.apply(snapshot("t3", tracks()))
    #expect(third.findings.isEmpty)
  }

  @Test func findingNotAboutASongIsWrittenOncePerRun() {
    var state = ArchiveState()
    func tracks(filled: Bool) -> [Track] {
      [
        track(id: 1, artist: "A", sortArtist: filled ? "A, The" : nil),
        track(id: 2, artist: "A", sortArtist: "A, The"),
      ]
    }
    let first = state.apply(snapshot("t1", tracks(filled: false)))
    #expect(first.findings.map(\.code) == ["sortNameFilled"])
    #expect(first.findings.first?.persistentID == nil)
    let second = state.apply(snapshot("t2", tracks(filled: false)))
    #expect(second.findings.isEmpty)
    // Fixed in Music.
    let fixed = state.apply(snapshot("t3", tracks(filled: true)))
    #expect(fixed.findings.isEmpty)
    // And broken again, which is new.
    let again = state.apply(snapshot("t4", tracks(filled: false)))
    #expect(again.findings.map(\.code) == ["sortNameFilled"])
  }

  @Test func compilationWithNoAlbumArtistIsNotAFinding() {
    var state = ArchiveState()
    var one = track(id: 1, artist: "A")
    one.compilation = true
    one.albumArtist = nil
    var two = track(id: 2, name: "Other", artist: "B", trackNumber: 2)
    two.compilation = true
    two.albumArtist = nil
    #expect(state.apply(snapshot("t1", [one, two])).findings.isEmpty)
  }

  @Test func duplicateIDIsReportedAndOnePlayIsFolded() {
    var state = ArchiveState()
    let changes = state.apply(
      snapshot(
        "t1",
        [
          track(
            id: 1, name: "A", dateAdded: "2020-01-01T00:00:00Z", playCount: 2, playDate: Self.feb3),
          track(
            id: 1, name: "B", dateAdded: "2021-01-01T00:00:00Z", playCount: 9, playDate: Self.mar1),
        ]))
    #expect(changes.findings.map(\.code) == ["duplicatePersistentID"])
    #expect(changes.plays.map(\.count) == [2])
  }

  // MARK: Finding

  @Test func findingExposesTheTableColumns() {
    let play = PlayFinding(
      code: .countReset, before: PlayState(seenCount: 40, seenDate: Self.mar1),
      observation: PlayObservation(count: 3, date: Self.mar9), playsAdded: 3,
      after: PlayState(seenCount: 3, seenDate: Self.mar9))
    let finding = Finding.play(persistentID: 7, play)
    #expect(finding.persistentID == 7)
    #expect(finding.code == "countReset")
    #expect(finding.detail.contains("before=(40, \(Self.mar1))"))
    #expect(finding.detail.contains("observation=(3, \(Self.mar9))"))
    #expect(finding.detail.contains("playsAdded=3"))
    #expect(finding.detail.contains("after=(3, \(Self.mar9))"))
    #expect(!finding.detail.contains("tag"))
  }
}
