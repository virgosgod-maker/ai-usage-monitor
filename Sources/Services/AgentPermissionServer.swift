import Foundation
import Network

/// Agent 权限 HTTP 服务器
/// 监听 Claude Code 的权限请求，返回批准/拒绝响应
class AgentPermissionServer {
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.aiusage.permission-server", qos: .userInitiated)
    private let config = ConfigManager.shared

    /// 当前监听的端口
    private(set) var port: UInt16?

    /// 待处理的权限请求
    @Published var pendingPermissions: [PendingPermission] = []

    /// 服务器是否正在运行
    var isRunning: Bool { listener != nil }

    /// 权限请求回调
    var onPermissionRequest: ((PendingPermission) -> Void)?

    deinit {
        stop()
    }

    // MARK: - Server Lifecycle

    /// 启动服务器
    func start(preferredPort: UInt16 = AgentServerConfig.defaultPort) throws {
        stop()

        let port = try findAvailablePort(preferred: preferredPort)
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true

        let listener = try NWListener(using: parameters, on: NWEndpoint.Port(rawValue: port)!)
        self.listener = listener
        self.port = port

        listener.newConnectionHandler = { [weak self] connection in
            self?.handleConnection(connection)
        }

        listener.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                print("[AgentPermissionServer] Server started on port \(port)")
            case .failed(let error):
                print("[AgentPermissionServer] Server failed: \(error)")
                self?.stop()
            case .cancelled:
                print("[AgentPermissionServer] Server cancelled")
            default:
                break
            }
        }

        listener.start(queue: queue)
        writeRuntimeConfig(port: port)
        print("[AgentPermissionServer] Starting on port \(port)")
    }

    /// 停止服务器
    func stop() {
        listener?.cancel()
        listener = nil
        port = nil
        clearRuntimeConfig()
        print("[AgentPermissionServer] Stopped")
    }

    // MARK: - Port Discovery

    /// 查找可用端口
    private func findAvailablePort(preferred: UInt16) throws -> UInt16 {
        // 尝试首选端口
        if isPortAvailable(preferred) { return preferred }

        // 尝试相邻端口
        for offset in 1..<AgentServerConfig.maxPortAttempts {
            let candidate = preferred &+ UInt16(offset)
            if isPortAvailable(candidate) { return candidate }
        }

        throw AgentServerError.noAvailablePort
    }

    /// 检查端口是否可用
    private func isPortAvailable(_ port: UInt16) -> Bool {
        let socket = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard socket >= 0 else { return false }
        defer { Darwin.close(socket) }

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr.s_addr = INADDR_ANY

        let result = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.bind(socket, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }

        return result == 0
    }

    // MARK: - Connection Handling

    /// 处理新连接
    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        receiveRequest(on: connection)
    }

    /// 接收请求
    private func receiveRequest(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }

            if let error = error {
                print("[AgentPermissionServer] Receive error: \(error)")
                connection.cancel()
                return
            }

            guard let data = data, !data.isEmpty else {
                if isComplete { connection.cancel() }
                return
            }

            self.processRequest(data: data, on: connection)

            if !isComplete {
                self.receiveRequest(on: connection)
            }
        }
    }

    /// 处理请求
    private func processRequest(data: Data, on connection: NWConnection) {
        guard let request = parseHTTPRequest(data) else {
            sendHTTPResponse(status: 400, body: "Bad Request", on: connection)
            return
        }

        // 只处理 /permission 路由的 POST 请求
        guard request.path == "/permission", request.method == "POST" else {
            sendHTTPResponse(status: 404, body: "Not Found", on: connection)
            return
        }

        // 解析 JSON 请求体
        guard let body = request.body,
              let permissionRequest = try? JSONDecoder().decode(AgentPermissionRequest.self, from: body) else {
            sendHTTPResponse(status: 400, body: "Invalid JSON", on: connection)
            return
        }

        print("[AgentPermissionServer] Permission request: \(permissionRequest.toolName)")

        // 创建待处理权限
        let pending = PendingPermission(request: permissionRequest) { [weak self] decision in
            // 手动构建 JSON 响应，确保 updatedInput 正确编码
            var responseDict: [String: Any] = [
                "hookSpecificOutput": [
                    "hookEventName": "PermissionRequest",
                    "decision": [
                        "behavior": decision.behavior
                    ]
                ]
            ]

            if let message = decision.message {
                var decisionDict = responseDict["hookSpecificOutput"] as! [String: Any]
                var decision = decisionDict["decision"] as! [String: Any]
                decision["message"] = message
                decisionDict["decision"] = decision
                responseDict["hookSpecificOutput"] = decisionDict
            }

            if let updatedInput = decision.updatedInput {
                var decisionDict = responseDict["hookSpecificOutput"] as! [String: Any]
                var decision = decisionDict["decision"] as! [String: Any]
                decision["updatedInput"] = updatedInput
                decisionDict["decision"] = decision
                responseDict["hookSpecificOutput"] = decisionDict
            }

            if let responseData = try? JSONSerialization.data(withJSONObject: responseDict),
               let jsonString = String(data: responseData, encoding: .utf8) {
                self?.sendHTTPResponse(status: 200, body: jsonString, on: connection)
            } else {
                self?.sendHTTPResponse(status: 500, body: "Internal Error", on: connection)
            }
        }

        // 检查是否应该自动放行
        if shouldAutoApprove(toolName: permissionRequest.toolName) {
            print("[AgentPermissionServer] Auto-approving: \(permissionRequest.toolName)")
            DispatchQueue.main.async {
                pending.responseHandler?(PermissionDecision(behavior: "allow", message: nil))
            }
            return
        }

        // 添加到待处理列表并通知
        print("[AgentPermissionServer] Showing popup for: \(permissionRequest.toolName)")
        DispatchQueue.main.async { [weak self] in
            self?.pendingPermissions.append(pending)
            self?.onPermissionRequest?(pending)
        }
    }

    // MARK: - Auto-approve Logic

    /// 检查是否应该自动放行
    private func shouldAutoApprove(toolName: String) -> Bool {
        guard config.agentAutoApproveEnabled else { return false }

        let allowedTools = config.agentAutoApproveTools
        return allowedTools.contains("*") || allowedTools.contains(toolName)
    }

    // MARK: - HTTP Parsing

    /// 解析 HTTP 请求
    private func parseHTTPRequest(_ data: Data) -> (method: String, path: String, body: Data?)? {
        guard let raw = String(data: data, encoding: .utf8) else { return nil }

        let lines = raw.components(separatedBy: "\r\n")
        guard let firstLine = lines.first else { return nil }

        let parts = firstLine.split(separator: " ")
        guard parts.count >= 2 else { return nil }

        let method = String(parts[0])
        let path = String(parts[1])

        // 查找空行分隔 headers 和 body
        var bodyData: Data?
        if let range = raw.range(of: "\r\n\r\n") {
            let bodyStart = raw.index(range.upperBound, offsetBy: 0)
            let bodyString = String(raw[bodyStart...])
            if !bodyString.isEmpty {
                bodyData = bodyString.data(using: .utf8)
            }
        }

        return (method, path, bodyData)
    }

    /// 发送 HTTP 响应
    private func sendHTTPResponse(status: UInt16, body: String, on connection: NWConnection) {
        let statusText: String
        switch status {
        case 200: statusText = "OK"
        case 400: statusText = "Bad Request"
        case 404: statusText = "Not Found"
        case 500: statusText = "Internal Server Error"
        default: statusText = "Unknown"
        }

        let bodyData = body.data(using: .utf8) ?? Data()
        let response = """
        HTTP/1.1 \(status) \(statusText)\r
        Content-Type: application/json\r
        Content-Length: \(bodyData.count)\r
        x-aiusage-server: ai-usage-monitor\r
        Connection: close\r
        \r

        """

        if let responseData = response.data(using: .utf8) {
            connection.send(content: responseData + bodyData, completion: .contentProcessed { error in
                if let error = error {
                    print("[AgentPermissionServer] Send error: \(error)")
                }
                connection.cancel()
            })
        } else {
            connection.cancel()
        }
    }

    // MARK: - Runtime Config

    /// 写入运行时配置
    private func writeRuntimeConfig(port: UInt16) {
        let configPath = runtimeConfigPath
        let config: [String: Any] = [
            "app": "ai-usage-monitor",
            "port": port
        ]

        if let data = try? JSONSerialization.data(withJSONObject: config, options: .prettyPrinted) {
            try? data.write(to: URL(fileURLWithPath: configPath))
        }
    }

    /// 清除运行时配置
    private func clearRuntimeConfig() {
        try? FileManager.default.removeItem(atPath: runtimeConfigPath)
    }

    /// 运行时配置路径
    private var runtimeConfigPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent(".aiusage/runtime.json").path
    }
}

// MARK: - Errors

enum AgentServerError: Error {
    case noAvailablePort
    case invalidRequest
    case encodingFailed
}
