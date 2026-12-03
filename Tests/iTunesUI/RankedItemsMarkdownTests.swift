//
//  RankedItemsMarkdownTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

struct RankedItemsMarkdownTests {
  @Test func aSongHasItsArtistAndAlbum() {
    let items = [
      RankedItem(id: 1, rank: 1, title: "Song", artist: "Artist", album: "Album", plays: 12),
      RankedItem(id: 2, rank: 2, title: "Other", artist: "Artist", album: "Album", plays: 1),
    ]
    #expect(
      items.formatted(.markdown(title: "Top 25 songs of 2024"))
        == """
        # Top 25 songs of 2024

        1. Song, Artist, Album (12 plays)
        2. Other, Artist, Album (1 play)
        """)
  }

  @Test func anArtistHasOnlyItsName() {
    let items = [RankedItem(id: 1, rank: 1, title: "Artist", plays: 3)]
    #expect(
      items.formatted(.markdown(title: "Top 10 artists of all time"))
        == "# Top 10 artists of all time\n\n1. Artist (3 plays)")
  }

  @Test func noItemsIsOnlyTheTitle() {
    #expect(
      [RankedItem]().formatted(.markdown(title: "Top 10 albums of 2020"))
        == "# Top 10 albums of 2020")
  }

  @Test func theTitleNamesThePeriod() {
    #expect(
      TopListSelection(subject: .album, year: 0, limit: 10).title == "Top 10 albums of all time")
    #expect(
      TopListSelection(subject: .artist, year: 2024, limit: 25).title == "Top 25 artists of 2024")
  }
}
