//
//  Decodable+Array.swift
//
//
//  Created by Greg Bolsinga on 12/11/23.
//

import Foundation

private enum JSONDecodingError: Error {
  case stringEncodingError
}

extension Decodable {
  package static func array(from url: URL) throws -> [Self] {
    try array(from: try Data(contentsOf: url, options: .mappedIfSafe))
  }

  package static func array(from data: Data) throws -> [Self] {
    let decoder = JSONDecoder()
    return try decoder.decode([Self].self, from: data)
  }

  package static func array(from source: String) throws -> [Self] {
    guard let data = source.data(using: .utf8) else { throw JSONDecodingError.stringEncodingError }

    return try array(from: data)
  }
}

extension Track {
  /// The tracks of the JSON of a snapshot. They are read by hand when the JSON is the regular one
  /// that `JSONEncoder` writes, which is much faster, and with `JSONDecoder` when it is not, so
  /// the tracks and the errors are the ones `JSONDecoder` gives.
  package static func snapshot(from data: Data) throws -> [Track] {
    if let tracks = TrackJSONReader.tracks(in: data) { return tracks }
    return try array(from: data)
  }
}
