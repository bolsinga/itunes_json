//
//  String+ISO8601.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/29/26.
//

import Foundation

extension String {
  /// The style that `Date.formatted(.iso8601)` writes the dates of a snapshot with. One is kept,
  /// because making an `ISO8601DateFormatter` for each date of each track takes hours for the
  /// history, and sharing one of those is only about 3 times faster. A style is a value, and it
  /// reads a date in about 0.3 microseconds.
  private static let iso8601Style = Date.ISO8601FormatStyle()

  /// The date of an ISO 8601 string, nil if it is not one.
  ///
  /// A date that is written the way a snapshot writes it, `2024-10-25T17:02:56Z`, is read by hand,
  /// which is much faster than the style, and every other string is left to the style.
  package var iso8601Date: Date? {
    if let date = utf8.withContiguousStorageIfAvailable({ Self.iso8601Date(of: $0) }) ?? nil {
      return date
    }
    return try? Self.iso8601Style.parse(self)
  }

  /// The date of `YYYY-MM-DDTHH:MM:SSZ` in UTC, nil for anything else, and for what the style
  /// might read differently: a year before the Gregorian calendar, or a leap second.
  private static func iso8601Date(of b: UnsafeBufferPointer<UInt8>) -> Date? {
    guard b.count == 20, b[4] == 0x2D, b[7] == 0x2D, b[10] == 0x54, b[13] == 0x3A, b[16] == 0x3A,
      b[19] == 0x5A
    else { return nil }
    func digits(_ start: Int, _ count: Int) -> Int? {
      var value = 0
      for index in start..<(start + count) {
        let digit = Int(b[index]) - 0x30
        guard digit >= 0 && digit <= 9 else { return nil }
        value = value * 10 + digit
      }
      return value
    }
    guard let year = digits(0, 4), let month = digits(5, 2), let day = digits(8, 2),
      let hour = digits(11, 2), let minute = digits(14, 2), let second = digits(17, 2),
      year >= 1583, (1...12).contains(month), hour < 24, minute < 60, second < 60
    else { return nil }
    let isLeap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
    let monthDays = [31, isLeap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    guard day >= 1 && day <= monthDays[month - 1] else { return nil }

    // The days from 1970-01-01 to the date, by counting from March, so the leap day is last.
    let shifted = month <= 2 ? year - 1 : year
    let era = shifted / 400
    let yearOfEra = shifted - era * 400
    let dayOfYear = (153 * (month > 2 ? month - 3 : month + 9) + 2) / 5 + day - 1
    let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
    let days = era * 146_097 + dayOfEra - 719_468
    return Date(
      timeIntervalSince1970: TimeInterval(days * 86_400 + hour * 3_600 + minute * 60 + second))
  }
}
