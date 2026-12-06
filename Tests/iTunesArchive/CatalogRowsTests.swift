//
//  CatalogRowsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/5/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct CatalogRowsTests {
  private func track(
    _ id: UInt, artist: String? = "Artist", albumArtist: String? = nil, album: String? = "Album",
    sortArtist: String? = nil, sortAlbumArtist: String? = nil, sortAlbum: String? = nil,
    compilation: Bool? = nil, trackCount: Int? = 5, discNumber: Int? = nil
  ) -> Track {
    Track(
      album: album, albumArtist: albumArtist, artist: artist, compilation: compilation,
      discNumber: discNumber, name: "Song \(id)", persistentID: id, sortAlbum: sortAlbum,
      sortAlbumArtist: sortAlbumArtist, sortArtist: sortArtist, trackCount: trackCount)
  }

  @Test func theRowsOfAnEmptySnapshotAreEmpty() {
    let rows = CatalogRows(tracks: [])
    #expect(rows.artists.isEmpty && rows.albums.isEmpty && rows.songs.isEmpty)
    #expect(rows.firstWithoutArtist == nil && rows.firstWithoutAlbumName == nil)
  }

  @Test func theSortNameOfAnArtistIsTheFirstOneItsTracksHave() {
    let rows = CatalogRows(
      tracks: [
        track(1, artist: "The B", sortArtist: nil), track(2, artist: "The B", sortArtist: "B, The"),
        track(3, artist: "The B", sortArtist: "Other"),
      ])
    #expect(rows.artists.map(\.name) == ["The B"])
    #expect(rows.artists.map(\.sortName) == ["B, The"])
  }

  @Test func anOwnerThatHasNoTracksOfItsOwnTakesTheMostCommonSortNameOfTheOwner() {
    let rows = CatalogRows(
      tracks: [
        track(1, artist: "A", albumArtist: "Z", sortArtist: "", sortAlbumArtist: "Zed"),
        track(2, artist: "A", albumArtist: "Z", sortArtist: "", sortAlbumArtist: "Zee"),
        track(3, artist: "A", albumArtist: "Z", sortArtist: "", sortAlbumArtist: "Zee"),
      ])
    #expect(rows.artists.map(\.name) == ["A", "Z"])
    #expect(rows.artists.map(\.sortName) == ["", "Zee"])
  }

  @Test func theSortNameOfAnAlbumIsTheMostCommonOneThatIsNotEmpty() {
    let rows = CatalogRows(
      tracks: [
        track(1, sortAlbum: nil), track(2, sortAlbum: "Beta"), track(3, sortAlbum: "Alpha"),
        track(4, sortAlbum: "Alpha"), track(5, sortAlbum: "Beta"),
      ])
    #expect(rows.albums.count == 1)
    // Two each, and then the first alphabetically.
    #expect(rows.albums[0].sortName == "Alpha")
  }

  @Test func aTrackWithNoArtistIsTheFirstOneWithoutAnArtist() {
    let rows = CatalogRows(
      tracks: [track(1), track(2, artist: nil, album: nil), track(3, artist: nil)])
    #expect(rows.firstWithoutArtist == 2)
    #expect(rows.artists.isEmpty && rows.albums.isEmpty && rows.songs.isEmpty)
  }

  @Test func aTrackWithNoAlbumNameIsTheFirstOneWithoutOne() {
    let rows = CatalogRows(tracks: [track(1), track(2, album: ""), track(3, album: nil)])
    #expect(rows.firstWithoutArtist == nil)
    #expect(rows.firstWithoutAlbumName == 2)
    #expect(rows.artists.map(\.name) == ["Artist"])
    #expect(rows.albums.isEmpty && rows.songs.isEmpty)
  }

  // "Café" can be written with one character for the "é" or with an "e" and an accent. They are
  // the same name to a `String`, so they are one artist, as they are in the tables.
  @Test func namesThatAreEqualAsStringsAreOneArtist() {
    let rows = CatalogRows(
      tracks: [
        track(1, artist: "Caf\u{E9}"), track(2, artist: "Cafe\u{301}"), track(3, artist: "Other"),
      ])
    #expect(rows.artists.count == 2)
    #expect(rows.songs.map(\.artistIndex)[0] == rows.songs.map(\.artistIndex)[1])
  }

  private struct Random {
    var state: UInt64
    mutating func next(_ bound: Int) -> Int {
      state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return Int((state >> 33) % UInt64(bound))
    }
  }

  // What the rows have to be for any snapshot: in order, with no repeats, and each song pointing
  // at the artist and the album its track has.
  @Test func theRowsAreInOrderAndEachSongPointsAtItsOwnArtistAndAlbum() {
    let artists: [String?] = ["A", "B", "Ünï", "The C", ""]
    let albumArtists: [String?] = [nil, nil, "Various Artists", "A", "Z", ""]
    let albums = ["X", "Y", "Live", "Live (Deluxe)", "x"]
    var random = Random(state: 99)
    for round in 1...25 {
      let tracks = (0..<(20 * round)).map { index in
        track(
          UInt(1000 + index), artist: artists[random.next(artists.count)],
          albumArtist: albumArtists[random.next(albumArtists.count)],
          album: albums[random.next(albums.count)], sortArtist: random.next(2) == 0 ? "s" : nil,
          sortAlbumArtist: random.next(2) == 0 ? "sa" : nil,
          sortAlbum: random.next(3) == 0 ? "sl" : nil,
          compilation: [nil, false, true][random.next(3)],
          trackCount: random.next(3) + 1, discNumber: random.next(3))
      }
      let rows = CatalogRows(tracks: tracks)
      let sole = SoleArtistCompilations(tracks)
      #expect(rows.songs.count == tracks.count)
      #expect(rows.artists.map(\.name) == rows.artists.map(\.name).sorted())
      #expect(Set(rows.artists.map(\.name)).count == rows.artists.count)
      #expect(Set(rows.albums.map(\.identity)).count == rows.albums.count)
      for (song, track) in zip(rows.songs, tracks) {
        #expect(song.persistentID == track.persistentID)
        #expect(rows.artists[song.artistIndex].name == track.artistName?.name)
        #expect(rows.albums[song.albumIndex].identity == track.albumIdentity(sole))
        #expect(
          rows.artists[rows.albums[song.albumIndex].ownerIndex].name
            == track.albumIdentity(sole).owner)
        #expect(song.name == track.songName.name && song.sortName == track.songName.sorted)
      }
      let order = rows.albums.map(\.identity)
      #expect(
        order.map { [$0.owner, $0.name] }
          == order.sorted {
            ($0.owner, $0.name, $0.discNumber, $0.trackCount, $0.discCount, $0.compilation ? 1 : 0)
              < (
                $1.owner, $1.name, $1.discNumber, $1.trackCount, $1.discCount,
                $1.compilation ? 1 : 0
              )
          }.map { [$0.owner, $0.name] })
    }
  }
}
