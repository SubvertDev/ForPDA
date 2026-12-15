//
//  JSONValue.swift
//  ForPDA
//
//  Created by va1mont on 05.12.2026.
//

import Foundation

/// Lets `Decodable` responses hand nested parts over to the older `[Any]` based parsers.
enum JSONValue: Decodable, Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    /// Same shape as `JSONSerialization` produces
    var anyValue: Any {
        switch self {
        case .null:              return NSNull()
        case let .bool(value):   return value
        case let .int(value):    return value
        case let .double(value): return value
        case let .string(value): return value
        case let .array(value):  return value.map(\.anyValue)
        case let .object(value): return value.mapValues(\.anyValue)
        }
    }
}

struct SkippedValue: Decodable {
    init(from decoder: any Decoder) throws {
        _ = try decoder.singleValueContainer().decode(JSONValue.self)
    }
}

extension UnkeyedDecodingContainer {
    mutating func skip(_ count: Int = 1) throws {
        for _ in 0..<count {
            _ = try decode(SkippedValue.self)
        }
    }

    mutating func decodeDate() throws -> Date {
        Date(timeIntervalSince1970: try decode(TimeInterval.self))
    }

    mutating func decodeURL() throws -> URL? {
        (try decodeIfPresent(String.self)).flatMap { URL(string: $0) }
    }
}

extension JSONDecoder {
    static func decodeResponse<T: Decodable>(_ type: T.Type, from string: String) throws -> T {
        guard let data = string.data(using: .utf8) else {
            throw ParsingError.failedToCreateDataFromString
        }
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw ParsingError.failedToSerializeData(error)
        }
    }
}
