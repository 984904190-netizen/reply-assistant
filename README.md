# 嘴替助手 iOS 版

主 App（SwiftUI）+ 自定义键盘扩展（Custom Keyboard Extension），模式库与网页版/安卓版共用同一份 `Shared/PersonaDB.json`（14 分组 / 108 模式 / 全部细化提示词）。

## 功能

- **键盘内生成**：微信里选模式点 ✨ → 自动从剪贴板读对方消息 → 生成 3 条 → 点「插入」直接进输入框
- **🔥 主动撩**：不需要对方消息，结合上下文主动开场
- **上下文记忆**：主 App 与键盘共享最近 50 条聊天记录（App Group），生成带语境
- **亲密度阶段条**：破冰期 / 暧昧期 / 热恋期 / 熟人日常，prompt 分寸自动匹配
- **黑话/官场话解析模式**：9 个解析模式，输出「原话→真实含义｜潜台词｜应对话术」
- **接大模型**：主 App 设置里填任意 OpenAI 兼容 API（DeepSeek / OpenAI / Kimi / qwen-vl），Key 存本机 App Group

## 从源码到装上手机（IPA 自签安装）的完整步骤

### ① 把 `ios/` 目录推到 GitHub

### ② 注册 Codemagic（免费额度每月 500 分钟 mac mini，够打包很多次）

1. 打开 codemagic.io，用 GitHub 账号登录
2. Add application → 选你的仓库 → 选 **codemagic.yaml** 工作流

### ③ 配置签名（唯一花钱的地方）

1. 注册 **Apple Developer Program**（688 元/年，appstoreconnect.apple.com）——自签 IPA 必须有你自己的证书，没有正规渠道就得用网上共享的企业证书（随时被吊销，装了白装，不推荐）
2. 在 App Store Connect 生成 **API Key**（用户和访问管理 → 集成 → App Store Connect API → 生成密钥，角色选 Admin）
3. Codemagic 控制台 → Teams → Apple Developer 账号/API Key 录入
4. 第一次构建时会自动注册 Bundle ID（`com.replybuddy.app` / `com.replybuddy.app.keyboard`）和 App Group，证书描述文件全自动管理

### ④ 点构建 → 拿到 IPA

- 运行 `reply-assistant-ipa` 工作流，产物在 Artifacts 里的 `ReplyAssistant.ipa`
- **自己装**：爱思助手 / Xcode / AltStore 都可以；**全能签**导入你的 p12 + mobileprovision 自签后安装
- 或者直接走 **TestFlight**（Codemagic 里配 App Store Connect 发布），手机装 TestFlight 客户端点安装，最省事

### ⑤ 手机上启用键盘（一次性）

1. 设置 → 通用 → 键盘 → 添加新键盘 → 嘴替键盘
2. 点它 → 打开「允许完全访问」（联网生成 + 读剪贴板必需）
3. 微信输入框切到嘴替键盘 → 选模式 → 复制对方消息 → 点 ✨ → 点「插入」

## 有 Mac 时的本地构建（可选）

```bash
brew install xcodegen
cd ios && xcodegen generate
open ReplyAssistant.xcodeproj
```

## iOS 端边界（务必知晓）

- iOS 沙盒拿不到微信聊天内容，对方消息只能用户手动复制（安卓可以静默读，iOS 不行）
- 键盘扩展里禁止访问麦克风：语音变声功能在 iOS 上只能做主 App 内「录音→变声→分享」，不能通话变声
- 上架 App Store 审核对键盘类 App 重点查隐私说明，宣传语不要写"读取微信聊天记录"
