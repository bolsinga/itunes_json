//
//  Track+Reduce.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 10/21/24.
//

import Foundation

extension Track {
  package var reducedTrack: Track? {
    guard self.isMusic else { return nil }
    return self.pruned
  }
}
