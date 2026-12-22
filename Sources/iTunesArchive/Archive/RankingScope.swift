//
//  RankingScope.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation

/// What a ranking is over: the years of the whole range, or the months of one year.
package enum RankingScope: Sendable, Hashable {
  case years
  case months(year: Int)
}
