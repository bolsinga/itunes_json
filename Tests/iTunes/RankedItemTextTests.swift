//
//  RankedItemTextTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation
import Testing

@testable import iTunes
@testable import iTunesArchive

struct RankedItemTextTests {
  @Test func aYearPrintsItsPlaysAndTime() {
    #expect(
      YearPlays(year: 2024, plays: 12, playTime: 3_725_000, snapshots: 3).text(
        locale: Locale(identifier: "en_US"))
        == "2024: 12 play(s), 1h 2m, 3 snapshot(s)")
  }

  @Test func aRankedItemPrintsItsArtistAndAlbum() {
    let english = Locale(identifier: "en_US")
    #expect(
      RankedItem(id: 1, rank: 1, title: "Song", plays: 3, playTime: 600_000).text(locale: english)
        == "1. Song (3 play(s), 10m)")
    #expect(
      RankedItem(
        id: 1, rank: 2, title: "Song", artist: "A", album: "B", plays: 1, playTime: 3_725_000
      )
      .text(locale: english) == "2. Song — A — B (1 play(s), 1h 2m)")
  }
}
