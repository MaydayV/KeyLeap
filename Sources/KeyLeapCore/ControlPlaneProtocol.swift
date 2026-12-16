#if KEYLEAP_DEBUG_TOOLS
import Foundation

/// Dynamic JSON value for JSON-RPC 2.0 NDJSON local control plane messages.
public enum ControlJSONValue: Equatable, Sendable, Codable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([ControlJSONValue])
    case object([String: ControlJSONValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int64.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([ControlJSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: ControlJSONValue].self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported JSON value"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null:
            try container.encodeNil()
        case .bool(let value):
            try container.encode(value)
        case .int(let value):
            try container.encode(value)
        case .double(let value):
            try container.encode(value)
        case .string(let value):
            try container.encode(value)
        case .array(let value):
            try container.encode(value)
        case .object(let value):
            try container.encode(value)
        }
    }

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    public var intValue: Int? {
        switch self {
        case .int(let value): return Int(value)
        case .double(let value): return Int(value)
        default: return nil
        }
    }

    public var doubleValue: Double? {
        switch self {
        case .double(let value): return value
        case .int(let value): return Double(value)
        default: return nil
        }
    }

    public var arrayValue: [ControlJSONValue]? {
        if case .array(let value) = self { return value }
        return nil
    }

    public var objectValue: [String: ControlJSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }
}

public struct ControlRPCRequest: Equatable, Sendable, Codable {
    public var jsonrpc: String
    /// JSON-RPC 2.0 允许字符串或数字 id，响应原样带回。
    public var id: ControlJSONValue?
    public var token: String?
    public var method: String
    public var params: [String: ControlJSONValue]?

    public init(
        jsonrpc: String = "2.0",
        id: ControlJSONValue? = .string(UUID().uuidString),
        token: String? = nil,
        method: String,
        params: [String: ControlJSONValue]? = nil
    ) {
        self.jsonrpc = jsonrpc
        self.id = id
        self.token = token
        self.method = method
        self.params = params
    }
}

public struct ControlRPCError: Equatable, Sendable, Codable {
    public var code: Int
    public var message: String

    public init(code: Int, message: String) {
        self.code = code
        self.message = message
    }

    public static let parseError = -32700
    public static let invalidRequest = -32600
    public static let methodNotFound = -32601
    public static let invalidParams = -32602
    public static let internalError = -32603
    public static let unauthorized = -32001
    public static let forbidden = -32003
}

public struct ControlRPCResponse: Equatable, Sendable, Codable {
    public var jsonrpc: String
    public var id: ControlJSONValue?
    public var result: ControlJSONValue?
    public var error: ControlRPCError?

    public init(
        jsonrpc: String = "2.0",
        id: ControlJSONValue? = nil,
        result: ControlJSONValue? = nil,
        error: ControlRPCError? = nil
    ) {
        self.jsonrpc = jsonrpc
        self.id = id
        self.result = result
        self.error = error
    }

    public static func success(id: ControlJSONValue?, result: ControlJSONValue) -> ControlRPCResponse {
        ControlRPCResponse(id: id, result: result, error: nil)
    }

    public static func failure(id: ControlJSONValue?, code: Int, message: String) -> ControlRPCResponse {
        ControlRPCResponse(id: id, result: nil, error: ControlRPCError(code: code, message: message))
    }
}
#endif
