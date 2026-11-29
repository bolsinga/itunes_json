//
//  Destination+Data.swift
//
//
//  Created by Greg Bolsinga on 12/7/23.
//

import Foundation

extension Destination {
  func data(for tracks: [Track]) throws -> Data {
    try tracks.jsonData()
  }
}
