//
//  RankedItemTextTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation
import Testing
import iTunesArchive

@testable import iTunes

struct RankedItemTextTests {
  @Test func aRankedItemPrintsItsArtistAndAlbum() {
    #expect(RankedItem(id: 1, rank: 1, title: "Song", plays: 3).text == "1. Song (3 play(s))")
    #expect(
      RankedItem(id: 1, rank: 2, title: "Song", artist: "A", album: "B", plays: 1).text
        == "2. Song — A — B (1 play(s))")
  }
}
