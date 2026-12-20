//
//  ChangesWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import iTunesArchive

/// What the Changes report says, in plain words, for the rows, VoiceOver and the Markdown alike, so
/// that they say the same thing.
enum ChangesWording {
  /// From this share of estimated plays, a note says how many there are.
  static let noteShare = 0.05
  /// From this share, a warning at the top says that the changes are less sure.
  static let warningShare = 0.25

  /// How many times as much: one decimal below 10, whole above, as "1.4×" or "12×".
  static func times(_ ratio: Double) -> String {
    guard ratio.isFinite else { return "no upper end" }
    let digits = ratio < 10 ? 1 : 0
    return ratio.formatted(.number.precision(.fractionLength(digits))) + "×"
  }

  /// A share of as much as before, as "40%", since "0.4×" reads badly. Below 1% it is "<1%".
  static func percent(_ ratio: Double) -> String {
    guard ratio >= 0.01 else { return "<1%" }
    return (ratio * 100).rounded().formatted() + "%"
  }

  /// A count of plays, which can have fractions of estimated plays in it, as a whole number. A
  /// fraction below one half is "<1", and not 0, so that a play that is there is not hidden.
  static func plays(_ plays: Double) -> String {
    guard plays > 0 else { return "0" }
    guard plays >= 0.5 else { return "<1" }
    return Int(plays.rounded()).formatted()
  }

  /// "12 → 31".
  static func beforeAndLately(_ change: ItemChange) -> String {
    "\(plays(change.before)) → \(plays(change.lately))"
  }

  /// The change in words, with its range, as "At least 1.4× as much, likely about 2.1× (99% range
  /// 1.4× to 3.5×)".
  static func words(for change: ItemChange, level: Double) -> String {
    let level = (level * 100).rounded().formatted() + "%"
    if change.range.lowerBound > 1 {
      let upper =
        change.range.upperBound.isFinite ? "to \(times(change.range.upperBound))" : "and up"
      return
        "At least \(times(change.range.lowerBound)) as much, likely about \(times(change.ratio)) (\(level) range \(times(change.range.lowerBound)) \(upper))"
    }
    return
      "At most \(percent(change.range.upperBound)) as much, likely about \(percent(change.ratio)) (\(level) range \(percent(change.range.lowerBound)) to \(percent(change.range.upperBound)))"
  }

  /// What VoiceOver reads for a row: the words and the plays.
  static func accessibilityValue(for change: ItemChange, level: Double) -> String {
    "\(words(for: change, level: level)). \(plays(change.before)) plays before, \(plays(change.lately)) lately."
  }

  /// "Artists" or "Albums".
  static func name(of subject: RankingSubject) -> String {
    subject == .album ? "Albums" : "Artists"
  }

  /// The days of a window, as "Sep 20, 2026 – Dec 18, 2026". The end of a window is the start of
  /// the day after it, so the last day is the one before.
  static func days(of window: DateInterval, timeZone: TimeZone) -> String {
    let style = Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: timeZone)
    let last = window.end.addingTimeInterval(-1)
    return "\(window.start.formatted(style)) – \(last.formatted(style))"
  }

  /// "Artists, Sep 20, 2026 – Dec 18, 2026, against Jun 22, 2026 – Sep 19, 2026".
  static func title(of changes: RisingAndFalling, timeZone: TimeZone) -> String {
    "\(name(of: changes.subject)), \(days(of: changes.lately, timeZone: timeZone)), against \(days(of: changes.before, timeZone: timeZone))"
  }

  /// The share of the plays that are estimated, as "12%".
  static func estimatedShare(of changes: RisingAndFalling) -> String {
    changes.estimatedShare.formatted(.percent.precision(.fractionLength(0)))
  }

  /// A warning when so many plays are estimated that the changes are less sure, or nil.
  static func warning(for changes: RisingAndFalling) -> String? {
    guard changes.estimatedShare > warningShare else { return nil }
    return
      "\(estimatedShare(of: changes)) of these plays have no time and are estimated, because the snapshots are far apart, so these changes are less sure."
  }

  /// What a list says when nothing is in it.
  static func nothing(rising: Bool) -> String {
    rising ? "Nothing was clearly played more." : "Nothing was clearly played less."
  }

  /// What a list that is cut at the limit says of the rest, or nil.
  static func more(_ count: Int, rising: Bool) -> String? {
    guard count > 0 else { return nil }
    return "…and \(count.formatted()) more were clearly played \(rising ? "more" : "less")."
  }

  /// The notes under the lists, in the order they are shown.
  static func notes(for changes: RisingAndFalling) -> [String] {
    let things = name(of: changes.subject).lowercased()
    let level = (changes.level * 100).rounded().formatted()
    var notes = [
      "Plays are compared as a share of all your listening, so playing more music overall does not make everything rise.",
      "Something with few plays counts as typical until it has more.",
    ]
    if changes.unsureRising > 0 || changes.unsureFalling > 0 {
      notes.append(
        "\(changes.unsureRising.formatted()) more were played more, and \(changes.unsureFalling.formatted()) less, but with too few plays to be sure."
      )
    }
    notes.append(
      "Each range holds the real change \(level) times in 100, so with hundreds of \(things) a few may be listed by chance."
    )
    notes.append(
      "Plays come in runs, such as an album played through, so the ranges are as wide as the runs make them."
    )
    if changes.estimatedShare >= noteShare && changes.estimatedShare <= warningShare {
      notes.append(
        "\(estimatedShare(of: changes)) of these plays have no time and are estimated from the snapshots."
      )
    }
    return notes
  }
}
