//
//  TagParser.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/18/24.
//

import Foundation
import RegexBuilder

package struct TagParser {
  package init() {}

  // The regular expressions are the definition of what a tag is. They are slow, so tags that are
  // only ASCII are read by hand below, and these are used for the others. They are built when
  // used, because a `Regex` is not `Sendable`.

  private func tagVersionRegex() -> Regex<(Substring, Substring, Int)> {
    Regex {
      Capture { OneOrMore { .word } }
      ChoiceOf {
        "-"
        "."
      }
      OneOrMore { .word }
      TryCapture {
        OneOrMore { .digit }
      } transform: {
        Int($0)
      }
    }
    .repetitionBehavior(.reluctant)
  }

  private func tagPrefixAndStampRegex() -> Regex<(Substring, Substring, Substring)> {
    Regex {
      Capture {
        OneOrMore {
          ChoiceOf {
            OneOrMore { .word }
            "."
            "-"
          }
        }
      }
      "-"
      Capture {
        One(.digit)
        One(.digit)
        One(.digit)
        One(.digit)
        "-"
        One(.digit)
        One(.digit)
        "-"
        One(.digit)
        One(.digit)
        Optionally {
          "."
        }
        Optionally(.digit)
        Optionally(.digit)
      }
    }
    .repetitionBehavior(.reluctant)
  }

  internal func tagVersionByRegex(_ string: String) -> (String, Int)? {
    if let match = try? tagVersionRegex().wholeMatch(in: string) {
      return (String(match.output.1), match.output.2)
    }
    return nil
  }

  internal func tagPrefixAndStampByRegex(_ string: String) -> (String, String)? {
    if let match = try? tagPrefixAndStampRegex().wholeMatch(in: string) {
      return (String(match.output.1), String(match.output.2))
    }
    return nil
  }

  private static func isDigit(_ byte: UInt8) -> Bool { byte >= 0x30 && byte <= 0x39 }

  // What `.word` is for ASCII.
  private static func isWord(_ byte: UInt8) -> Bool {
    isDigit(byte) || (byte >= 0x41 && byte <= 0x5A) || (byte >= 0x61 && byte <= 0x7A)
      || byte == 0x5F
  }

  private static let dot = UInt8(ascii: ".")
  private static let hyphen = UInt8(ascii: "-")

  private static func string(_ bytes: UnsafeBufferPointer<UInt8>, _ range: Range<Int>) -> String {
    String(decoding: UnsafeBufferPointer(rebasing: bytes[range]), as: UTF8.self)
  }

  private enum ByHand<Value> {
    case found(Value)
    case notATag
    /// The string is not only ASCII, or has a version too big to be sure of, so the regular
    /// expression decides.
    case useRegex
  }

  private static func byHand<Value>(
    _ string: String, _ parse: (UnsafeBufferPointer<UInt8>) -> ByHand<Value>
  ) -> ByHand<Value> {
    string.utf8.withContiguousStorageIfAvailable { bytes in
      bytes.allSatisfy { $0 < 0x80 } ? parse(bytes) : .useRegex
    } ?? .useRegex
  }

  /// What can follow the date: an optional `.`, then up to two digits.
  private static func isDateEnding(_ b: UnsafeBufferPointer<UInt8>, _ range: Range<Int>) -> Bool {
    var digits = range
    if let first = range.first, b[first] == dot { digits = (first + 1)..<range.upperBound }
    return digits.count <= 2 && digits.allSatisfy { isDigit(b[$0]) }
  }

  /// `PREFIX-YYYY-MM-DD`, then an optional `.`, then up to two digits. The prefix is one or more
  /// word characters, `.` and `-`. The date has only one place it can be.
  private static func prefixAndStamp(_ b: UnsafeBufferPointer<UInt8>) -> ByHand<(String, String)> {
    let n = b.count
    for ending in 0...3 {
      let dateEnd = n - ending
      guard dateEnd >= 12, isDateEnding(b, dateEnd..<n) else { continue }
      let dateStart = dateEnd - 10
      let isDate = (dateStart..<dateEnd).allSatisfy {
        switch $0 - dateStart {
        case 4, 7: b[$0] == hyphen
        default: isDigit(b[$0])
        }
      }
      guard isDate, b[dateStart - 1] == hyphen else { continue }
      guard (0..<(dateStart - 1)).allSatisfy({ isWord(b[$0]) || b[$0] == dot || b[$0] == hyphen })
      else { return .notATag }
      return .found((string(b, 0..<(dateStart - 1)), string(b, dateStart..<n)))
    }
    return .notATag
  }

  /// `ROOT`, `-` or `.`, then word characters that end in digits. The version is the digits at the
  /// end, except that at least one word character comes before them.
  private static func tagVersion(_ b: UnsafeBufferPointer<UInt8>) -> ByHand<(String, Int)> {
    let n = b.count
    var rootEnd = 0
    while rootEnd < n && isWord(b[rootEnd]) { rootEnd += 1 }
    guard rootEnd > 0, rootEnd < n, b[rootEnd] == hyphen || b[rootEnd] == dot else {
      return .notATag
    }
    let rest = (rootEnd + 1)..<n
    guard rest.count >= 2, rest.allSatisfy({ isWord(b[$0]) }), isDigit(b[n - 1]) else {
      return .notATag
    }
    var digitsStart = n - 1
    while digitsStart > rest.lowerBound + 1 && isDigit(b[digitsStart - 1]) { digitsStart -= 1 }
    // More digits than fit in an `Int` make the regular expression look for another match.
    guard n - digitsStart <= 18 else { return .useRegex }
    let version = (digitsStart..<n).reduce(0) { $0 * 10 + Int(b[$1] - 0x30) }
    return .found((string(b, 0..<rootEnd), version))
  }

  internal func tagVersion(_ string: String) -> (String, Int)? {
    switch Self.byHand(string, Self.tagVersion) {
    case .found(let version): version
    case .notATag: nil
    case .useRegex: tagVersionByRegex(string)
    }
  }

  internal func tagPrefixAndStamp(_ string: String) -> (String, String)? {
    switch Self.byHand(string, Self.prefixAndStamp) {
    case .found(let prefixAndStamp): prefixAndStamp
    case .notATag: nil
    case .useRegex: tagPrefixAndStampByRegex(string)
    }
  }

  public func structuredTag(_ string: String) -> StructuredTag? {
    guard let (prefix, stamp) = tagPrefixAndStamp(string) else { return nil }
    guard let (root, version) = tagVersion(prefix) else { return nil }
    return StructuredTag(root: root, version: version, stamp: stamp)
  }

  public func tagPrefix(_ string: String) -> String? {
    tagPrefixAndStamp(string)?.0
  }
}
