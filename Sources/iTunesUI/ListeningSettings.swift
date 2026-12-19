//
//  ListeningSettings.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import iTunesArchive

/// What the window gives the analyses of RFC 0008. The library has no start for the history. The
/// window has one, as a year, which a person changes in the settings of the app.
public enum ListeningSettings {
  /// Where it is kept, for `@AppStorage`. The reports and the settings share it.
  public static let sinceYearKey = "listening.sinceYear"
  /// The year that the history starts in. 0 is all of the history.
  public static let defaultSinceYear = 2015

  /// Where it is kept, for `@AppStorage`: whether By Year shows the snapshots of each year: a
  /// chart, a count in each row of its list and a column of its Markdown. The snapshots are how the plays were found, which is for looking into the plays and not
  /// for looking at the music, so it is off to begin with.
  public static let showSnapshotsKey = "reports.showSnapshots"
  public static let defaultShowSnapshots = false

  /// Where it is kept, for `@AppStorage`: whether By Year spreads the plays that have no time over
  /// the time that they were played in (RFC 0008, Step 2), and shows them beside the plays that
  /// have one. It is a model, so it is off to begin with, and By Year has the plays of the archive.
  public static let estimatePlaysKey = "reports.estimatePlays"
  public static let defaultEstimatePlays = false

  /// The policy for a year. A year that is not one, such as 0 or a negative number, is all of the
  /// history.
  public static func policy(sinceYear: Int, timeZone: TimeZone = .current) -> ListeningPolicy {
    sinceYear > 0
      ? ListeningPolicy(timeZone: timeZone, sinceYear: sinceYear) : .all(timeZone: timeZone)
  }

  /// The years that the start can be: 0 for all of the history, then the years from 30 before
  /// `now` to its year, newest first. A stored year that is outside them is kept, so that the
  /// picker always has a tag for what it shows.
  public static func sinceYearOptions(including stored: Int, now: Date = .now) -> [Int] {
    let thisYear = Calendar(identifier: .gregorian).component(.year, from: now)
    var years = Array((thisYear - 30)...thisYear)
    if stored > 0 && !years.contains(stored) { years.append(stored) }
    return [0] + years.sorted(by: >)
  }

  /// A stored year as a start the picker has: one that is not a year is 0, all of the history.
  public static func validSinceYear(_ stored: Int) -> Int { max(stored, 0) }
}
