//
//  RankingSubject.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

package enum RankingSubject: String, Sendable, CaseIterable, Codable {
  case artist
  case album
  case song
}
