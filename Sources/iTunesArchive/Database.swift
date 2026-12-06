//
//  Database.swift
//
//
//  Created by Greg Bolsinga on 1/5/24.
//

import Foundation

#if canImport(SQLite3)
  import SQLite3
#else
  import CSQLite
#endif

#if canImport(os)
  import os
#endif

package enum DatabaseError: Error {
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

extension DatabaseHandle {
  fileprivate var sqlError: String {
    "\(String(cString: sqlite3_errmsg(self), encoding: .utf8) ?? "unknown") \(sqlite3_errcode(self))"
  }

  /// `SQLITE_READONLY_ROLLBACK`, which Swift does not import because it is a macro of an
  /// expression. It is the result of a read-only connection that finds a hot journal, at the first
  /// `prepare` of a connection and at the `step` of one that has read the schema before.
  fileprivate var isHotJournal: Bool {
    sqlite3_extended_errcode(self) == SQLITE_READONLY | (3 << 8)
  }
}

package typealias DatabaseHandle = OpaquePointer
package typealias StatementHandle = OpaquePointer

package actor Database {
  package enum Value: CustomStringConvertible, Sendable {
    case integer(Int64)
    case string(String)
    case null

    package func bind(
      statementHandle: StatementHandle, index: Int, errorStringBuilder: () -> String
    )
      throws
    {
      let result =
        switch self {
        case .string(let string):
          sqlite3_bind_text(statementHandle, Int32(index), string, -1, Self.sqliteTransient)
        case .integer(let integer):
          sqlite3_bind_int64(statementHandle, Int32(index), integer)
        case .null:
          sqlite3_bind_null(statementHandle, Int32(index))
        }

      guard result == SQLITE_OK else {
        throw DatabaseError.cannotBind("\(errorStringBuilder()) - \(self.description) - \(index)")
      }
    }

    package var description: String {
      switch self {
      case .integer(let int64):
        return "\(int64)"
      case .string(let string):
        return string
      case .null:
        return "NULL"
      }
    }

    package var integer: Int64? {
      switch self {
      case .integer(let int64):
        int64
      case .string(_), .null:
        nil
      }
    }

    package var string: String? {
      switch self {
      case .integer(_), .null:
        nil
      case .string(let string):
        string
      }
    }

    static private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
  }

  package typealias Column = (column: String, value: Value)
  package typealias Row = [Column]

  fileprivate struct Logging {
    let open: Logger
    let close: Logger
    let exec: Logger
    let prepare: Logger
    let step: Logger
    let reset: Logger
    let clear: Logger
    let finalize: Logger
    let bind: Logger

    init(token: String?) {
      self.open = Logger(type: "sql", category: "open", token: token)
      self.close = Logger(type: "sql", category: "close", token: token)
      self.exec = Logger(type: "sql", category: "exec", token: token)
      self.prepare = Logger(type: "sql", category: "prepare", token: token)
      self.step = Logger(type: "sql", category: "step", token: token)
      self.reset = Logger(type: "sql", category: "reset", token: token)
      self.clear = Logger(type: "sql", category: "clear", token: token)
      self.finalize = Logger(type: "sql", category: "finalize", token: token)
      self.bind = Logger(type: "sql", category: "bind", token: token)
    }
  }

  package struct PreparedStatement {
    private let handle: StatementHandle
    private let cString: ContiguousArray<CChar>
    private let offset: Int
    private let logging: Logging

    fileprivate init(
      handle: StatementHandle, cString: ContiguousArray<CChar>, offset: Int, logging: Logging
    ) {
      self.handle = handle
      self.cString = cString
      self.offset = offset
      self.logging = logging
    }

    package init(string: String, db: isolated Database) throws {
      try self.init(cString: string.utf8CString, offset: 0, db: db)
    }

    fileprivate init(cString: ContiguousArray<CChar>, offset: Int, db: isolated Database) throws {
      let (handle, newOffset) = try cString.withUnsafeBufferPointer { buffer in
        guard let baseAddress = buffer.baseAddress else {
          throw DatabaseError.memoryError
        }

        var statementHandle: StatementHandle?
        var remainderPtr: UnsafePointer<CChar>?

        let offsetCopy = offset

        let result = sqlite3_prepare_v3(
          db.handle, baseAddress + offset, -1, UInt32(SQLITE_PREPARE_PERSISTENT),
          &statementHandle, &remainderPtr)

        guard result == SQLITE_OK, let statementHandle else {
          db.logging.prepare.error(
            "\(String(cString: baseAddress + offsetCopy), privacy: .public) (result: \(result, privacy: .public))"
          )
          if db.handle.isHotJournal { throw DatabaseError.hotJournal(db.handle.sqlError) }
          throw DatabaseError.cannotPrepare(db.handle.sqlError)
        }

        let newOffset = remainderPtr! - baseAddress
        return (statementHandle, newOffset)
      }
      self.init(handle: handle, cString: cString, offset: newOffset, logging: db.logging)
    }

    /// True when there is more than whitespace and semicolons after this statement.
    package var hasRemainder: Bool {
      guard offset < cString.count - 1 else { return false }
      let rest = cString[offset..<(cString.count - 1)].map { UInt8(bitPattern: $0) }
      return !String(decoding: rest, as: UTF8.self).allSatisfy { $0.isWhitespace || $0 == ";" }
    }

    package func next(db: isolated Database) throws -> PreparedStatement? {
      guard offset < cString.count - 1 else { return nil }
      return try PreparedStatement(cString: cString, offset: offset, db: db)
    }

    private var expandedSQL: String {
      String(cString: sqlite3_expanded_sql(handle), encoding: .utf8) ?? "unknown"
    }

    package var parameterCount: Int {
      Int(sqlite3_bind_parameter_count(handle))
    }

    package func close() {
      let result = sqlite3_finalize(handle)
      if result != SQLITE_OK {
        logging.finalize.error("\(result, privacy: .public)")
      }
    }

    package func bind(arguments: [Value], errorStringBuilder: () -> String) throws {
      do {
        for index in 1...arguments.count {
          let value = arguments[index - 1]
          try value.bind(
            statementHandle: handle, index: index, errorStringBuilder: errorStringBuilder)
        }
      } catch {
        logging.bind.error(
          "sql: \(expandedSQL, privacy: .public) error: \(error.localizedDescription, privacy: .public)"
        )
        throw error
      }
    }

    /// Binds every parameter by name. A parameter written `:year` takes the argument `"year"`. A
    /// parameter without a value, a value without a parameter, and a parameter without a name all
    /// throw, so a mistake cannot run the statement with NULLs.
    package func bind(named arguments: [String: Value], errorStringBuilder: () -> String) throws {
      var used = Set<String>()
      for index in stride(from: 1, through: parameterCount, by: 1) {
        guard let pointer = sqlite3_bind_parameter_name(handle, Int32(index)) else {
          throw DatabaseError.cannotBind("\(errorStringBuilder()) - parameter \(index) has no name")
        }
        let name = String(String(cString: pointer).dropFirst())
        guard let value = arguments[name] else {
          throw DatabaseError.cannotBind("\(errorStringBuilder()) - no value for :\(name)")
        }
        try value.bind(
          statementHandle: handle, index: index, errorStringBuilder: errorStringBuilder)
        used.insert(name)
      }
      let unused = Set(arguments.keys).subtracting(used)
      guard unused.isEmpty else {
        throw DatabaseError.cannotBind(
          "\(errorStringBuilder()) - no parameter for \(unused.sorted().joined(separator: ", "))")
      }
    }

    private func columnName(for index: Int32) throws -> String {
      guard let ptr = sqlite3_column_name(handle, index) else {
        throw DatabaseError.noColumnName(Int(index))
      }
      return String(cString: ptr)
    }

    private func columnValue(for index: Int32) throws -> Value {
      switch sqlite3_column_type(handle, index) {
      case SQLITE_NULL:
        return .null
      case SQLITE_INTEGER:
        return .integer(sqlite3_column_int64(handle, index))
      case SQLITE_TEXT:
        guard let ptr = sqlite3_column_text(handle, index) else {
          throw DatabaseError.noColumnText(Int(index))
        }
        return .string(String(cString: ptr))
      default:
        throw DatabaseError.unimplementedColumnType(Int(index))
      }
    }

    private func row(columnCount: Int32, columnNames: inout [String]) throws -> Row {
      var row = Row()

      for index in 0..<columnCount {
        if columnNames.count <= index {
          columnNames.append(try columnName(for: index))
        }
        let column = Column(column: columnNames[Int(index)], value: try columnValue(for: index))
        row.append(column)
      }

      return row
    }

    private func rows() throws -> [Row] {
      let columnCount = sqlite3_column_count(handle)
      guard columnCount != 0 else { return [] }

      var columnNames = [String]()
      var rows = [Row]()

      var result = SQLITE_ROW
      while result == SQLITE_ROW {
        rows.append(try row(columnCount: columnCount, columnNames: &columnNames))

        result = sqlite3_step(handle)
      }
      return rows
    }

    @discardableResult
    package func execute(_ errorStringBuilder: () -> String) throws -> [Row] {
      let result = sqlite3_step(handle)
      defer {
        var result = sqlite3_reset(handle)
        if result != SQLITE_OK { logging.reset.error("\(result, privacy: .public)") }
        result = sqlite3_clear_bindings(handle)
        if result != SQLITE_OK { logging.clear.error("\(result, privacy: .public)") }
      }

      guard result == SQLITE_ROW || result == SQLITE_DONE else {
        let message = errorStringBuilder()
        logging.step.error(
          "sql: \(expandedSQL, privacy: .public) error: \(message, privacy: .public)")
        // The error is read before the reset in the `defer`.
        if let db = sqlite3_db_handle(handle), db.isHotJournal {
          throw DatabaseError.hotJournal(message)
        }
        throw DatabaseError.cannotStep(message)
      }

      guard result == SQLITE_ROW else { return [] }

      return try rows()
    }

    @discardableResult
    package func executeAndClose<R>(
      _ db: isolated Database, action: @Sendable (PreparedStatement, isolated Database) throws -> R
    ) throws -> R {
      let result = try action(self, db)
      close()
      return result
    }
  }

  package struct Context {
    package let storage: DatabaseStorage
    package let loggingToken: String?
    /// Opens with `SQLITE_OPEN_READONLY`, so nothing can change the file, it is not created when it
    /// is missing, and no pragma is run.
    package let readOnly: Bool
    /// How long, in milliseconds, a statement waits for a lock another connection holds.
    package let busyTimeout: Int

    package init(
      storage: DatabaseStorage,
      loggingToken: String?,
      readOnly: Bool = false,
      busyTimeout: Int = 5000
    ) {
      self.storage = storage
      self.loggingToken = loggingToken
      self.readOnly = readOnly
      self.busyTimeout = busyTimeout
    }
  }

  private let handle: DatabaseHandle
  private let logging: Logging

  /// What the catalog tables have, once the archive has been written to through this connection.
  /// See `CatalogMirror`.
  package var catalogMirror: CatalogMirror?

  package init(context: Context) throws {
    self.logging = Logging(token: context.loggingToken)

    var handle: DatabaseHandle?
    let access =
      context.readOnly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE
    let flags = SQLITE_OPEN_URI | access
    let result = sqlite3_open_v2(context.storage.name, &handle, flags, nil)

    guard result == SQLITE_OK else {
      var errorString: String?
      if let handle {
        errorString = handle.sqlError
      } else {
        errorString = String(cString: sqlite3_errstr(result))
      }
      logging.open.error("\(result, privacy: .public)")
      guard let errorString else { throw DatabaseError.cannotOpen("Unknown") }
      throw DatabaseError.cannotOpen(errorString)
    }
    guard let handle else {
      logging.open.error("No handle")
      throw DatabaseError.cannotOpen("No handle")
    }

    self.handle = handle

    sqlite3_busy_timeout(handle, Int32(context.busyTimeout))
    guard !context.readOnly else { return }

    // The rollback journal (DELETE) keeps every committed change in the one database file, which
    // is what a file that gets copied or serialized needs. WAL would keep recent changes in a
    // separate -wal file. A :memory: database ignores this and stays in memory.
    guard sqlite3_exec(handle, "PRAGMA journal_mode = DELETE", nil, nil, nil) == SQLITE_OK else {
      throw DatabaseError.cannotSetJournalMode(handle.sqlError)
    }
    guard sqlite3_exec(handle, "PRAGMA synchronous = NORMAL", nil, nil, nil) == SQLITE_OK else {
      throw DatabaseError.cannotEnableSynchrounsNormal(handle.sqlError)
    }
  }

  package func close() {
    catalogMirror = nil
    let result = sqlite3_close(handle)
    if result != SQLITE_OK {
      logging.close.error("\(result, privacy: .public)")
    }
  }

  package func execute(_ string: String) throws {
    let result = sqlite3_exec(handle, string, nil, nil, nil)
    guard result == SQLITE_OK else {
      logging.exec.error("\(string, privacy: .public) (result: \(result, privacy: .public))")
      throw DatabaseError.cannotExecute(handle.sqlError)
    }
  }

  package func execute(query: String, arguments: [Database.Value]) throws -> [[Row]] {
    try transaction { db in
      var queryResult = [[Row]]()

      var statement: PreparedStatement? = try Database.PreparedStatement(string: query, db: db)
      while statement != nil {
        let result = try statement!.executeAndClose(db) { statement, db in
          let parameterCount = statement.parameterCount
          guard parameterCount == arguments.count else {
            throw DatabaseError.cannotBind(
              "\(parameterCount) parameter(s) and \(arguments.count) argument(s)")
          }
          if parameterCount > 0 {
            try statement.bind(arguments: arguments) { db.errorString }
          }
          return try statement.execute { db.errorString }
        }
        queryResult.append(result)
        statement = try statement?.next(db: db)
      }

      return queryResult
    }
  }

  /// Runs one statement and returns its rows. Its parameters are bound by name (see
  /// `PreparedStatement.bind(named:)`).
  package func query(_ sql: String, arguments: [String: Value] = [:]) throws -> [Row] {
    try transaction { db in
      let statement = try PreparedStatement(string: sql, db: db)
      defer { statement.close() }
      guard !statement.hasRemainder else {
        throw DatabaseError.cannotPrepare("More than one statement")
      }
      try statement.bind(named: arguments) { db.errorString }
      return try statement.execute { db.errorString }
    }
  }

  /// Runs single statements, one after the other, in one transaction, so that what they read is
  /// one state of the archive even if it is updated meanwhile. Each result is its statement's rows.
  package func queries(_ statements: [(sql: String, arguments: [String: Value])]) throws
    -> [[Row]]
  {
    try transaction { db in
      try statements.map { statement in
        let prepared = try PreparedStatement(string: statement.sql, db: db)
        defer { prepared.close() }
        guard !prepared.hasRemainder else {
          throw DatabaseError.cannotPrepare("More than one statement")
        }
        try prepared.bind(named: statement.arguments) { db.errorString }
        return try prepared.execute { db.errorString }
      }
    }
  }

  @discardableResult
  package func transaction<R>(_ action: @Sendable (isolated Database) throws -> R) throws -> R {
    try execute("BEGIN DEFERRED TRANSACTION")
    do {
      let result = try action(self)
      try execute("COMMIT TRANSACTION")
      return result
    } catch {
      try execute("ROLLBACK TRANSACTION")
      throw error
    }
  }

  package var errorString: String {
    handle.sqlError
  }

  package var filename: String {
    String(cString: sqlite3_db_filename(handle, nil), encoding: .utf8) ?? ""
  }
}

extension Array where Element == Database.Column {
  /// The value of a column, or nil when the row has no such column.
  package subscript(column name: String) -> Database.Value? {
    first { $0.column == name }?.value
  }

  private func value(_ name: String) throws -> Database.Value {
    guard let value = self[column: name] else { throw DatabaseError.missingColumn(name) }
    return value
  }

  package func int(_ name: String) throws -> Int {
    guard case .integer(let integer) = try value(name), let result = Int(exactly: integer) else {
      throw DatabaseError.unexpectedValue(column: name, expected: "integer")
    }
    return result
  }

  package func string(_ name: String) throws -> String {
    guard case .string(let string) = try value(name) else {
      throw DatabaseError.unexpectedValue(column: name, expected: "text")
    }
    return string
  }

  /// NULL is nil. Any other type than an integer throws.
  package func optionalInt(_ name: String) throws -> Int? {
    if case .null = try value(name) { return nil }
    return try int(name)
  }

  /// NULL is nil. Any other type than text throws.
  package func optionalString(_ name: String) throws -> String? {
    if case .null = try value(name) { return nil }
    return try string(name)
  }
}
