//
//  NoPlaysView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import SwiftUI

/// What a report shows when the history has no plays with a time.
struct NoPlaysView: View {
  let systemImage: String
  @Environment(\.locale) private var locale

  var body: some View {
    ContentUnavailableView {
      Label {
        Text("No Plays", bundle: #bundle, comment: "The title shown when a report has no plays.")
      } icon: {
        Image(systemName: systemImage)
      }
    } description: {
      Text(ReportWording.noPlaysWithTime(locale: locale))
    }
  }
}
