# AI Usage Monitor - 项目记忆

## 项目概述

macOS 菜单栏小工具，用于查看 MiMo 和 DeepSeek 的 AI 用量报告。

- 平台：macOS 14.0+（Sonoma）
- 语言：Swift 5.9 / SwiftUI
- 构建：XcodeGen + Xcode
- 菜单栏：SwiftUI `MenuBarExtra` API（macOS 13+）
- 原型参考：`/Users/mango/work/ai/code/clawd-on-desk/report/billing.js`

## 项目结构

```
Sources/
├── App.swift                          # 入口 @main + MenuBarExtra 菜单栏
├── AppDelegate.swift                  # 窗口管理、权限服务器
├── Models/
│   ├── UsageModels.swift              # 数据模型、API 响应、辅助函数
│   └── AgentPermissionModels.swift    # Agent 权限请求/响应模型
├── Services/
│   ├── ConfigManager.swift            # 配置持久化（~/Library/Application Support/AIUsageMonitor/billing.txt）
│   ├── NetworkService.swift           # MiMo/DeepSeek API 请求
│   ├── NotificationManager.swift      # 费用预警通知
│   ├── RefreshManager.swift           # 自动刷新 + 活跃时段
│   └── AgentPermissionServer.swift    # HTTP 服务器，接收 Claude Code 权限请求
└── Views/
    ├── MenuPopoverView.swift          # 菜单栏弹出菜单（MenuBarExtra 内容）
    ├── ReportView.swift               # 主报告窗口 + Tab 切换
    ├── ReportViewModel.swift          # 报告数据加载
    ├── ChartComponents.swift          # 图表、统计卡片、明细表
    ├── LoginWebView.swift             # WKWebView 登录窗口
    ├── ConfigEditorView.swift         # 配置编辑器
    ├── GlassTheme.swift               # 主题颜色
    ├── AgentPermissionView.swift      # Agent 权限弹窗 UI
    └── AgentPermissionWindowController.swift  # 权限弹窗窗口控制器
```

## API 接口

### 1. MiMo 套餐每日消耗
**端点：** `POST /api/v1/usage/token-plan/list?api-platform_ph={ph}`

**请求体：** `{ "year": 2024, "month": 7 }`

**响应字段：**
| 字段 | 类型 | 说明 |
|------|------|------|
| `date` | String | 日期 "YYYY-MM-DD" |
| `model` | String | 模型名（如 "mimo-v2.5"） |
| `totalToken` | Int | 总 token 数 |
| `inputHitToken` | Int | cache hit token 数 |
| `inputMissToken` | Int | cache miss token 数 |
| `outputToken` | Int | 输出 token 数 |
| `requestCount` | Int | 请求次数 |
| `consumedAmount` | String | 已消耗金额（MiMo Plan 不用此字段） |

### 2. MiMo 积分使用情况
**端点：** `GET /api/v1/tokenPlan/usage`

**响应字段：**
| 字段 | 类型 | 说明 |
|------|------|------|
| `limit` | Int | 套餐积分总量 |
| `used` | Int | 已使用积分 |

### 3. MiMo 按量计费每日消耗
**端点：** `POST /api/v1/usage/detail/list?api-platform_ph={ph}`

**请求体：** `{ "year": 2024, "month": 7 }`

**响应字段：** 同 token-plan/list，但 `consumedAmount` 字段有效（直接使用）

### 4. MiMo 账户余额
**端点：** `GET /api/v1/balance`

### 5. DeepSeek 用量
**端点：** `GET /api/v0/usage/amount?month={mo}&year={y}`

### 6. DeepSeek 余额
**端点：** `GET /api/v0/users/get_user_summary`

## 积分计算逻辑

### 积分单价（Credits per token）

| 模型 | Cache Hit | Cache Miss | Output |
|------|-----------|------------|--------|
| mimo-v2.5 | 2 Credits | 100 Credits | 200 Credits |
| mimo-v2.5-pro | 2.5 Credits | 300 Credits | 600 Credits |

**每日积分计算：**
```swift
dailyCredits = Σ(cacheHit × creditRate_hit + cacheMiss × creditRate_miss + output × creditRate_output)
```

### 积分→人民币换算

```
月费 = 年费 / 12
月积分额度 = 年积分 / 12  （年积分来自 planCredits 配置）
每积分单价 = 月费 / (月积分额度 × 1e8)

已用费用 = 总积分 × 每积分单价
日均费用 = 日均积分 × 每积分单价
全月预估 = 日均费用 × 22（工作日）
```

### 套餐配置

**年费（元/年）：**
| 套餐 | 年费 |
|------|------|
| Lite | 411.84 |
| Standard | 1045.44 |
| Pro | 3474.24 |
| Max | 6959.04 |

**年积分额度（亿积分/年）：**
| 套餐 | 年积分 |
|------|--------|
| Lite | 492 |
| Standard | 1320 |
| Pro | 4560 |
| Max | 9840 |

### 自动判断套餐

如果用户未指定套餐，按以下逻辑自动判断：
```swift
// 将已用积分转为亿积分
let currentCreditsYi = Double(tokenUsage.totalUsed) / 1e8

// 从大到小遍历套餐，找到第一个 月积分额度 >= 已用亿积分 的套餐
for (name, annualCredits) in sorted descending {
    let monthlyCredits = Double(annualCredits) / 12
    if currentCreditsYi <= monthlyCredits {
        matchedPlanName = name
        break
    }
}
```

## 配置文件

**路径：** `~/Library/Application Support/AIUsageMonitor/billing.txt`

**格式：** key=value（每行一个）

**关键配置项：**
- `mimo_cookie` — MiMo Cookie
- `deepseek_auth_token` — DeepSeek Bearer Token
- `deepseek_cookie` — DeepSeek Cookie
- `mimo_current_plan` — 当前套餐名称（留空自动判断）
- `mimo_prices` — MiMo 模型价格 JSON（Credits per token）
- `deepseek_prices` — DeepSeek 模型价格 JSON
- `mimo_plans` — 套餐列表 JSON
- `mimo_plan_credits` — 套餐积分容量 JSON
- `tab_order` — Tab 显示顺序
- `cost_alert_enabled` — 费用预警开关
- `cost_alert_threshold` — 费用预警阈值（元）
- `auto_refresh_enabled` — 自动刷新开关
- `auto_refresh_interval` — 刷新间隔（秒）
- `auto_refresh_start_hour` — 活跃时段开始
- `auto_refresh_end_hour` — 活跃时段结束

## Bundle ID

- **当前：** `com.mango.ai-usage-monitor`
- **旧（已废弃）：** `com.aiusage.monitor` — 被 macOS Launch Services 污染，不可用

## Agent 权限管理功能

### 功能概述

本项目支持拦截 Claude Code 的权限请求，提供弹窗通知和自动放行功能。

### 工作原理

1. **HTTP 服务器**：应用启动时在 `127.0.0.1:23333` 启动 HTTP 服务器
2. **接收请求**：Claude Code 通过 hook 发送 `POST /permission` 请求
3. **弹窗通知**：显示权限请求详情，用户可选择允许/拒绝
4. **自动放行**：配置开启后自动批准指定工具的权限请求

### Claude Code 配置

在 `~/.claude/settings.json` 中添加：

```json
{
  "hooks": {
    "PermissionRequest": [
      {
        "matcher": "",
        "hooks": [
          {
            "type": "http",
            "url": "http://127.0.0.1:23333/permission",
            "timeout": 600
          }
        ]
      }
    ]
  }
}
```

### 配置项

| 配置键 | 说明 | 默认值 |
|--------|------|--------|
| `agent_auto_approve_enabled` | 启用自动放行 | `false` |
| `agent_auto_approve_tools` | 自动放行工具列表（JSON 数组） | `[]` |

### 支持的工具

- `Bash` - 执行命令
- `Write` / `Edit` - 文件写入/编辑
- `Read` - 文件读取
- `Grep` / `Glob` - 搜索
- `AskUserQuestion` - 用户输入（elicitation）
- `ExitPlanMode` - 退出计划模式

## 已知问题与注意事项

1. **XcodeGen 资源构建阶段缺失** — XcodeGen 生成的项目缺少 `PBXResourcesBuildPhase`，需要手动修补 `project.pbxproj` 添加 `Assets.xcassets` 引用。每次 `xcodegen generate` 后需要重新修补。

2. **Git LFS** — `.gitattributes` 配置了 LFS 追踪 `*.png` 和 `*.pbxproj`，但本机未安装 `git-lfs`，icon 文件以 LFS 指针形式存储。开源推送前需处理。

3. **模型名匹配** — `calcMimoCredits` 按 model 字段查找价格表，如果 API 返回的 model 名与价格表 key 不匹配，会使用默认值。

4. **菜单栏图标** — 使用 SwiftUI `MenuBarExtra` API（macOS 13+），label 为 `Image(systemName: "chart.bar.fill")`。不再使用 `NSStatusBar`，因为 macOS 26 Tahoe 对 Launch Services 缓存污染敏感。

5. **Bundle ID 缓存污染** — 旧 bundle ID `com.aiusage.monitor` 曾被 macOS 系统"拉黑"，导致 `NSStatusBar` 创建的 status item 不渲染。原因是多次编译产生多个路径记录（废纸篓、build 目录、DerivedData），code signature 不一致触发系统安全机制。**解决：** 换成新 bundle ID `com.mango.ai-usage-monitor`。以后如果菜单栏图标不显示，检查 Launch Services 是否有残留：
   ```bash
   /System/Library/Frameworks/CoreServices.framework/Versions/Current/Frameworks/LaunchServices.framework/Versions/Current/Support/lsregister -dump 2>/dev/null | grep "path:.*AI Usage"
   # 有多个路径 → 清理多余路径
   /System/Library/Frameworks/CoreServices.framework/Versions/Current/Frameworks/LaunchServices.framework/Versions/Current/Support/lsregister -u "<多余路径>"
   ```

## 已修复的 Bug

### 1. costPerCredit 套餐判断错误
**问题：** `ConfigManager.mimoCostPerCredit` 使用 `detectPlan()` 判断套餐，但该方法没有接入 `tokenUsage` 数据，直接返回了第一个套餐（Max），导致每积分单价算错，费用显示异常（数百万）。

**修复：** 在 `ReportViewModel.loadMimoPlan()` 中根据 `tokenUsage.totalUsed` 正确判断套餐，计算 `costPerCredit`，并通过 `mimoPlanCostPerCredit` 属性传递给 `charts` 函数。不要使用 `ConfigManager.mimoCostPerCredit`。

### 2. 积分 vs 费用混淆
**问题：** `calcMimoCredits` 返回的是积分值，但之前被当作 RMB 显示。

**修复：** 图表和明细同时显示积分和人民币，通过 `costPerCredit` 换算。`DayAggregate.cost` 字段存储的是积分值，不是 RMB。

### 3. XcodeGen 资源构建阶段缺失
**问题：** XcodeGen 生成的项目缺少 `PBXResourcesBuildPhase`，`Assets.xcassets` 不会被编译。

**修复：** 每次 `xcodegen generate` 后需要手动修补 `project.pbxproj`，添加 `Assets.xcassets` 的 `PBXFileReference`、`PBXBuildFile` 和 `PBXResourcesBuildPhase`。

### 4. 菜单栏图标不显示（macOS 26 Tahoe）
**问题：** 旧 bundle ID `com.aiusage.monitor` 被 macOS Launch Services 缓存"拉黑"，`NSStatusBar` 和 SwiftUI `MenuBarExtra` 都无法渲染 status item。系统检测到同一 bundle ID 对应多个不同 code signature 的注册记录（废纸篓、build 目录等），判定身份不可信。

**修复：**
1. Bundle ID 改为 `com.mango.ai-usage-monitor`
2. 从 `NSStatusBar` 切换到 SwiftUI `MenuBarExtra` API（更可靠）
3. 清理旧 bundle ID 的 Launch Services 残留记录
