//
//  AddedShow.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import SwiftUI

/// What the Added report shows.
enum AddedShow: String, CaseIterable {
  case years
  case months
  case calendar
  case onThisDate

  var name: LocalizedStringResource {
    switch self {
    case .years:
      LocalizedStringResource(
        "Years", bundle: #bundle,
        comment: "A choice of the report of the songs added: the songs added each year.")
    case .months:
      LocalizedStringResource(
        "Months", bundle: #bundle,
        comment:
          "A choice of the report of the songs added: the songs added in each month of a year."
      )
    case .calendar:
      LocalizedStringResource(
        "Calendar", bundle: #bundle,
        comment: "A choice of the report of the songs added: the songs added on each day of a year."
      )
    case .onThisDate:
      LocalizedStringResource(
        "On This Date", bundle: #bundle,
        comment:
          "A choice of the report of the songs added: the songs added on a date in each year."
      )
    }
  }
}
