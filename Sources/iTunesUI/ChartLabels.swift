//
//  ChartLabels.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// The labels of the values of the charts, which VoiceOver and Audio Graphs read.
enum ChartLabels {
  static let year = LocalizedStringResource(
    "Year", bundle: #bundle, comment: "The label of the years of a chart.")
  static let month = LocalizedStringResource(
    "Month", bundle: #bundle, comment: "The label of the months of a chart.")
  static let plays = LocalizedStringResource(
    "Plays", bundle: #bundle,
    comment: "The label of the axis of a chart of the times that songs were played.")
  static let againstTrend = LocalizedStringResource(
    "Against Trend", bundle: #bundle,
    comment:
      "The label of the axis of a chart of how far the plays of each month are from the trend."
  )
  static let hours = LocalizedStringResource(
    "Hours", bundle: #bundle, comment: "The label of the axis of a chart of the hours of play time."
  )
  static let snapshots = LocalizedStringResource(
    "Snapshots", bundle: #bundle,
    comment: "The label of the axis of a chart of how many snapshots were taken.")
  static let place = LocalizedStringResource(
    "Place", bundle: #bundle,
    comment: "The label of the axis of a chart of the places of artists or albums, 1 at the top.")
  static let period = LocalizedStringResource(
    "Period", bundle: #bundle, comment: "The label of the years or months of a chart of places.")
  static let name = LocalizedStringResource(
    "Name", bundle: #bundle, comment: "The label of the artists or albums of a chart.")
  static let start = LocalizedStringResource(
    "Start", bundle: #bundle, comment: "The label of the bottom of a bar of a chart.")
  static let dated = LocalizedStringResource(
    "Dated", bundle: #bundle,
    comment: "The label of the part of a bar of the plays that have a date.")
  static let estimated = LocalizedStringResource(
    "Estimated", bundle: #bundle,
    comment: "The label of the part of a bar of the plays that are estimated.")
}
