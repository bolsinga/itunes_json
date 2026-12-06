//
//  AlbumArtistDifferencesTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/5/26.
//

import Testing

@testable import iTunesArchive

struct AlbumArtistDifferencesTests {
  private func track(
    _ id: UInt, album: String = "Album", albumArtist: String? = nil, artist: String,
    discNumber: Int? = nil
  ) -> Track {
    Track(
      album: album, albumArtist: albumArtist, artist: artist, discNumber: discNumber,
      name: "Song \(id)", persistentID: id, trackCount: 3)
  }

  @Test func anAlbumWhoseSongsAreByItsAlbumArtistHasNoDifference() {
    let tracks = [
      track(1, albumArtist: "Band", artist: "Band"), track(2, albumArtist: "Band", artist: "Band"),
    ]
    #expect(tracks.albumArtistDifferences.isEmpty)
  }

  @Test func anAlbumWithNoAlbumArtistIsOwnedByTheArtistOfItsSongs() {
    #expect([track(1, artist: "Band"), track(2, artist: "Band")].albumArtistDifferences.isEmpty)
  }

  @Test func songsByAnotherSingleArtistAreListed() {
    let tracks = [track(1, album: "Single", albumArtist: "Wilco", artist: "Wilco w/ Fleet Foxes")]
    #expect(
      tracks.albumArtistDifferences == [
        AlbumArtistDifference(
          album: "Single", discNumber: 1, albumArtist: "Wilco",
          reason: .songsHaveAnotherArtist, songArtists: ["Wilco w/ Fleet Foxes"], tracks: 1)
      ])
  }

  @Test func songsByAGuestAsWellAsTheAlbumArtistAreListed() {
    let tracks = [
      track(1, album: "Harmonizer", albumArtist: "Ty Segall", artist: "Ty Segall"),
      track(2, album: "Harmonizer", albumArtist: "Ty Segall", artist: "Ty Segall & Denée Segall"),
    ]
    let differences = tracks.albumArtistDifferences
    #expect(differences.map(\.reason) == [.songsHaveSeveralArtists])
    #expect(differences[0].songArtists == ["Ty Segall", "Ty Segall & Denée Segall"])
    #expect(differences[0].tracks == 2)
  }

  @Test func eachDiscIsListedByItself() {
    let tracks = [
      track(1, album: "Box", albumArtist: "A & B", artist: "B & A", discNumber: 2),
      track(2, album: "Box", albumArtist: "A & B", artist: "B & A", discNumber: 1),
    ]
    #expect(tracks.albumArtistDifferences.map(\.discNumber) == [1, 2])
  }

  @Test func anAlbumOwnedByVariousArtistsIsForTheCompilationFlagAndIsNotListed() {
    let tracks = [
      track(1, albumArtist: "Various Artists", artist: "One"),
      track(2, albumArtist: "Various Artists", artist: "Two"),
    ]
    #expect(tracks.albumArtistDifferences.isEmpty)
  }

  @Test func theDetailSaysWhatToLookAtInMusic() {
    let tracks = [track(1, album: "Single", albumArtist: "Wilco", artist: "Wilco w/ Fleet Foxes")]
    #expect(
      tracks.albumArtistDifferences.map(\.detail) == [
        "album=Single discNumber=1 albumArtist=Wilco reason=songsHaveAnotherArtist songArtists=1 tracks=1 artists=Wilco w/ Fleet Foxes"
      ])
  }

  @Test func manyArtistsAreCutShort() {
    let tracks = (1...8).map { track(UInt($0), albumArtist: "Owner", artist: "Artist \($0)") }
    let detail = tracks.albumArtistDifferences[0].detail
    #expect(
      detail.hasSuffix("artists=Artist 1 | Artist 2 | Artist 3 | Artist 4 | Artist 5 | and 3 more"))
  }
}
