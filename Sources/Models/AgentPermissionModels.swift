import Foundation

// MARK: - Permission Request (from Claude Code)

/// Claude Code 权限请求
struct AgentPermissionRequest: Codable {
    let toolName: String
    let toolInput: [String: AnyCodable]
    let sessionId: String
    let toolUseId: String?
    let toolInputDescription: String?
    let permissionSuggestions: [PermissionSuggestion]?

    enum CodingKeys: String, CodingKey {
        case toolName = "tool_name"
        case toolInput = "tool_input"
        case sessionId = "session_id"
        case toolUseId = "tool_use_id"
        case toolInputDescription = "tool_input_description"
        case permissionSuggestions = "permission_suggestions"
    }
}

/// 通用 JSON 值容器
struct AnyCodable: Codable {
    let value: Any

    init(_ value: Any) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let bool = try? container.decode(Bool.self) {
            value = bool
        } else if let int = try? container.decode(Int.self) {
            value = int
        } else if let double = try? container.decode(Double.self) {
            value = double
        } else if let string = try? container.decode(String.self) {
            value = string
        } else if let array = try? container.decode([AnyCodable].self) {
            value = array.map { $0.value }
        } else if let dict = try? container.decode([String: AnyCodable].self) {
            value = dict.mapValues { $0.value }
        } else {
            value = NSNull()
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if let bool = value as? Bool {
            try container.encode(bool)
        } else if let int = value as? Int {
            try container.encode(int)
        } else if let double = value as? Double {
            try container.encode(double)
        } else if let string = value as? String {
            try container.encode(string)
        } else if let array = value as? [Any] {
            try container.encode(array.map { AnyCodable($0) })
        } else if let dict = value as? [String: Any] {
            try container.encode(dict.mapValues { AnyCodable($0) })
        } else {
            try container.encodeNil()
        }
    }

    /// 转换为字典（如果底层是字典）
    var dictionary: [String: Any]? {
        return value as? [String: Any]
    }

    /// 从字典创建 AnyCodable
    static func fromDictionary(_ dict: [String: Any]) -> [String: AnyCodable] {
        return dict.mapValues { AnyCodable($0) }
    }

    /// 转换为字符串
    var stringValue: String? {
        return value as? String
    }

    /// 获取嵌套值
    func value(forKey key: String) -> Any? {
        guard let dict = value as? [String: Any] else { return nil }
        return dict[key]
    }
}

/// 权限建议
struct PermissionSuggestion: Codable {
    let type: String
    let behavior: String?
    let toolName: String?
    let rules: [PermissionRule]?
    let mode: String?

    enum CodingKeys: String, CodingKey {
        case type, behavior
        case toolName = "tool_name"
        case rules, mode
    }
}

/// 权限规则
struct PermissionRule: Codable {
    let toolName: String?
    let ruleContent: String?

    enum CodingKeys: String, CodingKey {
        case toolName = "tool_name"
        case ruleContent = "rule_content"
    }
}

// MARK: - Permission Response (to Claude Code)

/// Claude Code 权限响应
struct AgentPermissionResponse {
    let hookSpecificOutput: HookSpecificOutput
}

struct HookSpecificOutput {
    let hookEventName: String
    let decision: PermissionDecision
}

struct PermissionDecision {
    let behavior: String  // "allow" or "deny"
    let message: String?
    let updatedInput: [String: Any]?

    init(behavior: String, message: String? = nil, updatedInput: [String: Any]? = nil) {
        self.behavior = behavior
        self.message = message
        self.updatedInput = updatedInput
    }
}

// MARK: - Internal Models

/// 待处理的权限请求（内部使用）
class PendingPermission: ObservableObject, Identifiable {
    let id = UUID()
    let request: AgentPermissionRequest
    let timestamp: Date

    /// 工具名称（便捷访问）
    var toolName: String { request.toolName }

    /// 工具输入描述
    var toolDescription: String {
        request.toolInputDescription ?? extractDescription(from: request.toolInput)
    }

    /// 会话 ID
    var sessionId: String { request.sessionId }

    /// 是否为 elicitation（AskUserQuestion）
    var isElicitation: Bool {
        return request.toolName == "AskUserQuestion" || request.toolName == "clarify"
    }

    /// elicitation 问题列表
    var elicitationQuestions: [ElicitationQuestion] {
        guard isElicitation else { return [] }

        // 从 AnyCodable 提取 questions 数组
        guard let questionsAny = request.toolInput["questions"]?.value,
              let questionsArray = questionsAny as? [Any] else {
            return []
        }

        return questionsArray.compactMap { item in
            guard let dict = item as? [String: Any],
                  let question = dict["question"] as? String else {
                return nil
            }
            return ElicitationQuestion(
                question: question,
                options: dict["options"] as? [String]
            )
        }
    }

    /// 用于响应的回调
    var responseHandler: ((PermissionDecision) -> Void)?

    init(request: AgentPermissionRequest, responseHandler: ((PermissionDecision) -> Void)? = nil) {
        self.request = request
        self.timestamp = Date()
        self.responseHandler = responseHandler
    }

    /// 从工具输入提取描述
    private func extractDescription(from input: [String: Any]) -> String {
        if let desc = input["description"] as? String { return desc }
        if let cmd = input["command"] as? String {
            return String(cmd.prefix(100))
        }
        if let path = input["file_path"] as? String {
            return "File: \(path)"
        }
        if let pattern = input["pattern"] as? String {
            return "Pattern: \(pattern)"
        }
        return "Tool: \(request.toolName)"
    }
}

/// Elicitation 问题
struct ElicitationQuestion: Identifiable {
    let id = UUID()
    let question: String
    let options: [String]?
}

// MARK: - Permission Status

/// 权限请求状态
enum PermissionStatus: Equatable {
    case pending
    case approved
    case denied
    case autoApproved
    case expired

    var displayText: String {
        switch self {
        case .pending: return "等待审批"
        case .approved: return "已批准"
        case .denied: return "已拒绝"
        case .autoApproved: return "自动批准"
        case .expired: return "已过期"
        }
    }
}

// MARK: - Server Configuration

/// 服务器配置
struct AgentServerConfig {
    static let defaultPort: UInt16 = 23333
    static let maxPortAttempts: Int = 5
    static let permissionTimeout: TimeInterval = 600  // 10 分钟
    static let host = "127.0.0.1"
}
