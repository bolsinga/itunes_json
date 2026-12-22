//
//  BindingShowingTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import SwiftUI
import Testing

@testable import iTunesArchive
@testable import iTunesUI

@MainActor
struct BindingShowingTests {
  @Test func aStoredValueThatDoesNotFitIsShownAsTheFallbackAndIsNotChanged() {
    var stored = "gone"
    let binding = Binding(get: { stored }, set: { stored = $0 })
      .showing { RankingSubject.validRaw($0, fallback: .artist) }
    #expect(binding.wrappedValue == "artist")
    #expect(stored == "gone")
    binding.wrappedValue = "song"
    #expect(stored == "song" && binding.wrappedValue == "song")
  }

  @Test func aCaseIsShownAsItIs() {
    #expect(RankingMeasure.validRaw("time", fallback: .plays) == "time")
    #expect(RankingMeasure.validRaw("", fallback: .plays) == "plays")
  }
}
