//
//  PlayFindingCode.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

/// The observations the fold does not apply in full.
enum PlayFindingCode: String, CaseIterable, Hashable, Sendable {
  case noPlayDate
  case countUpDateNotForward
  case countReset
  case countDecreased
  case dateForwardNoCount
  case dateBackward
}
