import SwiftUI

/// Agent 权限弹窗视图
struct AgentPermissionView: View {
    let permission: PendingPermission
    let onApprove: () -> Void
    let onDeny: () -> Void
    let onApproveAlways: () -> Void

    @State private var isHoveringApprove = false
    @State private var isHoveringDeny = false
    @State private var isHoveringAlways = false
    @State private var showDetails = false

    var body: some View {
        VStack(spacing: 0) {
            // 标题栏
            headerSection

            Divider()

            // 内容区域
            contentSection

            Divider()

            // 按钮区域
            buttonSection
        }
        .frame(width: 420)
        .background(.ultraThinMaterial)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 10) {
            // 图标
            Image(systemName: permissionIcon)
                .font(.system(size: 24))
                .foregroundStyle(permissionIconColor)

            VStack(alignment: .leading, spacing: 2) {
                Text("Claude Code 请求权限")
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text(permission.toolName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            // 时间戳
            Text(permission.timestamp, style: .time)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Content

    private var contentSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 工具描述
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "info.circle")
                    .foregroundStyle(.blue)
                    .font(.system(size: 12))

                Text(permission.toolDescription)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .lineLimit(showDetails ? nil : 3)
            }

            // 详情展开按钮
            if hasDetails {
                Button(action: { withAnimation { showDetails.toggle() } }) {
                    HStack(spacing: 4) {
                        Image(systemName: showDetails ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10))
                        Text(showDetails ? "收起详情" : "查看详情")
                            .font(.caption)
                    }
                    .foregroundStyle(.blue)
                }
                .buttonStyle(.plain)

                if showDetails {
                    detailsSection
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }

            // 会话信息
            HStack(spacing: 4) {
                Image(systemName: "terminal")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)

                Text("会话: \(String(permission.sessionId.prefix(8)))...")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Details

    private var detailsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            let dict = permission.request.toolInput.reduce(into: [String: Any]()) { result, pair in
                result[pair.key] = pair.value.value
            }
            ForEach(Array(dict.keys.sorted()), id: \.self) { key in
                if let value = dict[key] {
                    DetailRow(key: key, value: value)
                }
            }
        }
        .padding(10)
        .background(Color.black.opacity(0.05))
        .cornerRadius(8)
    }

    private var hasDetails: Bool {
        return !permission.request.toolInput.isEmpty
    }

    // MARK: - Buttons

    private var buttonSection: some View {
        HStack(spacing: 12) {
            // 拒绝按钮
            Button(action: onDeny) {
                HStack(spacing: 6) {
                    Image(systemName: "xmark.circle.fill")
                    Text("拒绝")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(isHoveringDeny ? Color.red.opacity(0.2) : Color.red.opacity(0.1))
                .foregroundStyle(.red)
                .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .onHover { isHoveringDeny = $0 }

            // 批准按钮
            Button(action: onApprove) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                    Text("批准")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(isHoveringApprove ? Color.green.opacity(0.3) : Color.green.opacity(0.15))
                .foregroundStyle(.green)
                .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .onHover { isHoveringApprove = $0 }

            // 始终批准按钮
            Button(action: onApproveAlways) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.badge.checkmark")
                    Text("始终")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(isHoveringAlways ? Color.blue.opacity(0.3) : Color.blue.opacity(0.15))
                .foregroundStyle(.blue)
                .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .onHover { isHoveringAlways = $0 }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Helpers

    private var permissionIcon: String {
        switch permission.toolName {
        case "Bash": return "terminal"
        case "Write", "Edit": return "doc.text"
        case "Read": return "doc.text.magnifyingglass"
        case "Grep", "Glob": return "magnifyingglass"
        case "AskUserQuestion": return "questionmark.circle"
        case "ExitPlanMode": return "arrow.uturn.backward"
        default: return "wrench.and.screwdriver"
        }
    }

    private var permissionIconColor: Color {
        switch permission.toolName {
        case "Bash": return .orange
        case "Write", "Edit": return .blue
        case "Read": return .green
        case "Grep", "Glob": return .purple
        case "AskUserQuestion": return .yellow
        default: return .gray
        }
    }
}

// MARK: - Detail Row

struct DetailRow: View {
    let key: String
    let value: Any

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(key)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)

            Text(formattedValue)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(5)
        }
    }

    private var formattedValue: String {
        if let string = value as? String {
            return string
        } else if let dict = value as? [String: Any] {
            return dict.map { "\($0.key): \($0.value)" }.joined(separator: ", ")
        } else if let array = value as? [Any] {
            return array.map { "\($0)" }.joined(separator: ", ")
        } else {
            return "\(value)"
        }
    }
}

// MARK: - Elicitation View (for AskUserQuestion)

struct ElicitationPermissionView: View {
    let permission: PendingPermission
    let onAnswer: ([String: String]) -> Void
    let onDecline: () -> Void

    @State private var answers: [String: String] = [:]

    var body: some View {
        VStack(spacing: 0) {
            // 标题
            HStack {
                Image(systemName: "questionmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.yellow)

                VStack(alignment: .leading) {
                    Text("Claude Code 需要输入")
                        .font(.headline)
                    Text("请回答以下问题")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider()

            // 问题列表
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(permission.elicitationQuestions) { question in
                        QuestionSection(
                            question: question,
                            answer: Binding(
                                get: { answers[question.question] ?? "" },
                                set: { answers[question.question] = $0 }
                            )
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .frame(maxHeight: 300)

            Divider()

            // 按钮
            HStack(spacing: 12) {
                Button(action: onDecline) {
                    Text("取消")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.red.opacity(0.1))
                        .foregroundStyle(.red)
                        .cornerRadius(8)
                }
                .buttonStyle(.plain)

                Button(action: {
                    onAnswer(answers)
                }) {
                    Text("提交")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.blue.opacity(0.15))
                        .foregroundStyle(.blue)
                        .cornerRadius(8)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .frame(width: 420)
        .background(.ultraThinMaterial)
    }
}

// MARK: - Question Section

struct QuestionSection: View {
    let question: ElicitationQuestion
    @Binding var answer: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(question.question)
                .font(.system(.body, design: .default))
                .foregroundStyle(.primary)

            if let options = question.options {
                // 有预设选项
                ForEach(options, id: \.self) { option in
                    OptionButton(
                        title: option,
                        isSelected: answer == option,
                        action: { answer = option }
                    )
                }
            } else {
                // 自由输入
                TextEditor(text: $answer)
                    .font(.system(.body, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(Color.black.opacity(0.05))
                    .cornerRadius(6)
                    .frame(minHeight: 60)
            }
        }
    }
}

// MARK: - Option Button

struct OptionButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? .blue : .secondary)

                Text(title)
                    .foregroundStyle(.primary)

                Spacer()
            }
            .padding(8)
            .background(isHovering ? Color.blue.opacity(0.1) : Color.clear)
            .cornerRadius(6)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}

// MARK: - Preview

#Preview {
    let request = AgentPermissionRequest(
        toolName: "Bash",
        toolInput: ["command": AnyCodable("ls -la /tmp"), "description": AnyCodable("List files in /tmp")],
        sessionId: "abc123def456",
        toolUseId: nil,
        toolInputDescription: "List files in /tmp directory",
        permissionSuggestions: nil
    )
    let permission = PendingPermission(request: request)

    AgentPermissionView(
        permission: permission,
        onApprove: {},
        onDeny: {},
        onApproveAlways: {}
    )
}
