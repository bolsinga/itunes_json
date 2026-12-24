//
//  InLibraryToggle.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import SwiftUI

/// The option of the Added report that leaves out the songs that are no longer in the library
/// (RFC 0008, Step 7). Without it they are counted, since the report is a history of additions.
struct InLibraryToggle: View {
  @Binding var isOn: Bool

  var body: some View {
    Toggle(isOn: $isOn) {
      Text(
        "Only Songs Still in the Library", bundle: #bundle,
        comment:
          "The label of an option of the report of the songs added: when it is on, songs that were removed from the library are left out."
      )
    }
    .fixedSize()
  }
}
