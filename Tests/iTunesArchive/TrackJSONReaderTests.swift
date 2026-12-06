//
//  TrackJSONReaderTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/5/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct TrackJSONReaderTests {
  nonisolated(unsafe) private static let stringFields: [WritableKeyPath<Track, String?>] = [
    \.album,
    \.albumArtist,
    \.artist,
    \.comments,
    \.composer,
    \.contentRating,
    \.dateAdded,
    \.dateModified,
    \.episode,
    \.genre,
    \.grouping,
    \.kind,
    \.location,
    \.playDateUTC,
    \.releaseDate,
    \.series,
    \.skipDate,
    \.sortAlbum,
    \.sortAlbumArtist,
    \.sortArtist,
    \.sortComposer,
    \.sortName,
    \.sortSeries,
    \.trackType,
    \.isrc,
  ]
  nonisolated(unsafe) private static let intFields: [WritableKeyPath<Track, Int?>] = [
    \.albumRating,
    \.bitRate,
    \.bPM,
    \.discCount,
    \.discNumber,
    \.episodeOrder,
    \.playCount,
    \.rating,
    \.sampleRate,
    \.season,
    \.skipCount,
    \.totalTime,
    \.trackCount,
    \.trackNumber,
    \.videoHeight,
    \.videoWidth,
    \.year,
  ]
  nonisolated(unsafe) private static let boolFields: [WritableKeyPath<Track, Bool?>] = [
    \.albumRatingComputed,
    \.compilation,
    \.disabled,
    \.explicit,
    \.hasVideo,
    \.hD,
    \.movie,
    \.musicVideo,
    \.partOfGaplessAlbum,
    \.podcast,
    \.protected,
    \.purchased,
    \.ratingComputed,
    \.tVShow,
    \.unplayed,
  ]

  private static let strings = [
    "", "plain", "with \"quotes\"", "slash/and\\backslash", "tab\tnewline\nreturn\r", "é ü 日本語",
    "😀 emoji", "nul\u{0}inside", "control\u{1f}", "\u{7f}", "line\u{2028}separator", "</script>",
  ]

  private struct Random {
    var state: UInt64
    mutating func next(_ bound: Int) -> Int {
      state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return Int(state >> 33) % bound
    }
  }

  private func randomTrack(_ random: inout Random) -> Track {
    var track = Track(
      name: Self.strings[random.next(Self.strings.count)],
      persistentID: UInt(random.next(1 << 30)) << 34 | UInt(random.next(1 << 30)))
    for field in Self.stringFields where random.next(3) == 0 {
      track[keyPath: field] = Self.strings[random.next(Self.strings.count)]
    }
    for field in Self.intFields where random.next(3) == 0 {
      track[keyPath: field] = [0, 1, -1, 28, 2001, 44100, Int.max, Int.min][random.next(8)]
    }
    for field in Self.boolFields where random.next(3) == 0 {
      track[keyPath: field] = random.next(2) == 0
    }
    if random.next(2) == 0 { track.size = [0, 1, 2_095_518, UInt64.max][random.next(4)] }
    if random.next(4) == 0 { track.persistentID = UInt.max }
    return track
  }

  private func read(_ json: String) -> [Track]? {
    TrackJSONReader.tracks(in: Data(json.utf8))
  }

  private func encoder(_ style: Int) -> JSONEncoder {
    let encoder = JSONEncoder()
    switch style {
    case 0: encoder.outputFormatting = [.prettyPrinted]
    case 1: encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    default: break
    }
    return encoder
  }

  // The reader and the decoder have to say the same, so what the encoder writes is read back.
  @Test func whatTheEncoderWritesIsReadBack() throws {
    var random = Random(state: 0x9E37_79B9_7F4A_7C15)
    for style in 0..<3 {
      let tracks = (0..<400).map { _ in randomTrack(&random) }
      let data = try encoder(style).encode(tracks)
      #expect(TrackJSONReader.tracks(in: data) == tracks)
      #expect(try Track.snapshot(from: data) == JSONDecoder().decode([Track].self, from: data))
    }
  }

  @Test func theTracksOfAnEmptySnapshotAreNone() {
    #expect(read("[]") == [])
    #expect(read(" \n[ \t]\r\n") == [])
  }

  @Test func whatIsWrittenInOtherWaysIsRead() {
    let json = """
      [ {"persistentID" : 17859820717873205101 , "name":"A\\/B \\u00e9 \\ud83d\\ude00",
         "year": 2001, "playCount":-3, "compilation":true, "album":null, "artworkCount": 12,
         "other": "text", "ratio": 1.5e3, "flag": false, "nothing": null, "size":18446744073709551615 } ,
        {"name":"B","persistentID":2} ]
      """
    let tracks = read(json)
    #expect(tracks?.count == 2)
    #expect(tracks?[0].name == "A/B é 😀")
    #expect(tracks?[0].persistentID == 17_859_820_717_873_205_101)
    #expect(tracks?[0].playCount == -3)
    #expect(tracks?[0].compilation == true)
    #expect(tracks?[0].album == nil)
    #expect(tracks?[0].size == UInt64.max)
    #expect(tracks?[1] == Track(name: "B", persistentID: 2))
  }

  // Each of these is what the decoder reads differently, or fails on, so the reader leaves it to
  // the decoder, and `Track.snapshot` gives what the decoder gives.
  private static let irregular = [
    #"[{"name":"A","persistentID":1,"year":2001.0}]"#,
    #"[{"name":"A","persistentID":1,"year":2e3}]"#,
    #"[{"name":"A","persistentID":1,"year":"2001"}]"#,
    #"[{"name":"A","persistentID":1,"year":01}]"#,
    #"[{"name":"A","persistentID":1,"year":9223372036854775808}]"#,
    #"[{"name":"A","persistentID":-1}]"#,
    #"[{"name":"A","persistentID":18446744073709551616}]"#,
    #"[{"name":"A","persistentID":1,"album":5}]"#,
    #"[{"name":"A","persistentID":1,"compilation":1}]"#,
    #"[{"name":"A","persistentID":1,"compilation":"true"}]"#,
    #"[{"name":"A","persistentID":1,"extra":{"a":1}}]"#,
    #"[{"name":"A","persistentID":1,"extra":[1]}]"#,
    #"[{"name":"A","persistentID":1,"extra":1.}]"#,
    #"[{"name":"A","persistentID":1,"extra":-}]"#,
    #"[{"name":"A","name":"B","persistentID":1}]"#,
    #"[{"persistentID":1}]"#,
    #"[{"name":"A"}]"#,
    #"[{"name":null,"persistentID":1}]"#,
    #"[{}]"#,
    #"[{"na\u006de":"A","persistentID":1}]"#,
    #"[{"name":"\ud800","persistentID":1}]"#,
    #"[{"name":"\udc00","persistentID":1}]"#,
    #"[{"name":"\ud83d\u0041","persistentID":1}]"#,
    #"[{"name":"\x","persistentID":1}]"#,
    #"[{"name":"A","persistentID":1,}]"#,
    #"[{"name":"A","persistentID":1},]"#,
    #"[{"name":"A","persistentID":1}] x"#,
    #"[{"name":"A","persistentID":1}"#,
    #"[{"name":"A" "persistentID":1}]"#,
    #"{"name":"A","persistentID":1}"#,
    #"[1]"#,
    #"[null]"#,
    "",
    "[",
    "\u{FEFF}[]",
    "[{\"name\":\"A\nB\",\"persistentID\":1}]",
  ]

  @Test func whatIsIrregularIsLeftToTheDecoder() throws {
    for json in Self.irregular {
      #expect(read(json) == nil, "\(json)")
      let data = Data(json.utf8)
      let byDecoder = Result { try JSONDecoder().decode([Track].self, from: data) }
      let bySnapshot = Result { try Track.snapshot(from: data) }
      switch (byDecoder, bySnapshot) {
      case (.success(let expected), .success(let actual)): #expect(actual == expected, "\(json)")
      case (.failure, .failure): break
      default: Issue.record("\(json): the decoder and `snapshot` differ")
      }
    }
  }

  @Test func aKeyThatIsNotUTF8IsLeftToTheDecoder() throws {
    for key: [UInt8] in [[0xFF], [0xC0, 0x80], Array("expl".utf8) + [0xFF] + Array("cit".utf8)] {
      let bytes =
        Array(#"[{"name":"A","persistentID":1,""#.utf8) + key + Array(#"":true}]"#.utf8)
      #expect(TrackJSONReader.tracks(in: Data(bytes)) == nil)
      #expect(throws: (any Error).self) { try Track.snapshot(from: Data(bytes)) }
    }
    // A key that is valid and not ASCII is not a field, and the decoder ignores it.
    #expect(read(#"[{"name":"A","persistentID":1,"é":true}]"#) == nil)
    #expect(
      (try? Track.snapshot(from: Data(#"[{"name":"A","persistentID":1,"é":true}]"#.utf8)))
        == [Track(name: "A", persistentID: 1)])
  }

  // The bytes between the escapes are copied as runs, so every place an escape can be is tried:
  // at the start, at the end, twice in a row, between two runs, with and without bytes that are
  // not ASCII before and after.
  @Test func stringsWithEscapesAreReadAsTheDecoderReadsThem() throws {
    let pieces = [
      "", "a", "plain run", "é", "日本語", "😀", "\\/", "\\\\", "\\\"", "\\n", "\\u00e9",
      "\\ud83d\\ude00",
    ]
    var random = Random(state: 7)
    var strings = 0
    for _ in 0..<3_000 {
      let body = (0..<(1 + random.next(6))).map { _ in pieces[random.next(pieces.count)] }.joined()
      let json = "[{\"name\":\"\(body)\",\"persistentID\":1,\"location\":\"\(body)\"}]"
      let byDecoder = try JSONDecoder().decode([Track].self, from: Data(json.utf8))
      #expect(read(json) == byDecoder, "\(json)")
      if body.contains("\\") { strings += 1 }
    }
    #expect(strings > 2_000)
  }

  @Test func anEscapedStringThatIsNotUTF8IsLeftToTheDecoder() {
    for bytes: [UInt8] in [
      [0x5C, 0x2F, 0xFF], [0xFF, 0x5C, 0x2F], [0x5C, 0x2F, 0xC0, 0x80, 0x5C, 0x6E],
    ] {
      let json =
        Array(#"[{"name":"A"#.utf8) + bytes + Array(#"","persistentID":1}]"#.utf8)
      #expect(TrackJSONReader.tracks(in: Data(json)) == nil)
    }
  }

  @Test func aStringThatIsNotUTF8IsLeftToTheDecoder() {
    var bytes = Array(#"[{"name":"A"#.utf8)
    bytes.append(0xFF)
    bytes.append(contentsOf: Array(#"","persistentID":1}]"#.utf8))
    #expect(TrackJSONReader.tracks(in: Data(bytes)) == nil)
  }
}
