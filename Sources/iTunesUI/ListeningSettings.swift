//
//  ListeningSettings.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import iTunesArchive

/// What the window gives the analyses of RFC 0008. The library has no start for the history. The
/// window has one, as a year. It is not kept anywhere until there is a control for it.
public enum ListeningSettings {
  /// The year that the history starts in. 0 is all of the history.
  public static let defaultSinceYear = 2015

  /// The policy for a year. A year that is not one, such as 0 or a negative number, is all of the
  /// history.
  public static func policy(sinceYear: Int, timeZone: TimeZone = .current) -> ListeningPolicy {
    sinceYear > 0
      ? ListeningPolicy(timeZone: timeZone, sinceYear: sinceYear) : .all(timeZone: timeZone)
  }
}
