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

  private let bytes: UnsafeBufferPointer<UInt8>
  private var index = 0
  /// The bytes of the string with escapes that is being read, kept to be used again.
  private var scratch = [UInt8]()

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

  /// The field with the name in `key`, matched without anything that is counted or shared, so
  /// that the tracks can be read on many threads at once.
  private func field(named key: Range<Int>) -> Int? {
    let first = key.isEmpty ? 0 : bytes[key.lowerBound]
    switch key.count {
    case 2:
      switch first {
      case UInt8(ascii: "h"):
        if matches(key, "hD") { return 22 }
        return nil
      default: return nil
      }
    case 3:
      switch first {
      case UInt8(ascii: "b"):
        if matches(key, "bPM") { return 6 }
        return nil
      default: return nil
      }
    case 4:
      switch first {
      case UInt8(ascii: "i"):
        if matches(key, "isrc") { return 59 }
        return nil
      case UInt8(ascii: "k"):
        if matches(key, "kind") { return 23 }
        return nil
      case UInt8(ascii: "n"):
        if matches(key, "name") { return 27 }
        return nil
      case UInt8(ascii: "s"):
        if matches(key, "size") { return 41 }
        return nil
      case UInt8(ascii: "y"):
        if matches(key, "year") { return 58 }
        return nil
      default: return nil
      }
    case 5:
      switch first {
      case UInt8(ascii: "a"):
        if matches(key, "album") { return 0 }
        return nil
      case UInt8(ascii: "g"):
        if matches(key, "genre") { return 19 }
        return nil
      case UInt8(ascii: "m"):
        if matches(key, "movie") { return 25 }
        return nil
      default: return nil
      }
    case 6:
      switch first {
      case UInt8(ascii: "a"):
        if matches(key, "artist") { return 4 }
        return nil
      case UInt8(ascii: "r"):
        if matches(key, "rating") { return 35 }
        return nil
      case UInt8(ascii: "s"):
        if matches(key, "season") { return 39 }
        if matches(key, "series") { return 40 }
        return nil
      case UInt8(ascii: "t"):
        if matches(key, "tVShow") { return 54 }
        return nil
      default: return nil
      }
    case 7:
      switch first {
      case UInt8(ascii: "b"):
        if matches(key, "bitRate") { return 5 }
        return nil
      case UInt8(ascii: "e"):
        if matches(key, "episode") { return 16 }
        return nil
      case UInt8(ascii: "p"):
        if matches(key, "podcast") { return 32 }
        return nil
      default: return nil
      }
    case 8:
      switch first {
      case UInt8(ascii: "c"):
        if matches(key, "comments") { return 7 }
        if matches(key, "composer") { return 9 }
        return nil
      case UInt8(ascii: "d"):
        if matches(key, "disabled") { return 13 }
        return nil
      case UInt8(ascii: "e"):
        if matches(key, "explicit") { return 18 }
        return nil
      case UInt8(ascii: "g"):
        if matches(key, "grouping") { return 20 }
        return nil
      case UInt8(ascii: "h"):
        if matches(key, "hasVideo") { return 21 }
        return nil
      case UInt8(ascii: "l"):
        if matches(key, "location") { return 24 }
        return nil
      case UInt8(ascii: "s"):
        if matches(key, "skipDate") { return 43 }
        if matches(key, "sortName") { return 48 }
        return nil
      case UInt8(ascii: "u"):
        if matches(key, "unplayed") { return 55 }
        return nil
      default: return nil
      }
    case 9:
      switch first {
      case UInt8(ascii: "d"):
        if matches(key, "dateAdded") { return 11 }
        if matches(key, "discCount") { return 14 }
        return nil
      case UInt8(ascii: "p"):
        if matches(key, "playCount") { return 30 }
        if matches(key, "protected") { return 33 }
        if matches(key, "purchased") { return 34 }
        return nil
      case UInt8(ascii: "s"):
        if matches(key, "skipCount") { return 42 }
        if matches(key, "sortAlbum") { return 44 }
        return nil
      case UInt8(ascii: "t"):
        if matches(key, "totalTime") { return 50 }
        if matches(key, "trackType") { return 53 }
        return nil
      default: return nil
      }
    case 10:
      switch first {
      case UInt8(ascii: "d"):
        if matches(key, "discNumber") { return 15 }
        return nil
      case UInt8(ascii: "m"):
        if matches(key, "musicVideo") { return 26 }
        return nil
      case UInt8(ascii: "s"):
        if matches(key, "sampleRate") { return 38 }
        if matches(key, "sortArtist") { return 46 }
        if matches(key, "sortSeries") { return 49 }
        return nil
      case UInt8(ascii: "t"):
        if matches(key, "trackCount") { return 51 }
        return nil
      case UInt8(ascii: "v"):
        if matches(key, "videoWidth") { return 57 }
        return nil
      default: return nil
      }
    case 11:
      switch first {
      case UInt8(ascii: "a"):
        if matches(key, "albumArtist") { return 1 }
        if matches(key, "albumRating") { return 2 }
        return nil
      case UInt8(ascii: "c"):
        if matches(key, "compilation") { return 8 }
        return nil
      case UInt8(ascii: "p"):
        if matches(key, "playDateUTC") { return 31 }
        return nil
      case UInt8(ascii: "r"):
        if matches(key, "releaseDate") { return 37 }
        return nil
      case UInt8(ascii: "t"):
        if matches(key, "trackNumber") { return 52 }
        return nil
      case UInt8(ascii: "v"):
        if matches(key, "videoHeight") { return 56 }
        return nil
      default: return nil
      }
    case 12:
      switch first {
      case UInt8(ascii: "d"):
        if matches(key, "dateModified") { return 12 }
        return nil
      case UInt8(ascii: "e"):
        if matches(key, "episodeOrder") { return 17 }
        return nil
      case UInt8(ascii: "p"):
        if matches(key, "persistentID") { return 29 }
        return nil
      case UInt8(ascii: "s"):
        if matches(key, "sortComposer") { return 47 }
        return nil
      default: return nil
      }
    case 13:
      switch first {
      case UInt8(ascii: "c"):
        if matches(key, "contentRating") { return 10 }
        return nil
      default: return nil
      }
    case 14:
      switch first {
      case UInt8(ascii: "r"):
        if matches(key, "ratingComputed") { return 36 }
        return nil
      default: return nil
      }
    case 15:
      switch first {
      case UInt8(ascii: "s"):
        if matches(key, "sortAlbumArtist") { return 45 }
        return nil
      default: return nil
      }
    case 18:
      switch first {
      case UInt8(ascii: "p"):
        if matches(key, "partOfGaplessAlbum") { return 28 }
        return nil
      default: return nil
      }
    case 19:
      switch first {
      case UInt8(ascii: "a"):
        if matches(key, "albumRatingComputed") { return 3 }
        return nil
      default: return nil
      }
    default: return nil
    }
  }

  /// Whether the bytes of `key` are `name`, whose first byte is known to be the same.
  private func matches(_ key: Range<Int>, _ name: StaticString) -> Bool {
    let name = name.utf8Start
    var offset = 1
    while offset < key.count {
      if bytes[key.lowerBound + offset] != name[offset] { return false }
      offset += 1
    }
    return true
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
    var high: UInt8 = 0
    while true {
      let byte = try take()
      if byte == UInt8(ascii: "\"") {
        return try string(
          of: UnsafeBufferPointer(rebasing: bytes[start..<(index - 1)]), isASCII: high < 0x80)
      }
      guard byte >= 0x20 else { throw Irregular() }
      if byte == UInt8(ascii: "\\") {
        index = start
        return try readEscapedString()
      }
      high |= byte
    }
  }

  /// The string of bytes that are UTF-8. Bytes that are all ASCII are, which is nearly always, and
  /// are copied. `String(validating:as:)` does the same for any other, and looks up generic
  /// metadata on every call.
  private func string(of bytes: UnsafeBufferPointer<UInt8>, isASCII: Bool) throws -> String {
    if isASCII {
      guard let base = bytes.baseAddress else { return "" }
      return String(unsafeUninitializedCapacity: bytes.count) { buffer in
        memcpy(buffer.baseAddress!, base, bytes.count)
        return bytes.count
      }
    }
    guard let string = String(validating: bytes, as: UTF8.self) else { throw Irregular() }
    return string
  }

  /// A string with escapes, from just after its opening quote. The bytes between the escapes are
  /// copied as they are, and a string is nearly all of them.
  private mutating func readEscapedString() throws -> String {
    scratch.removeAll(keepingCapacity: true)
    var run = index
    while true {
      guard index < bytes.count else { throw Irregular() }
      let byte = bytes[index]
      if byte == UInt8(ascii: "\"") {
        appendRun(from: run)
        index += 1
        return try scratch.withUnsafeBufferPointer { decoded in
          try string(of: decoded, isASCII: !decoded.contains { $0 >= 0x80 })
        }
      }
      guard byte >= 0x20 else { throw Irregular() }
      guard byte == UInt8(ascii: "\\") else {
        index += 1
        continue
      }
      appendRun(from: run)
      index += 1
      switch try take() {
      case UInt8(ascii: "\""): scratch.append(0x22)
      case UInt8(ascii: "\\"): scratch.append(0x5C)
      case UInt8(ascii: "/"): scratch.append(0x2F)
      case UInt8(ascii: "b"): scratch.append(0x08)
      case UInt8(ascii: "f"): scratch.append(0x0C)
      case UInt8(ascii: "n"): scratch.append(0x0A)
      case UInt8(ascii: "r"): scratch.append(0x0D)
      case UInt8(ascii: "t"): scratch.append(0x09)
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
        scratch.append(contentsOf: String(Character(unicode)).utf8)
      default: throw Irregular()
      }
      run = index
    }
  }

  /// Copies the bytes from `start` to the current one into the string that is being read.
  private mutating func appendRun(from start: Int) {
    scratch.append(contentsOf: UnsafeBufferPointer(rebasing: bytes[start..<index]))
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
