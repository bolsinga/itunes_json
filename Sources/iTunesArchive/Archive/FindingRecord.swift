//
//  FindingRecord.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

/// A row of the `findings` table.
struct FindingRecord: Hashable, Sendable {
  let tag: String
  let persistentID: UInt?
  let code: String
  let detail: String
}
