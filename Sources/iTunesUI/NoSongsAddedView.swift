//
//  NoSongsAddedView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import SwiftUI

/// What the Added report shows when the archive has no songs with a date added.
struct NoSongsAddedView: View {
  var body: some View {
    ContentUnavailableView {
      Label {
        Text(
          "No Songs Added", bundle: #bundle,
          comment: "The title shown when the archive has no songs added.")
      } icon: {
        Image(systemName: "music.note.list")
      }
    } description: {
      Text(
        "The archive has no songs with a date added.", bundle: #bundle,
        comment: "Why the report of the songs added is empty.")
    }
  }
}
