//
//  PlayFinding.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

/// Enough to apply an observation differently later: the state before, the observation, and what the fold did.
struct PlayFinding: Hashable, Sendable {
  let code: PlayFindingCode
  let before: PlayState?
  let observation: PlayObservation
  let playsAdded: Int
  let after: PlayState?
}
