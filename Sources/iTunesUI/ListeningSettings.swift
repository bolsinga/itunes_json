//
//  ListeningSettings.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import iTunesArchive

/// What the window gives the analyses of RFC 0008. The library has no start for the history. The
/// window has one, which a person changes, and keeps it as a year.
public enum ListeningSettings {
  /// Where it is kept, for `@AppStorage`.
  public static let sinceYearKey = "listening.sinceYear"
  /// The year that the first chart starts in, until it is changed. 0 is all of the history.
  public static let defaultSinceYear = 2015

  /// The policy for a stored year. A year that is not one, such as 0 or a negative number, is all
  /// of the history.
  public static func policy(sinceYear: Int, timeZone: TimeZone = .current) -> ListeningPolicy {
    sinceYear > 0
      ? ListeningPolicy(timeZone: timeZone, sinceYear: sinceYear) : .all(timeZone: timeZone)
  }
}
