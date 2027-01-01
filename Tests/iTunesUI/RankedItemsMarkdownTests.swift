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
  private let english = Locale(identifier: "en_US")

  @Test func aSongHasItsArtistAndAlbum() {
    let items = [
      RankedItem(
        id: 1, rank: 1, title: "Song", artist: "Artist", album: "Album", plays: 12,
        playTime: 3_725_000),
      RankedItem(
        id: 2, rank: 2, title: "Other", artist: "Artist", album: "Album", plays: 1, playTime: 59_000
      ),
    ]
    #expect(
      items.formatted(.markdown(title: "Top 25 songs of 2024", locale: english))
        == """
        # Top 25 songs of 2024

        1. Song, Artist, Album (12 plays, 1h 2m)
        2. Other, Artist, Album (1 play, 0m)
        """)
  }

  @Test func theAlbumsPlayedThroughHaveTheirTimesAndANote() {
    let items = [
      RankedItem(id: 1, rank: 1, title: "Album", artist: "Artist", plays: 3),
      RankedItem(id: 2, rank: 2, title: "Mix", plays: 1),
    ]
    #expect(
      items.formatted(
        .markdown(
          title: "Top 10 albums played through of 2026", note: "Some days.", playedThrough: true,
          locale: english))
          == """
          # Top 10 albums played through of 2026

          Some days.

          1. Album, Artist (played through 3 times)
          2. Mix (played through 1 time)
          """)
  }

  @Test func anArtistHasOnlyItsName() {
    let items = [RankedItem(id: 1, rank: 1, title: "Artist", plays: 3, playTime: 360_000_000)]
    #expect(
      items.formatted(.markdown(title: "Top 10 artists of all time", locale: english))
        == "# Top 10 artists of all time\n\n1. Artist (3 plays, 100h)")
  }

  @Test func theTitleNamesATimeRanking() {
    #expect(
      TopListSelection(subject: .song, measure: .time, year: 2024, limit: 10).title(
        locale: Locale(identifier: "en_US"))
        == "Top 10 songs by play time of 2024")
  }

  @Test func yearsAreATable() {
    let years = [
      YearPlays(year: 2023, plays: 0, playTime: 0, snapshots: 0),
      YearPlays(year: 2024, plays: 1500, playTime: 3_725_000, snapshots: 12),
    ]
    #expect(
      years.formatted(.markdown(title: "Plays per year", locale: english))
        == """
        # Plays per year

        | Year | Plays | Play time | Snapshots |
        |---:|---:|---:|---:|
        | 2023 | 0 | 0m | 0 |
        | 2024 | 1,500 | 1h 2m | 12 |
        """)
    #expect(
      [YearPlays]().formatted(.markdown(title: "Plays per year", locale: english))
        == "# Plays per year")
  }

  @Test func theSnapshotsAreLeftOutWhenTheyAreNotShown() {
    let years = [YearPlays(year: 2024, plays: 1500, playTime: 3_725_000, snapshots: 12)]
    #expect(
      years.formatted(.markdown(title: "Plays per year", locale: english, showsSnapshots: false))
        == """
        # Plays per year

        | Year | Plays | Play time |
        |---:|---:|---:|
        | 2024 | 1,500 | 1h 2m |
        """)
  }

  @Test func noItemsIsOnlyTheTitle() {
    #expect(
      [RankedItem]().formatted(.markdown(title: "Top 10 albums of 2020"))
        == "# Top 10 albums of 2020")
  }

  @Test func theTitleNamesThePeriod() {
    #expect(
      TopListSelection(subject: .album, year: 0, limit: 10).title(
        locale: Locale(identifier: "en_US")) == "Top 10 albums of all time")
    #expect(
      TopListSelection(subject: .artist, year: 2024, limit: 25).title(
        locale: Locale(identifier: "en_US")) == "Top 25 artists of 2024")
  }
}
