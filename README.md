# AI Usage Monitor

macOS 菜单栏小工具，用于查看 MiMo 和 DeepSeek 的 AI 用量报告。

## 功能

- 🍎 原生 macOS 菜单栏应用（无 Dock 图标）
- 📊 MiMo 套餐报告（积分用量、费用、模型分布）
- 💰 MiMo 按量计费报告
- 🔮 DeepSeek 用量报告
- 🔐 内嵌浏览器登录（自动抓取 Cookie/Token）
- 📈 SwiftUI Charts 原生图表（柱状图、饼图）
- ⚡ 异常检测（日费用飙升、模型占比异常）
- 🕐 多时间范围（7天/14天/30天/本月）

## 系统要求

- macOS 14.0+（Sonoma）
- Xcode 15.0+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)（推荐，用于生成 Xcode 项目）

## 构建

### 方式一：使用 XcodeGen（推荐）

```bash
# 安装 XcodeGen
brew install xcodegen

# 进入项目目录
cd ai-usage-monitor

# 生成 Xcode 项目
xcodegen generate

# 打开项目
open AIUsageMonitor.xcodeproj

# 在 Xcode 中 Cmd+R 运行
```

### 方式二：手动创建 Xcode 项目

1. 打开 Xcode → File → New → Project → macOS → App
2. Product Name: `AIUsageMonitor`，Language: Swift，Interface: SwiftUI
3. 删除自动生成的 `App.swift` 和 `ContentView.swift`
4. 将 `Sources/` 目录下所有 `.swift` 文件拖入项目
5. 将 `Resources/` 目录拖入项目
6. 在 Info.plist 中设置 `LSUIElement = YES`
7. Build Settings → macOS Deployment Target → 14.0
8. Cmd+R 运行

## 使用

### 首次运行

1. 点击菜单栏 📊 图标
2. 选择 **MiMo 登录** 或 **DeepSeek 登录** 进行账号授权
3. 登录成功后选择 **查看用量报告**

### 日常使用

- 点击菜单栏图标 → **查看用量报告**（⌘R）
- 在报告窗口中切换 Tab 查看不同平台
- 使用顶部时间范围选择器切换 7天/14天/30天/本月
- 点击刷新按钮更新数据

### 手动配置

配置文件位于：`~/Library/Application Support/AIUsageMonitor/billing.txt`

格式为 key=value（每行一个），支持以下配置项：

| Key | 说明 |
|-----|------|
| `mimo_cookie` | MiMo 平台 Cookie |
| `deepseek_auth_token` | DeepSeek Bearer Token |
| `deepseek_cookie` | DeepSeek Cookie |
| `mimo_current_plan` | 当前套餐名称（留空自动判断） |
| `mimo_prices` | MiMo 模型价格 JSON |
| `deepseek_prices` | DeepSeek 模型价格 JSON |
| `mimo_plans` | 套餐列表 JSON |
| `mimo_plan_credits` | 套餐积分容量 JSON |
| `tab_order` | Tab 显示顺序（逗号分隔） |

## 项目结构

```
ai-usage-monitor/
├── Sources/
│   ├── App.swift                      # 入口 @main
│   ├── AppDelegate.swift              # 菜单栏、窗口管理
│   ├── Models/
│   │   └── UsageModels.swift          # 数据模型、API 响应
│   ├── Services/
│   │   ├── ConfigManager.swift        # 配置持久化
│   │   └── NetworkService.swift       # MiMo/DeepSeek API
│   └── Views/
│       ├── MenuPopoverView.swift       # 菜单栏弹出菜单
│       ├── ReportView.swift           # 主报告窗口 + Tab 切换
│       ├── ReportViewModel.swift      # 报告数据加载
│       ├── ChartComponents.swift      # 图表、统计卡片、明细表
│       ├── LoginWebView.swift         # WKWebView 登录窗口
│       └── ConfigEditorView.swift     # 配置编辑器
├── Resources/
│   ├── Info.plist                     # LSUIElement=YES
│   └── Assets.xcassets/              # 图标资源
├── project.yml                        # XcodeGen 配置
└── README.md
```

## 从 Clawd 迁移

如果你已在使用 Clawd 的用量报告功能，配置文件路径不同：

- **Clawd**: `~/.clawd-on-desk/billing/billing.txt`
- **本工具**: `~/Library/Application Support/AIUsageMonitor/billing.txt`

首次运行会自动生成默认配置。可手动复制 Clawd 的配置文件内容。

## 许可

内部工具，仅供个人使用。
