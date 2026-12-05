//
//  ISO8601DateTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/5/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ISO8601DateTests {
  private func read(_ string: String) -> Date? {
    try? Date.ISO8601FormatStyle().parse(string)
  }

  @Test func aDateAsASnapshotWritesItIsRead() {
    #expect("2024-10-25T17:02:56Z".iso8601Date == Date(timeIntervalSince1970: 1_729_875_776))
    #expect("1970-01-01T00:00:00Z".iso8601Date == Date(timeIntervalSince1970: 0))
    #expect("2000-02-29T23:59:59Z".iso8601Date == Date(timeIntervalSince1970: 951_868_799))
  }

  @Test func whatIsNotADateIsNil() {
    for string in [
      "", "2024-10-25", "2024-10-25T17:02:56", "2024-10-25T17:02:56+00:00", "2024-13-01T00:00:00Z",
      "2024-00-10T00:00:00Z", "2023-02-29T00:00:00Z", "2024-04-31T00:00:00Z",
      "1582-12-31T00:00:00Z", "1583-01-01T00:00:00Z", "9999-12-31T23:59:59Z",
      "0000-01-01T00:00:00Z", "２０２４-10-25T17:02:56Z", "2024-10-25T17:02:5\u{0}Z",
      "2024-02-30T00:00:00Z", "2024-10-25T23:59:60Z", "2024-10-25T24:00:00Z",
      "2024-10-25T17:60:00Z", "2024-10-25 17:02:56Z",
      "x024-10-25T17:02:56Z",
    ] {
      #expect(string.iso8601Date == read(string), "\(string)")
    }
  }

  // The dates that are read by hand are the ones the style reads, and the others are left to it.
  @Test func readingByHandSaysWhatTheStyleSays() {
    var state: UInt64 = 0x9E37_79B9_7F4A_7C15
    func next(_ bound: Int) -> Int {
      state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return Int(state >> 33) % bound
    }
    var dates = 0
    for _ in 0..<20_000 {
      let year = 1500 + next(1000)
      // Days and hours that are past the end of the month and of the day are included.
      let string = String(
        format: "%04d-%02d-%02dT%02d:%02d:%02dZ", year, next(14), next(33), next(26), next(62),
        next(62))
      let byStyle = read(string)
      #expect(string.iso8601Date == byStyle, "\(string)")
      if byStyle != nil { dates += 1 }
    }
    // Enough of them are dates for this to say something.
    #expect(dates > 5_000)
  }

  @Test func everyDayOfTheCentury() {
    let start = DateComponents(
      calendar: Calendar(identifier: .gregorian), timeZone: .gmt, year: 1999, month: 12, day: 31,
      hour: 12, minute: 34, second: 56)
    var day = start.date!
    for _ in 0..<(366 * 40) {
      let string = day.formatted(.iso8601)
      #expect(string.iso8601Date == day, "\(string)")
      day = day.addingTimeInterval(86_400)
    }
  }
}
