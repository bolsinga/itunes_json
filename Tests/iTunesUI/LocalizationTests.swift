//
//  LocalizationTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Testing

@testable import iTunesUI

/// The words of the window come from its String Catalog, in a locale (issue #1086).
struct LocalizationTests {
  private let english = Locale(identifier: "en_US")

  @Test func aCountHasThePluralOfItsNumber() {
    #expect(0.formatted(.songs.locale(english)) == "0 songs")
    #expect(1.formatted(.songs.locale(english)) == "1 song")
    #expect(2.formatted(.songs.locale(english)) == "2 songs")
    #expect(1_204.formatted(.songs.locale(english)) == "1,204 songs")
    #expect(1.formatted(.plays.locale(english)) == "1 play")
    #expect(1.formatted(.albums.locale(english)) == "1 album")
    #expect(1.formatted(.newArtists.locale(english)) == "1 new artist")
    #expect(3.formatted(.newArtists.locale(english)) == "3 new artists")
    #expect(1.formatted(.days.locale(english)) == "1 day")
    #expect(12.formatted(.days.locale(english)) == "12 days")
  }

  @Test func musicTimeIsWholeDaysAndHours() {
    #expect((76 * 3_600_000).formatted(.musicTime.locale(english)) == "3 days, 4 hours")
    #expect(3_599_999.formatted(.musicTime.locale(english)) == "0 hours")
  }

  @Test func theNumbersFollowTheLocale() {
    // There is no German in the catalog yet, so the words are English, and the number is German.
    #expect(1_204.formatted(.songs.locale(Locale(identifier: "de_DE"))) == "1.204 songs")
  }

  @Test func aMarkdownTableEscapesItsPipes() {
    var table = MarkdownTable(columns: [.init("Name"), .init("Plays", alignment: .trailing)])
    table.append(["AC|DC", "3"])
    #expect(table.lines == ["| Name | Plays |", "|---|---:|", "| AC\\|DC | 3 |"])
  }
}
