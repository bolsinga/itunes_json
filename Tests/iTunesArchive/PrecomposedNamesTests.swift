//
//  PrecomposedNamesTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/29/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct PrecomposedNamesTests {
  // The same text, with the accent as a combining character and as one character.
  private let decomposed = "Cafe\u{0301} Tacvba"
  private let precomposed = "Caf\u{00E9} Tacvba"

  private func scalars(_ string: String?) -> [UInt32]? {
    string.map { $0.unicodeScalars.map(\.value) }
  }

  @Test func theNamesThatThingsAreJoinedByArePrecomposed() {
    let track = Track(
      album: decomposed, albumArtist: decomposed, artist: decomposed, name: decomposed,
      persistentID: 1
    ).namesPrecomposed
    for value in [track.album, track.albumArtist, track.artist, track.name] {
      #expect(scalars(value) == scalars(precomposed))
    }
  }

  @Test func everythingElseIsLeftAsItIs() {
    let track = Track(
      album: "Album", artist: "Artist", comments: decomposed, composer: decomposed,
      genre: decomposed, location: "file:///Users/x/\(decomposed).m4a", name: "Song",
      persistentID: 1, sortAlbum: decomposed, sortArtist: decomposed, sortName: decomposed)
    let result = track.namesPrecomposed
    for (before, after) in [
      (track.comments, result.comments), (track.composer, result.composer),
      (track.genre, result.genre), (track.location, result.location),
      (track.sortAlbum, result.sortAlbum), (track.sortArtist, result.sortArtist),
      (track.sortName, result.sortName),
    ] {
      #expect(scalars(before) == scalars(after))
    }
  }

  @Test func namesThatAreAlreadyPrecomposedOrPlainAreNotChanged() {
    let track = Track(album: "Plain", artist: precomposed, name: precomposed, persistentID: 1)
    let result = track.namesPrecomposed
    #expect(scalars(result.name) == scalars(precomposed))
    #expect(scalars(result.album) == scalars("Plain"))
    #expect(result.albumArtist == nil)
    // And doing it again changes nothing.
    #expect(scalars(result.namesPrecomposed.name) == scalars(precomposed))
  }

  @Test func ligaturesAreNotCompatibilityNormalized() {
    // NFKC would turn the ligature into two letters. This must not.
    #expect(scalars("\u{FB01}le".precomposed) == scalars("\u{FB01}le"))
  }
}
