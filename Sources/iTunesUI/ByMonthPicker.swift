//
//  ByMonthPicker.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/23/26.
//

import SwiftUI

/// Whether By Month shows the months of a year, the typical year of all of them, or the levels of
/// the plays a month.
struct ByMonthPicker: View {
  enum Shown: String, CaseIterable {
    case year
    case typicalYear
    case levels
  }

  /// A stored choice that is not known is the year.
  static func valid(_ stored: String) -> Shown { Shown(rawValue: stored) ?? .year }

  @Binding var selection: String

  var body: some View {
    Picker(selection: $selection) {
      Text(
        "Year", bundle: #bundle,
        comment: "A choice in By Month to show the plays of each month of one year."
      )
      .tag(Shown.year.rawValue)
      Text(
        "Typical Year", bundle: #bundle,
        comment:
          "A choice in By Month to show how far the plays of each month of the year are from the trend."
      )
      .tag(Shown.typicalYear.rawValue)
      Text(
        "Levels", bundle: #bundle,
        comment:
          "A choice in By Month to show the levels that the plays a month fall into, and where they change."
      )
      .tag(Shown.levels.rawValue)
    } label: {
      Text("Show", bundle: #bundle, comment: "The label of the picker of what the report shows.")
    }
    .pickerStyle(.segmented)
    .labelsHidden()
    .fixedSize()
  }
}
