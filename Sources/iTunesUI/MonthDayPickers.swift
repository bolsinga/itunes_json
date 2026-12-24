//
//  MonthDayPickers.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import SwiftUI

/// The pickers of the month and the day of a date.
struct MonthDayPickers: View {
  let date: OnThisDate
  @Binding var month: Int
  @Binding var day: Int

  @Environment(\.locale) private var locale

  var body: some View {
    Picker(selection: $month) {
      ForEach(1...12, id: \.self) {
        Text(ReportWording.monthName($0, locale: locale)).tag($0)
      }
    } label: {
      Text("Month", bundle: #bundle, comment: "The label of the picker of the month of a date.")
    }
    Picker(selection: $day) {
      ForEach(1...OnThisDate.days(in: date.month), id: \.self) {
        Text($0.formatted(.number.locale(locale))).tag($0)
      }
    } label: {
      Text("Day", bundle: #bundle, comment: "The label of the picker of the day of a date.")
    }
  }
}
