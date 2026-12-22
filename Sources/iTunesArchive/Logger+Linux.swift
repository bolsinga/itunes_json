//
//  Logger+Linux.swift
//
//
//  Created by Greg Bolsinga on 11/30/26.
//

#if !canImport(os)
  import Logging

  /// Stands in for `os.Logger` where there is no `os` module, so call sites are the same on every
  /// platform. Messages are written with swift-log.
  package struct Logger: Sendable {
    private let logger: Logging.Logger

    package init(subsystem: String, category: String) {
      self.logger = Logging.Logger(label: "\(subsystem).\(category)")
    }

    package func debug(_ message: LogMessage) { logger.debug("\(message.text)") }
    package func info(_ message: LogMessage) { logger.info("\(message.text)") }
    package func error(_ message: LogMessage) { logger.error("\(message.text)") }
  }

  /// The same as `os.OSLogPrivacy`. Every message is written as is, so it has no effect here.
  package enum LogPrivacy: Sendable {
    case `public`
    case `private`
    case auto
  }

  /// Takes the place of `OSLogMessage`, so interpolations with `privacy:` still compile.
  package struct LogMessage: ExpressibleByStringInterpolation, Sendable {
    package struct StringInterpolation: StringInterpolationProtocol {
      fileprivate var text = ""

      package init(literalCapacity: Int, interpolationCount: Int) {
        text.reserveCapacity(literalCapacity)
      }

      package mutating func appendLiteral(_ literal: String) {
        text += literal
      }

      package mutating func appendInterpolation<T>(
        _ value: @autoclosure () -> T, privacy: LogPrivacy = .auto
      ) {
        text += String(describing: value())
      }
    }

    fileprivate let text: String

    package init(stringLiteral value: String) {
      self.text = value
    }

    package init(stringInterpolation: StringInterpolation) {
      self.text = stringInterpolation.text
    }
  }
#endif
