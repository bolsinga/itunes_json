//
//  ChangeFormatStyles.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// How many times as much, in a locale: one decimal below 10 and whole above, as "1.4×" or "12×".
/// A ratio with no end is "no upper end".
///
///     change.ratio.formatted(.times)
struct RatioFormatStyle: FormatStyle {
  var locale: Locale = .current

  func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  func format(_ ratio: Double) -> String {
    guard ratio.isFinite else {
      return String(
        localized: LocalizedStringResource(
          "no upper end", locale: locale, bundle: #bundle,
          comment: "The top of a range of a change that has no limit."))
    }
    let number = ratio.formatted(
      .number.precision(.fractionLength(ratio < 10 ? 1 : 0)).locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(number)×", locale: locale, bundle: #bundle,
        comment: "How many times as much, such as 1.4×. The variable is a number."))
  }
}

extension FormatStyle where Self == RatioFormatStyle {
  static var times: Self { RatioFormatStyle() }
}

/// A share as a whole percent in a locale, as "40%", with a share below 1% as "<1%" so that it does
/// not read as none. A share with no end is "no upper end".
///
///     change.ratio.formatted(.roughPercent)
struct RoughPercentFormatStyle: FormatStyle {
  var locale: Locale = .current

  func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  func format(_ share: Double) -> String {
    guard share.isFinite else { return 1.0.formatted(RatioFormatStyle(locale: locale)) }
    guard share >= 0.01 else {
      let one = 0.01.formatted(.percent.locale(locale))
      return String(
        localized: LocalizedStringResource(
          "<\(one)", locale: locale, bundle: #bundle,
          comment: "Less than a percentage, such as <1%. The variable is a percentage."))
    }
    return share.formatted(.percent.precision(.fractionLength(0)).locale(locale))
  }
}

extension FormatStyle where Self == RoughPercentFormatStyle {
  static var roughPercent: Self { RoughPercentFormatStyle() }
}

/// A number of plays, which can have fractions of estimated plays in it, as a whole number in a
/// locale. A fraction below one half is "<1", and not 0, so that a play that is there is not
/// hidden.
///
///     change.before.formatted(.approximate)
struct ApproximateCountFormatStyle: FormatStyle {
  var locale: Locale = .current

  func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  func format(_ plays: Double) -> String {
    guard plays > 0 else { return 0.formatted(.number.locale(locale)) }
    guard plays >= 0.5 else {
      let one = 1.formatted(.number.locale(locale))
      return String(
        localized: LocalizedStringResource(
          "<\(one)", locale: locale, bundle: #bundle,
          comment: "Less than a number, such as <1. The variable is a number."))
    }
    return Int(plays.rounded()).formatted(.number.locale(locale))
  }
}

extension FormatStyle where Self == ApproximateCountFormatStyle {
  static var approximate: Self { ApproximateCountFormatStyle() }
}

/// The days of a window in a time zone and a locale, as "Sep 20 – Dec 18, 2026". The end of a window
/// is the start of the day after it, so the last day is the one before.
///
///     window.formatted(DayRangeFormatStyle(timeZone: timeZone))
struct DayRangeFormatStyle: FormatStyle {
  var timeZone: TimeZone
  var locale: Locale = .current

  func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  func format(_ window: DateInterval) -> String {
    let last = max(window.start, window.end.addingTimeInterval(-1))
    return (window.start..<last).formatted(
      Date.IntervalFormatStyle(locale: locale, timeZone: timeZone).month(.abbreviated).day().year())
  }
}

/// The years, months or days of some periods in a time zone and a locale, as "2016 – 2025",
/// "Jul 2016 – Jun 2026" or "Dec 19, 2015 – Dec 18, 2026". The periods are whole years when they
/// start on January 1 and end on a January 1, and whole months when they start and end on the
/// first of a month. The last day is the one before the end.
///
///     DateInterval(start: first.start, end: last.end).formatted(PeriodSpanFormatStyle(timeZone: zone))
struct PeriodSpanFormatStyle: FormatStyle {
  var timeZone: TimeZone
  var locale: Locale = .current

  func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  func format(_ span: DateInterval) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let last = max(span.start, span.end.addingTimeInterval(-1))
    let style = Date.IntervalFormatStyle(locale: locale, timeZone: timeZone)
    let onFirstDays =
      calendar.component(.day, from: span.start) == 1
      && calendar.component(.day, from: span.end) == 1
    guard onFirstDays else {
      return (span.start..<last).formatted(style.month(.abbreviated).day().year())
    }
    let wholeYears =
      calendar.component(.month, from: span.start) == 1
      && calendar.component(.month, from: span.end) == 1
    return (span.start..<last).formatted(
      wholeYears ? style.year() : style.month(.abbreviated).year())
  }
}

extension DateInterval {
  /// The interval formatted by `style`, as `Date.formatted(_:)` does for a date.
  func formatted<Style: FormatStyle>(_ style: Style) -> Style.FormatOutput
  where Style.FormatInput == DateInterval {
    style.format(self)
  }
}
