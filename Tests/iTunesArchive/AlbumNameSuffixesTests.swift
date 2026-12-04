//
//  AlbumNameSuffixesTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/3/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct AlbumNameSuffixesTests {
  @Test func aDiscMarkerAtTheEndIsTakenOff() {
    var suffixes = AlbumNameSuffixes()
    for (name, expected) in [
      ("Live [Disc 1]", "Live"), ("Live (CD 2)", "Live"), ("Live (Disc 1 of 2)", "Live"),
      ("Live - Disc One", "Live"), ("Live: disc 2", "Live"), ("Live, Disk 3", "Live"),
      ("Live (DISC TWO)", "Live"),
    ] {
      let result = suffixes.withoutDiscMarker(name)
      #expect(result.name == expected, "\(name)")
      #expect(result.hadMarker, "\(name)")
    }
  }

  @Test func aNameWithNoMarkerIsLeftAsItIs() {
    var suffixes = AlbumNameSuffixes()
    for name in ["Live", "Disc Jockey", "Compact Disc 2 Remix", "Live (Alternate)", "", "Jay-Z"] {
      let result = suffixes.withoutDiscMarker(name)
      #expect(result.name == name, "\(name)")
      #expect(!result.hadMarker, "\(name)")
    }
  }

  @Test func everySuffixIsTakenOffButNotTheWholeName() {
    var suffixes = AlbumNameSuffixes()
    #expect(suffixes.withoutSuffixes("Live [Disc 1] [Bonus]") == "Live")
    #expect(suffixes.withoutSuffixes("Fade (Bonus)") == "Fade")
    #expect(suffixes.withoutSuffixes("Grand Bargain! - Single") == "Grand Bargain!")
    #expect(suffixes.withoutSuffixes("(Live)") == "(Live)")
    #expect(suffixes.withoutSuffixes("Jay-Z") == "Jay-Z")
    #expect(suffixes.withoutSuffixes("") == "")
  }

  @Test func askingAgainGivesTheSameAnswer() {
    var suffixes = AlbumNameSuffixes()
    let first = suffixes.withoutDiscMarker("Live [Disc 1]")
    let second = suffixes.withoutDiscMarker("Live [Disc 1]")
    #expect(first.name == second.name && first.hadMarker == second.hadMarker)
    #expect(suffixes.withoutSuffixes("Fade (Bonus)") == suffixes.withoutSuffixes("Fade (Bonus)"))
  }
}
