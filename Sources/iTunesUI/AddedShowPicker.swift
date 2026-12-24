//
//  AddedShowPicker.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import SwiftUI

/// The picker of what the Added report shows, which is hidden while there is only one thing.
struct AddedShowPicker: View {
  /// The raw value of an `AddedShow`.
  @Binding var show: String

  var body: some View {
    if AddedShow.allCases.count > 1 {
      Picker(selection: $show) {
        ForEach(AddedShow.allCases, id: \.rawValue) { Text($0.name).tag($0.rawValue) }
      } label: {
        Text("Show", bundle: #bundle, comment: "The label of the picker of what the report shows.")
      }
      .fixedSize()
    }
  }
}
