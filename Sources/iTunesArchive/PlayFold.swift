//
//  PlayFold.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

/// What one snapshot shows for one song. A missing count is 0. The date is the ISO 8601 `playDateUTC`.
package struct PlayObservation: Hashable, Sendable {
  package let count: Int
  package let date: String?

  package init(
    count: Int,
    date: String?
  ) {
    self.count = count
    self.date = date
  }
}

/// The last count and date the fold accepted as a baseline. The count is Music's own, so it can be 0 with a date, when Music
/// dropped the count and kept the date. `seenDate` is empty only while `seenCount` is 0 and no date has been seen.
package struct PlayState: Hashable, Sendable {
  package var seenCount: Int
  package var seenDate: String
}

/// The observations the fold does not apply in full.
package enum PlayFindingCode: String, CaseIterable, Hashable, Sendable {
  case noPlayDate
  case countUpDateNotForward
  case countReset
  case countDecreased
  case dateForwardNoCount
  case dateBackward
}

/// Enough to apply an observation differently later: the state before, the observation, and what the fold did.
package struct PlayFinding: Hashable, Sendable {
  package let code: PlayFindingCode
  package let before: PlayState?
  package let observation: PlayObservation
  package let playsAdded: Int
  package let after: PlayState?
}

package struct PlayStep: Sendable {
  /// The state after the observation. `nil` when the song has never been played.
  package let state: PlayState?
  /// The play to add, the last known date and the plays since the previous row.
  package let play: (date: String, delta: Int)?
  package let finding: PlayFinding?
}

private enum DateOrder {
  /// There is no usable date.
  case empty
  /// Later than the seen date by more than the quirk.
  case forward
  /// Equal to the seen date, up to the quirk.
  case same
  /// Earlier than the seen date by more than the quirk.
  case back
}

extension PlayObservation {
  fileprivate func order(after seenDate: String) -> DateOrder {
    guard let date, let new = date.iso8601Date else { return .empty }
    // An empty seen date is earlier than any date.
    guard !seenDate.isEmpty, let seen = seenDate.iso8601Date else {
      return .forward
    }
    // The same text is the same date.
    if date == seenDate { return .same }
    switch seen.compareQuirk(new) {
    case .orderedAscending: return .forward
    case .orderedSame, .orderedSameQuirk: return .same
    case .orderedDescending: return .back
    }
  }
}

/// Fold one observation into a song's state, by the nine cases of RFC 0005, in order.
package func foldPlayObservation(_ state: PlayState?, _ observation: PlayObservation) -> PlayStep {
  let seen = state ?? PlayState(seenCount: 0, seenDate: "")
  let order = observation.order(after: seen.seenDate)
  // The count is Music's own. It is what is compared, and what the baseline becomes. A count of 0
  // with a date is read as one play only where a play is added: a first sighting, and a reset. If
  // it were also the baseline, the next real play (a count of 1 with a later date) would look like
  // no change in the count, and would not be added.
  let c = observation.count

  func result(
    _ code: PlayFindingCode?, state new: PlayState?, play: (date: String, delta: Int)? = nil
  ) -> PlayStep {
    PlayStep(
      state: new, play: play,
      finding: code.map {
        PlayFinding(
          code: $0, before: state, observation: observation, playsAdded: play?.delta ?? 0,
          after: new)
      })
  }

  if state == nil {
    if order == .empty {
      if c > 0 {  // 2
        return result(.noPlayDate, state: PlayState(seenCount: 0, seenDate: ""))
      }
      // Never played, and no state.
      return result(nil, state: nil)
    }
    // 1
    let date = observation.date!
    return result(nil, state: PlayState(seenCount: c, seenDate: date), play: (date, max(c, 1)))
  }

  if c == seen.seenCount {
    switch order {
    case .empty, .same:  // 3
      return result(nil, state: seen)
    case .forward:  // 8
      return result(
        .dateForwardNoCount,
        state: PlayState(seenCount: seen.seenCount, seenDate: observation.date!))
    case .back:  // 9
      return result(.dateBackward, state: seen)
    }
  }

  if c > seen.seenCount {
    if order == .forward {  // 4
      let date = observation.date!
      return result(
        nil, state: PlayState(seenCount: c, seenDate: date), play: (date, c - seen.seenCount))
    }
    return result(.countUpDateNotForward, state: seen)  // 5
  }

  if order == .forward {  // 6
    let date = observation.date!
    return result(
      .countReset, state: PlayState(seenCount: c, seenDate: date), play: (date, max(c, 1)))
  }
  // 7
  return result(.countDecreased, state: PlayState(seenCount: c, seenDate: seen.seenDate))
}
