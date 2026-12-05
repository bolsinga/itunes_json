//
//  TrackJSONReader.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/5/26.
//

import Foundation

/// Reads the JSON of a snapshot, the array that `JSONEncoder` writes `[Track]` as, in one pass
/// over its bytes. `JSONDecoder` looks up the 60 fields of each track by name, and that was most
/// of the processor time of reading the history.
///
/// It reads what is regular, and gives `nil` for anything else: a value of another type than the
/// field's, a number written as a fraction or with an exponent, an object or array where only a
/// value is expected, a key written with an escape or with a byte that is not ASCII, a key given twice, a string that is not
/// valid UTF-8 or has a lone surrogate, a track with no name or persistent ID, and any mistake in
/// the JSON. The caller then reads the same bytes with `JSONDecoder`, so the tracks and the
/// errors are the ones it gives.
struct TrackJSONReader {
  private struct Irregular: Error {}

  /// The tracks of the snapshot, or `nil` if the JSON is not what this reads.
  static func tracks(in data: Data) -> [Track]? {
    data.withUnsafeBytes { raw in
      var reader = TrackJSONReader(bytes: raw.bindMemory(to: UInt8.self))
      return try? reader.tracks()
    }
  }

  /// The names of the fields, in the order of the `switch` of `readField`.
  private static let names: [String] = [
    "album",
    "albumArtist",
    "albumRating",
    "albumRatingComputed",
    "artist",
    "bitRate",
    "bPM",
    "comments",
    "compilation",
    "composer",
    "contentRating",
    "dateAdded",
    "dateModified",
    "disabled",
    "discCount",
    "discNumber",
    "episode",
    "episodeOrder",
    "explicit",
    "genre",
    "grouping",
    "hasVideo",
    "hD",
    "kind",
    "location",
    "movie",
    "musicVideo",
    "name",
    "partOfGaplessAlbum",
    "persistentID",
    "playCount",
    "playDateUTC",
    "podcast",
    "protected",
    "purchased",
    "rating",
    "ratingComputed",
    "releaseDate",
    "sampleRate",
    "season",
    "series",
    "size",
    "skipCount",
    "skipDate",
    "sortAlbum",
    "sortAlbumArtist",
    "sortArtist",
    "sortComposer",
    "sortName",
    "sortSeries",
    "totalTime",
    "trackCount",
    "trackNumber",
    "trackType",
    "tVShow",
    "unplayed",
    "videoHeight",
    "videoWidth",
    "year",
    "isrc",
  ]

  /// The fields that start with each byte, with the bytes of their names.
  private static let fieldsByFirstByte: [[(name: [UInt8], field: Int)]] = {
    var table = [[(name: [UInt8], field: Int)]](repeating: [], count: 256)
    for (field, name) in names.enumerated() {
      let bytes = Array(name.utf8)
      table[Int(bytes[0])].append((bytes, field))
    }
    return table
  }()

  private let bytes: UnsafeBufferPointer<UInt8>
  private var index = 0
  private let fieldsByFirstByte = TrackJSONReader.fieldsByFirstByte

  private init(bytes: UnsafeBufferPointer<UInt8>) {
    self.bytes = bytes
  }

  // MARK: - Structure

  private mutating func tracks() throws -> [Track] {
    var tracks = [Track]()
    skipWhitespace()
    try expect(UInt8(ascii: "["))
    skipWhitespace()
    if peek() == UInt8(ascii: "]") {
      index += 1
    } else {
      while true {
        skipWhitespace()
        tracks.append(try track())
        skipWhitespace()
        let next = try take()
        if next == UInt8(ascii: "]") { break }
        guard next == UInt8(ascii: ",") else { throw Irregular() }
      }
    }
    skipWhitespace()
    guard index == bytes.count else { throw Irregular() }
    return tracks
  }

  private mutating func track() throws -> Track {
    var track = Track(name: "", persistentID: 0)
    var hasName = false
    var hasPersistentID = false
    // The fields that were given, to find one that is given twice.
    var given: UInt64 = 0
    try expect(UInt8(ascii: "{"))
    skipWhitespace()
    if peek() == UInt8(ascii: "}") { throw Irregular() }
    while true {
      skipWhitespace()
      let key = try keyRange()
      skipWhitespace()
      try expect(UInt8(ascii: ":"))
      skipWhitespace()
      if let field = field(named: key) {
        let bit = UInt64(1) << UInt64(field)
        guard given & bit == 0 else { throw Irregular() }
        given |= bit
        try readField(field, into: &track, hasName: &hasName, hasPersistentID: &hasPersistentID)
      } else {
        try skipValue()
      }
      skipWhitespace()
      let next = try take()
      if next == UInt8(ascii: "}") { break }
      guard next == UInt8(ascii: ",") else { throw Irregular() }
    }
    guard hasName, hasPersistentID else { throw Irregular() }
    return track
  }

  private func field(named key: Range<Int>) -> Int? {
    guard !key.isEmpty else { return nil }
    for candidate in fieldsByFirstByte[Int(bytes[key.lowerBound])]
    where candidate.name.count == key.count {
      var same = true
      for offset in 1..<key.count where bytes[key.lowerBound + offset] != candidate.name[offset] {
        same = false
        break
      }
      if same { return candidate.field }
    }
    return nil
  }

  private mutating func readField(
    _ field: Int, into track: inout Track, hasName: inout Bool, hasPersistentID: inout Bool
  ) throws {
    switch field {
    case 0: track.album = try readOptionalString()
    case 1: track.albumArtist = try readOptionalString()
    case 2: track.albumRating = try readOptionalInt()
    case 3: track.albumRatingComputed = try readOptionalBool()
    case 4: track.artist = try readOptionalString()
    case 5: track.bitRate = try readOptionalInt()
    case 6: track.bPM = try readOptionalInt()
    case 7: track.comments = try readOptionalString()
    case 8: track.compilation = try readOptionalBool()
    case 9: track.composer = try readOptionalString()
    case 10: track.contentRating = try readOptionalString()
    case 11: track.dateAdded = try readOptionalString()
    case 12: track.dateModified = try readOptionalString()
    case 13: track.disabled = try readOptionalBool()
    case 14: track.discCount = try readOptionalInt()
    case 15: track.discNumber = try readOptionalInt()
    case 16: track.episode = try readOptionalString()
    case 17: track.episodeOrder = try readOptionalInt()
    case 18: track.explicit = try readOptionalBool()
    case 19: track.genre = try readOptionalString()
    case 20: track.grouping = try readOptionalString()
    case 21: track.hasVideo = try readOptionalBool()
    case 22: track.hD = try readOptionalBool()
    case 23: track.kind = try readOptionalString()
    case 24: track.location = try readOptionalString()
    case 25: track.movie = try readOptionalBool()
    case 26: track.musicVideo = try readOptionalBool()
    case 27:
      track.name = try readString()
      hasName = true
    case 28: track.partOfGaplessAlbum = try readOptionalBool()
    case 29:
      track.persistentID = try readUnsigned()
      hasPersistentID = true
    case 30: track.playCount = try readOptionalInt()
    case 31: track.playDateUTC = try readOptionalString()
    case 32: track.podcast = try readOptionalBool()
    case 33: track.protected = try readOptionalBool()
    case 34: track.purchased = try readOptionalBool()
    case 35: track.rating = try readOptionalInt()
    case 36: track.ratingComputed = try readOptionalBool()
    case 37: track.releaseDate = try readOptionalString()
    case 38: track.sampleRate = try readOptionalInt()
    case 39: track.season = try readOptionalInt()
    case 40: track.series = try readOptionalString()
    case 41: track.size = try readOptionalUnsigned()
    case 42: track.skipCount = try readOptionalInt()
    case 43: track.skipDate = try readOptionalString()
    case 44: track.sortAlbum = try readOptionalString()
    case 45: track.sortAlbumArtist = try readOptionalString()
    case 46: track.sortArtist = try readOptionalString()
    case 47: track.sortComposer = try readOptionalString()
    case 48: track.sortName = try readOptionalString()
    case 49: track.sortSeries = try readOptionalString()
    case 50: track.totalTime = try readOptionalInt()
    case 51: track.trackCount = try readOptionalInt()
    case 52: track.trackNumber = try readOptionalInt()
    case 53: track.trackType = try readOptionalString()
    case 54: track.tVShow = try readOptionalBool()
    case 55: track.unplayed = try readOptionalBool()
    case 56: track.videoHeight = try readOptionalInt()
    case 57: track.videoWidth = try readOptionalInt()
    case 58: track.year = try readOptionalInt()
    case 59: track.isrc = try readOptionalString()
    default: throw Irregular()
    }
  }

  // MARK: - Bytes

  private func peek() -> UInt8? { index < bytes.count ? bytes[index] : nil }

  private mutating func take() throws -> UInt8 {
    guard index < bytes.count else { throw Irregular() }
    defer { index += 1 }
    return bytes[index]
  }

  private mutating func expect(_ byte: UInt8) throws {
    guard try take() == byte else { throw Irregular() }
  }

  private mutating func skipWhitespace() {
    while index < bytes.count {
      switch bytes[index] {
      case 0x20, 0x09, 0x0A, 0x0D: index += 1
      default: return
      }
    }
  }

  private mutating func consume(_ literal: StaticString) -> Bool {
    let count = literal.utf8CodeUnitCount
    guard index + count <= bytes.count else { return false }
    for offset in 0..<count where bytes[index + offset] != literal.utf8Start[offset] {
      return false
    }
    index += count
    return true
  }

  // MARK: - Values

  /// The bytes of a key, between its quotes. A key with an escape is not read.
  private mutating func keyRange() throws -> Range<Int> {
    try expect(UInt8(ascii: "\""))
    let start = index
    while true {
      let byte = try take()
      if byte == UInt8(ascii: "\"") { return start..<(index - 1) }
      // The names of the fields are ASCII, and a key that is not is left to the decoder, which
      // has to say whether it is UTF-8.
      guard byte >= 0x20, byte < 0x80, byte != UInt8(ascii: "\\") else { throw Irregular() }
    }
  }

  private mutating func readNull() -> Bool { consume("null") }

  private mutating func readOptionalString() throws -> String? {
    if readNull() { return nil }
    return try readString()
  }

  private mutating func readString() throws -> String {
    try expect(UInt8(ascii: "\""))
    let start = index
    // Most strings have no escape, and are the bytes between the quotes.
    while true {
      let byte = try take()
      if byte == UInt8(ascii: "\"") {
        return try string(of: start..<(index - 1))
      }
      guard byte >= 0x20 else { throw Irregular() }
      if byte == UInt8(ascii: "\\") {
        index = start
        return try readEscapedString()
      }
    }
  }

  private func string(of range: Range<Int>) throws -> String {
    guard
      let string = String(
        validating: UnsafeBufferPointer(rebasing: bytes[range]), as: UTF8.self)
    else { throw Irregular() }
    return string
  }

  /// A string with escapes, from just after its opening quote.
  private mutating func readEscapedString() throws -> String {
    var decoded = [UInt8]()
    while true {
      let byte = try take()
      switch byte {
      case UInt8(ascii: "\""):
        guard let string = String(validating: decoded, as: UTF8.self) else { throw Irregular() }
        return string
      case UInt8(ascii: "\\"):
        switch try take() {
        case UInt8(ascii: "\""): decoded.append(0x22)
        case UInt8(ascii: "\\"): decoded.append(0x5C)
        case UInt8(ascii: "/"): decoded.append(0x2F)
        case UInt8(ascii: "b"): decoded.append(0x08)
        case UInt8(ascii: "f"): decoded.append(0x0C)
        case UInt8(ascii: "n"): decoded.append(0x0A)
        case UInt8(ascii: "r"): decoded.append(0x0D)
        case UInt8(ascii: "t"): decoded.append(0x09)
        case UInt8(ascii: "u"):
          var scalar = try hexQuad()
          if (0xD800...0xDBFF).contains(scalar) {
            // A high surrogate has to be followed by a low one.
            try expect(UInt8(ascii: "\\"))
            try expect(UInt8(ascii: "u"))
            let low = try hexQuad()
            guard (0xDC00...0xDFFF).contains(low) else { throw Irregular() }
            scalar = 0x10000 + ((scalar - 0xD800) << 10) + (low - 0xDC00)
          }
          guard let unicode = Unicode.Scalar(scalar) else { throw Irregular() }
          decoded.append(contentsOf: Array(String(Character(unicode)).utf8))
        default: throw Irregular()
        }
      default:
        guard byte >= 0x20 else { throw Irregular() }
        decoded.append(byte)
      }
    }
  }

  private mutating func hexQuad() throws -> UInt32 {
    var value: UInt32 = 0
    for _ in 0..<4 {
      let byte = try take()
      let digit: UInt32
      switch byte {
      case UInt8(ascii: "0")...UInt8(ascii: "9"): digit = UInt32(byte - UInt8(ascii: "0"))
      case UInt8(ascii: "a")...UInt8(ascii: "f"): digit = UInt32(byte - UInt8(ascii: "a")) + 10
      case UInt8(ascii: "A")...UInt8(ascii: "F"): digit = UInt32(byte - UInt8(ascii: "A")) + 10
      default: throw Irregular()
      }
      value = value * 16 + digit
    }
    return value
  }

  private mutating func readOptionalBool() throws -> Bool? {
    if readNull() { return nil }
    if consume("true") { return true }
    if consume("false") { return false }
    throw Irregular()
  }

  private mutating func readOptionalInt() throws -> Int? {
    if readNull() { return nil }
    let negative = peek() == UInt8(ascii: "-")
    if negative { index += 1 }
    let magnitude: UInt = try digits()
    if negative {
      guard magnitude <= UInt(Int.max) + 1 else { throw Irregular() }
      return Int(truncatingIfNeeded: 0 &- magnitude)
    }
    guard magnitude <= UInt(Int.max) else { throw Irregular() }
    return Int(magnitude)
  }

  private mutating func readOptionalUnsigned<T: FixedWidthInteger & UnsignedInteger>() throws -> T?
  {
    if readNull() { return nil }
    return try readUnsigned()
  }

  private mutating func readUnsigned<T: FixedWidthInteger & UnsignedInteger>() throws -> T {
    guard let value = T(exactly: try digits()) else { throw Irregular() }
    return value
  }

  /// The digits of an integer, with no leading zero, and not followed by what makes it a
  /// fraction or an exponent.
  private mutating func digits() throws -> UInt {
    let start = index
    var value: UInt = 0
    while let byte = peek(), byte >= UInt8(ascii: "0"), byte <= UInt8(ascii: "9") {
      let (times, overflow) = value.multipliedReportingOverflow(by: 10)
      let (plus, overflowAdd) = times.addingReportingOverflow(UInt(byte - UInt8(ascii: "0")))
      guard !overflow, !overflowAdd else { throw Irregular() }
      value = plus
      index += 1
    }
    let count = index - start
    guard count > 0, count == 1 || bytes[start] != UInt8(ascii: "0") else { throw Irregular() }
    if let next = peek(),
      next == UInt8(ascii: ".") || next == UInt8(ascii: "e") || next == UInt8(ascii: "E")
    {
      throw Irregular()
    }
    return value
  }

  /// A value of a key that is not a field. Only a value that is not an object or an array.
  private mutating func skipValue() throws {
    if readNull() || consume("true") || consume("false") { return }
    guard let byte = peek() else { throw Irregular() }
    if byte == UInt8(ascii: "\"") {
      _ = try readString()
    } else if byte == UInt8(ascii: "-") || (byte >= 0x30 && byte <= 0x39) {
      try skipNumber()
    } else {
      throw Irregular()
    }
  }

  /// A number as JSON writes it: an integer part with no leading zero, then optionally a
  /// fraction and an exponent.
  private mutating func skipNumber() throws {
    if peek() == UInt8(ascii: "-") { index += 1 }
    guard let first = peek(), first >= 0x30, first <= 0x39 else { throw Irregular() }
    if first == 0x30 { index += 1 } else { skipDigits() }
    if peek() == UInt8(ascii: ".") {
      index += 1
      guard skipDigits() > 0 else { throw Irregular() }
    }
    if peek() == UInt8(ascii: "e") || peek() == UInt8(ascii: "E") {
      index += 1
      if peek() == UInt8(ascii: "+") || peek() == UInt8(ascii: "-") { index += 1 }
      guard skipDigits() > 0 else { throw Irregular() }
    }
  }

  @discardableResult
  private mutating func skipDigits() -> Int {
    let start = index
    while let byte = peek(), byte >= 0x30, byte <= 0x39 { index += 1 }
    return index - start
  }
}
