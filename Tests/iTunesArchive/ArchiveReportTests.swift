//
//  ArchiveReportTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/28/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ArchiveReportTests {
  private func track(
    id: UInt, name: String = "Song", album: String = "Album", albumArtist: String? = nil,
    artist: String? = "Artist", compilation: Bool? = nil,
    dateAdded: String? = "2020-01-01T00:00:00Z",
    playCount: Int? = nil, podcast: Bool? = nil, size: UInt64? = 100, sortArtist: String? = nil,
    trackCount: Int? = 2, trackNumber: Int? = 1,
    year: Int? = 2000
  ) -> Track {
    Track(
      album: album, albumArtist: albumArtist, artist: artist, compilation: compilation,
      dateAdded: dateAdded, name: name, persistentID: id, playCount: playCount, podcast: podcast,
      size: size,
      sortArtist: sortArtist, totalTime: 1000, trackCount: trackCount, trackNumber: trackNumber,
      year: year)
  }

  private func section(_ report: ArchiveReport, _ title: String) -> [String] {
    report.sections.first { $0.title.hasPrefix(title) }?.lines ?? ["no section \(title)"]
  }

  @Test func aCleanSnapshotHasNothingToFix() {
    let report = ArchiveReport(
      tag: "t", tracks: [track(id: 1), track(id: 2, name: "Other", trackNumber: 2)])
    #expect(report.trackCount == 2)
    #expect(report.sections.allSatisfy { $0.lines.isEmpty })
    #expect(report.text.contains("Snapshot t: 2 music tracks."))
    #expect(report.text.contains("Albums that split into several albums: none"))
  }

  @Test func tracksThatAreNotMusicAreNotCounted() {
    let report = ArchiveReport(tag: "t", tracks: [track(id: 1), track(id: 2, podcast: true)])
    #expect(report.trackCount == 1)
  }

  @Test func invalidTracksAreGroupedByAlbum() {
    let report = ArchiveReport(
      tag: "t",
      tracks: [
        track(id: 1, album: "Comp", artist: "A", year: 0),
        track(id: 2, album: "Comp", artist: "B", year: 0),
        track(id: 3, album: "Solo", artist: "C", trackCount: nil),
        track(id: 4, album: "Fine", artist: "D"),
      ])
    #expect(
      section(report, "Tracks with no")
        == [
          "3 track(s) in 2 group(s)", "2  2 artists — Comp (no year)",
          "1  C — Solo (no track count)",
        ]
    )
  }

  @Test func duplicatePersistentIDIsListed() {
    let report = ArchiveReport(
      tag: "t",
      tracks: [
        track(id: 7, name: "One", dateAdded: "2019-01-01T00:00:00Z"),
        track(id: 7, name: "Two", dateAdded: "2021-01-01T00:00:00Z"),
      ])
    let lines = section(report, "Persistent IDs")
    #expect(lines.count == 1)
    #expect(lines[0].hasPrefix("7: dropped"))
  }

  @Test func trackInTheLibraryTwiceIsListedWithEachEntry() {
    let decomposed = "Cafe\u{0301}"
    let precomposed = "Caf\u{00E9}"
    let report = ArchiveReport(
      tag: "t",
      tracks: [
        track(id: 1, name: decomposed, playCount: 20),
        track(id: 2, name: precomposed, playCount: 3),
        // Not the same track: another track number, another album, another artist.
        track(id: 3, name: "Other"), track(id: 4, name: "Other", album: "Elsewhere"),
        track(id: 5, name: "Other", artist: "Someone"),
      ])
    let lines = section(report, "Tracks that are in the library more than once")
    #expect(lines.count == 4)
    #expect(lines[0] == "1 track(s)")
    #expect(lines[1].hasPrefix("Artist — Album — Caf"))
    #expect(lines[2].hasPrefix("  1: 20 plays, added 2020-01-01T00:00:00Z"))
    #expect(lines[3].hasPrefix("  2: 3 plays"))
  }

  @Test func splitAlbumNamesTheTracksThatAreNotLikeTheRest() {
    let report = ArchiveReport(
      tag: "t",
      tracks: [
        track(id: 1, name: "One", album: "Split", trackCount: 3),
        track(id: 2, name: "Two", album: "Split", trackCount: 3),
        track(id: 3, name: "Odd", album: "Split", trackCount: 1),
      ])
    let lines = section(report, "Albums that split")
    #expect(lines.count == 2)
    #expect(lines[0].hasPrefix("album=Split discNumber=1 reasons=sameOwnerDiffers"))
    #expect(lines[1] == "  \"Odd\" by Artist [3]")
  }

  @Test func songsWithTheSameTrackNumberAreListedUnlessTheyHaveTheSameName() {
    let report = ArchiveReport(
      tag: "t",
      tracks: [
        track(id: 1, name: "One", album: "Box", trackNumber: 3),
        track(id: 2, name: "Two", album: "Box", trackNumber: 3),
        // The same track under two IDs is not this.
        track(id: 3, name: "Same", album: "Box", trackNumber: 4),
        track(id: 4, name: "Same", album: "Box", trackNumber: 4),
      ])
    let lines = section(report, "Songs of one album")
    #expect(
      lines == ["album=Box discNumber=1 trackNumber=3 songs=\"One\" [1], \"Two\" [2]"])
  }

  @Test func albumWhoseFlagAndOwnerDisagreeIsListed() {
    let report = ArchiveReport(
      tag: "t",
      tracks: [
        track(id: 1, album: "Box", albumArtist: "Various Artists", artist: "Band"),
        // A flag on the album of one artist is not listed.
        track(id: 2, album: "Hits", artist: "Band", compilation: true),
      ])
    let lines = section(report, "Albums whose compilation flag")
    #expect(lines.count == 1)
    #expect(lines[0].hasPrefix("album=Box discNumber=1 owner=Various Artists compilation=false"))
  }

  @Test func anAlbumArtistThatIsNotTheArtistOfTheSongsIsListed() {
    let report = ArchiveReport(
      tag: "t",
      tracks: [
        track(id: 1, album: "Single", albumArtist: "Wilco", artist: "Wilco w/ Fleet Foxes"),
        track(id: 2, name: "Fine", album: "Fine", albumArtist: "Same", artist: "Same"),
      ])
    let lines = section(report, "Albums whose album artist")
    #expect(lines.count == 1)
    #expect(lines[0].hasPrefix("album=Single discNumber=1 albumArtist=Wilco"))
    #expect(lines[0].contains("reason=songsHaveAnotherArtist"))
  }

  @Test func sortNamesThatAreOnSomeTracksAreListedIncludingInvalidTracks() {
    let report = ArchiveReport(
      tag: "t",
      tracks: [
        track(id: 1, artist: "X", sortArtist: "X, The"),
        track(id: 2, name: "Other", artist: "X", year: 0),
      ])
    let lines = section(report, "Artists with a sort name")
    #expect(lines.count == 1)
    #expect(lines[0].hasPrefix("sortNameFilled: artist \"X\""))
  }

  @Test func theFindingOfAnInvalidTrackSaysWhereToLookInMusic() {
    let reduction = CatalogReduction(
      iTunesArchive.Tag(
        tag: "t", item: [track(id: 1, name: "Name", album: "Album", artist: "Artist", year: 0)]))
    #expect(
      reduction.findings.map(\.detail) == ["\"Name\" by Artist on \"Album\" has no year"])
  }
}
