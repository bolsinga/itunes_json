//
//  CountsCommandTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation
import Testing

@testable import iTunes
@testable import iTunesArchive

struct CountsCommandTests {
  @Test func countsPrintEveryNumber() {
    #expect(
      ArchiveCounts(artists: 1, songs: 2, albums: 3, plays: 4).text
        == "1 artist(s), 3 album(s), 2 song(s), 4 play(s).")
  }
}
