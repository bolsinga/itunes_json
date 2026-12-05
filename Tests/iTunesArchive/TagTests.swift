//
//  TagTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/5/24.
//

import Testing

@testable import iTunesArchive

extension String {
  var tagPrefixAndStamp: (String, String)? {
    TagParser().tagPrefixAndStamp(self)
  }

  var tagVersion: (String, Int)? {
    TagParser().tagVersion(self)
  }

  var structuredTag: StructuredTag? {
    TagParser().structuredTag(self)
  }
}

struct TagTests {
  @Test func test_StandardFormat() throws {
    #expect(try #require("ZZZ-2024-10-25".tagPrefixAndStamp) == ("ZZZ", "2024-10-25"))
  }

  @Test func test_VersionFormat() throws {
    #expect(try #require("ZZZ-2024-10-25.01".tagPrefixAndStamp) == ("ZZZ", "2024-10-25.01"))
  }

  @Test func test_EmptyFormat() throws {
    #expect("ZZZ-2024-10-25-empty".tagPrefixAndStamp == nil)
  }

  @Test func test_VersionEmptyFormat() throws {
    #expect("ZZZ-2024-10-25.02-empty".tagPrefixAndStamp == nil)
  }

  @Test func test_RandomFormat() throws {
    #expect("ZZZ-2024".tagPrefixAndStamp == nil)
    #expect("ZZZ.2024".tagPrefixAndStamp == nil)
    #expect("ZZZ-2024-10".tagPrefixAndStamp == nil)
    #expect("ZZZ.2024.10".tagPrefixAndStamp == nil)
    #expect("ZZZ-2024-10.25".tagPrefixAndStamp == nil)
    #expect("ZZZ-2024.10.25".tagPrefixAndStamp == nil)
  }

  @Test func test_EmbeddedHyphen() throws {
    #expect(try #require("ZZZ-A-2024-10-25".tagPrefixAndStamp) == ("ZZZ-A", "2024-10-25"))
    #expect(try #require("ZZZ-A-2024-10-25.01".tagPrefixAndStamp) == ("ZZZ-A", "2024-10-25.01"))
    #expect("ZZZ-A-2024-10-25-empty".tagPrefixAndStamp == nil)
  }

  @Test func test_EmbeddedPeriod() throws {
    #expect(try #require("ZZZ.A-2024-10-25".tagPrefixAndStamp) == ("ZZZ.A", "2024-10-25"))
    #expect(try #require("ZZZ.A-2024-10-25.01".tagPrefixAndStamp) == ("ZZZ.A", "2024-10-25.01"))
    #expect("ZZZ.A-2024-10-25-empty".tagPrefixAndStamp == nil)
  }

  @Test func test_MultipleEmbeddedHyphen() throws {
    #expect(try #require("ZZZ-A-B-2024-10-25".tagPrefixAndStamp) == ("ZZZ-A-B", "2024-10-25"))
    #expect(
      try #require("ZZZ-A-B-2024-10-25.01".tagPrefixAndStamp) == ("ZZZ-A-B", "2024-10-25.01"))
    #expect("ZZZ-A-B-2024-10-25-empty".tagPrefixAndStamp == nil)
  }

  @Test func test_MultipleEmbeddedPeriod() throws {
    #expect(try #require("ZZZ.A.B-2024-10-25".tagPrefixAndStamp) == ("ZZZ.A.B", "2024-10-25"))
    #expect(
      try #require("ZZZ.A.B-2024-10-25.01".tagPrefixAndStamp) == ("ZZZ.A.B", "2024-10-25.01"))
    #expect("ZZZ.A.B-2024-10-25-empty".tagPrefixAndStamp == nil)
  }

  @Test func leadingHyphen() throws {
    #expect(try #require("-ZZZ-2024-10-25".tagPrefixAndStamp) == ("-ZZZ", "2024-10-25"))
    #expect(try #require("-ZZZ-2024-10-25.01".tagPrefixAndStamp) == ("-ZZZ", "2024-10-25.01"))
    #expect("-ZZZ-2024-10-25-empty".tagPrefixAndStamp == nil)
  }

  @Test func doubleTrailingHyphen() throws {
    #expect(try #require("ZZZ--2024-10-25".tagPrefixAndStamp) == ("ZZZ-", "2024-10-25"))
    #expect(try #require("ZZZ--2024-10-25.01".tagPrefixAndStamp) == ("ZZZ-", "2024-10-25.01"))
    #expect("ZZZ--2024-10-25-empty".tagPrefixAndStamp == nil)
  }

  @Test func tripleTrailingHyphen() throws {
    #expect(try #require("ZZZ---2024-10-25".tagPrefixAndStamp) == ("ZZZ--", "2024-10-25"))
    #expect(try #require("ZZZ---2024-10-25.01".tagPrefixAndStamp) == ("ZZZ--", "2024-10-25.01"))
    #expect("ZZZ---2024-10-25-empty".tagPrefixAndStamp == nil)
  }

  @Test func leadingPeriod() throws {
    #expect(try #require(".ZZZ-2024-10-25".tagPrefixAndStamp) == (".ZZZ", "2024-10-25"))
    #expect(try #require(".ZZZ-2024-10-25.01".tagPrefixAndStamp) == (".ZZZ", "2024-10-25.01"))
    #expect(".ZZZ-2024-10-25-empty".tagPrefixAndStamp == nil)
  }

  @Test func doubleTrailingPeriod() throws {
    #expect(try #require("ZZZ..-2024-10-25".tagPrefixAndStamp) == ("ZZZ..", "2024-10-25"))
    #expect(try #require("ZZZ..-2024-10-25.01".tagPrefixAndStamp) == ("ZZZ..", "2024-10-25.01"))
    #expect("ZZZ..-2024-10-25-empty".tagPrefixAndStamp == nil)
  }

  @Test func weirdPrefixes() throws {
    #expect(try #require(".-2024-10-25".tagPrefixAndStamp) == (".", "2024-10-25"))
    #expect(try #require("..-2024-10-25".tagPrefixAndStamp) == ("..", "2024-10-25"))
    #expect(try #require("--2024-10-25.01".tagPrefixAndStamp) == ("-", "2024-10-25.01"))
    #expect(try #require("---2024-10-25.01".tagPrefixAndStamp) == ("--", "2024-10-25.01"))
  }

  @Test func noPrefix() throws {
    #expect("-2024-10-25".tagPrefixAndStamp == nil)
    #expect("2024-10-25".tagPrefixAndStamp == nil)
  }

  @Test func bad() throws {
    #expect("iTunes-2024-05-12-empty.01-empty".tagPrefixAndStamp == nil)
  }

  @Test func standardTagVersion() async throws {
    #expect(try #require("iTunes-V1".tagVersion) == ("iTunes", 1))
    #expect(try #require("iTunes.V1".tagVersion) == ("iTunes", 1))
    #expect(try #require("iTunes-V10".tagVersion) == ("iTunes", 10))
    #expect(try #require("iTunes.V10".tagVersion) == ("iTunes", 10))
    #expect(try #require("iTunes-V100".tagVersion) == ("iTunes", 100))
    #expect(try #require("iTunes.V100".tagVersion) == ("iTunes", 100))
    #expect(try #require("iTunes-V1000".tagVersion) == ("iTunes", 1000))
    #expect(try #require("iTunes.V1000".tagVersion) == ("iTunes", 1000))
    #expect(try #require("iTunes-A10".tagVersion) == ("iTunes", 10))
    #expect(try #require("iTunes.A10".tagVersion) == ("iTunes", 10))
    #expect(try #require("iTunes-A100".tagVersion) == ("iTunes", 100))
    #expect(try #require("iTunes.A100".tagVersion) == ("iTunes", 100))
    #expect(try #require("iTunes-A1000".tagVersion) == ("iTunes", 1000))
    #expect(try #require("iTunes.A1000".tagVersion) == ("iTunes", 1000))
    #expect(try #require("iTunes.artists1".tagVersion) == ("iTunes", 1))
  }

  @Test func invalidTagVersion() async throws {
    #expect("iTunes".tagVersion == nil)
    #expect("iTunes1".tagVersion == nil)
    #expect("iTunes.1".tagVersion == nil)
    #expect("iTunes-1".tagVersion == nil)
    #expect("iTunesV1".tagVersion == nil)
    #expect("iTunes.A".tagVersion == nil)
    #expect("iTunes-A".tagVersion == nil)
    #expect("iTunes.1A".tagVersion == nil)
    #expect("iTunes-1A".tagVersion == nil)
    #expect("iTunes.1artists".tagVersion == nil)
  }

  @Test func fullVersion() async throws {
    #expect(
      try #require("iTunes-V10-2025-01-07".structuredTag)
        == StructuredTag(root: "iTunes", version: 10, stamp: "2025-01-07"))
    #expect(
      try #require("iTunes-V10-2025-01-07.01".structuredTag)
        == StructuredTag(root: "iTunes", version: 10, stamp: "2025-01-07.01"))
    #expect(
      try #require("iTunes-V100-2025-01-07.01".structuredTag)
        == StructuredTag(root: "iTunes", version: 100, stamp: "2025-01-07.01"))
    #expect(
      try #require("iTunes-V1000-2025-01-07.01".structuredTag)
        == StructuredTag(root: "iTunes", version: 1000, stamp: "2025-01-07.01"))
    #expect("iTunes-V10-2025-01-07.empty".structuredTag == nil)
    #expect("iTunes.artists-2025-01-07".structuredTag == nil)
    #expect("iTunes-2006-01-01".structuredTag == nil)
  }

  @Test func nextVersion() async throws {
    #expect(
      StructuredTag(root: "R", version: 3, stamp: "2025-01-20").next
        == StructuredTag(root: "R", version: 4, stamp: "2025-01-20"))
    #expect(
      StructuredTag(root: "R", version: 10, stamp: "2025-01-20").next
        == StructuredTag(root: "R", version: 11, stamp: "2025-01-20"))
    #expect(
      StructuredTag(root: "R", version: 100, stamp: "2025-01-20").next
        == StructuredTag(root: "R", version: 101, stamp: "2025-01-20"))
  }

  // The tags that are only ASCII are read by hand, and the others by the regular expressions.
  // They have to say the same thing about every string.
  @Test func readingByHandSaysWhatTheRegularExpressionsSay() {
    let parser = TagParser()
    let pieces = [
      "a", "Z", "_", "0", "7", "V", "12", "-", ".", "--", "..", "iTunes", "-V", ".V",
      "2024-10-25", "-2024-10-25", "-2024-10-25.", "-2024-10-25.1", "-2024-10-25.01",
      "-2024-10-251", "-2024-10-2501", "-2024-10-25-empty", " ", "é", "٣", "-٢٠٢٤-١٠-٢٥",
    ]
    var state: UInt64 = 0x9E37_79B9_7F4A_7C15
    func next(_ bound: Int) -> Int {
      state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return Int(state >> 33) % bound
    }
    var tagsSeen = 0
    for _ in 0..<20_000 {
      let tag = (0..<(1 + next(7))).map { _ in pieces[next(pieces.count)] }.joined()
      // The regular expression takes a time that doubles with each more word character.
      guard tag.count <= 20 else { continue }
      let byRegex = parser.tagPrefixAndStampByRegex(tag)
      let byHand = parser.tagPrefixAndStamp(tag)
      #expect(byHand?.0 == byRegex?.0 && byHand?.1 == byRegex?.1, "\(tag)")
      if byRegex?.0 != nil { tagsSeen += 1 }
      for prefix in [tag, byRegex?.0].compactMap({ $0 }) {
        let versionByRegex = parser.tagVersionByRegex(prefix)
        let version = parser.tagVersion(prefix)
        #expect(
          version?.0 == versionByRegex?.0 && version?.1 == versionByRegex?.1, "\(prefix)")
      }
    }
    // Most of the strings are not tags, so that the strings that are are not the whole test.
    #expect(tagsSeen > 200)
  }

  @Test func aVersionTooBigForAnIntIsLeftToTheRegularExpression() {
    let parser = TagParser()
    for tag in ["R-V123456789012345678", "R-V1234567890123456789", "R-V99999999999999999999999"] {
      let byRegex = parser.tagVersionByRegex(tag)
      #expect(parser.tagVersion(tag)?.1 == byRegex?.1, "\(tag)")
    }
  }

  @Test func theVersionIsTheDigitsAtTheEndWithAtLeastOneCharacterBeforeThem() {
    #expect("iTunes-V12".tagVersion! == ("iTunes", 12))
    #expect("iTunes.V12".tagVersion! == ("iTunes", 12))
    #expect("iTunes-12".tagVersion! == ("iTunes", 2))
    #expect("iTunes-1".tagVersion == nil)
    #expect("iTunes-V".tagVersion == nil)
    #expect("iTunes".tagVersion == nil)
    #expect("iTunes-V1-2".tagVersion == nil)
  }
}
