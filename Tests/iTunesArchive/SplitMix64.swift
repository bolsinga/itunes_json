//
//  SplitMix64.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

/// A generator of random numbers that gives the same numbers on every platform, for the seeded
/// histories of the backtests.
struct SplitMix64 {
  var state: UInt64

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }

  /// A number from 0 up to, and not with, 1.
  mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
