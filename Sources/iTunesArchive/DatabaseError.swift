//
//  DatabaseError.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/5/24.
//

import Foundation

enum DatabaseError: Error {
  case cannotOpen(String)
  case cannotSetJournalMode(String)
  case cannotEnableSynchrounsNormal(String)
  case cannotExecute(String)
  case cannotPrepare(String)
  case cannotBind(String)
  case cannotStep(String)
  /// A read-only connection found a hot journal, which a crashed update left. Only a read-write
  /// open rolls it back.
  case hotJournal(String)
  case noColumnName(Int)
  case unimplementedColumnType(Int)
  case noColumnText(Int)
  case memoryError
  case missingColumn(String)
  case unexpectedValue(column: String, expected: String)
}
