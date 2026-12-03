//
//  PlaysPerYearModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Observation
import iTunesArchive

/// The plays of each year of an archive.
@Observable
@MainActor
public final class PlaysPerYearModel {
  public private(set) var years: [YearPlays] = []
  public private(set) var failure: String?

  private let reader: any ArchiveReading

  public init(reader: any ArchiveReading) {
    self.reader = reader
  }

  public func load() async {
    do {
      years = try await reader.playsPerYear()
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      failure = String(describing: error)
    }
  }
}
