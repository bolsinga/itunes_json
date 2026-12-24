//
//  CatalogAttributes.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

/// The required numbers of one track in one snapshot. A nil is a number that was absent, zero or
/// negative there.
struct CatalogAttributes: Hashable, Codable, Sendable {
  var trackNumber: Int?
  var trackCount: Int?
  var year: Int?
  var duration: Int?

  init(
    trackNumber: Int? = nil, trackCount: Int? = nil, year: Int? = nil, duration: Int? = nil
  ) {
    self.trackNumber = trackNumber.positive
    self.trackCount = trackCount.positive
    self.year = year.positive
    self.duration = duration.positive
  }

  init(_ track: Track) {
    self.init(
      trackNumber: track.trackNumber, trackCount: track.trackCount, year: track.year,
      duration: track.totalTime)
  }

  /// Given the attributes of a track in each snapshot that has it, oldest first, gives each
  /// attribute from the newest snapshot in which it is valid (RFC 0005, "Newest valid value"). An
  /// attribute that was never valid is nil.
  ///
  /// `CatalogReduction.invalid` is per snapshot. The RFC excludes a track only when it lacks a
  /// number in every snapshot that has it, which is when this still has a nil attribute. Seeing
  /// every snapshot is for the caller to do.
  static func newestValid(oldestFirst snapshots: [CatalogAttributes]) -> CatalogAttributes {
    var merged = CatalogAttributes()
    for attributes in snapshots {
      merged.trackNumber = attributes.trackNumber ?? merged.trackNumber
      merged.trackCount = attributes.trackCount ?? merged.trackCount
      merged.year = attributes.year ?? merged.year
      merged.duration = attributes.duration ?? merged.duration
    }
    return merged
  }
}
