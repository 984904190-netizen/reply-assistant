import SwiftUI

struct SettingsView: View {
    @State private var apiKey = SharedStore.apiKey
    @State private var apiBase = SharedStore.apiBase
    @State private var apiModel = SharedStore.apiModel
    @State private var smartOnline = SharedStore.smartOnline
    @State private var pName = ""
    @State private var pEm = "🎭"
    @State private var pDesc = ""
    @State private var tip = ""
    @Environment(\.presentationMode) private var presentation

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("⚙️ 接入大模型 API")) {
                    SecureField("API Key（sk-...）", text: $apiKey)
                    TextField("接口地址", text: $apiBase)
                        .autocapitalization(.none).disableAutocorrection(true)
                    TextField("模型名", text: $apiModel)
                        .autocapitalization(.none).disableAutocorrection(true)
                    Toggle("🪄 智能模式在线生成（离线库安全校验）", isOn: $smartOnline)
                    Text("开启且已填 Key 时：在线模型起草回复，离线库逐条校验关系称谓、语域、解读体与方向；不合格自动剔除并用精选真人话术补齐。无 Key 或断网自动降级纯离线。建议模型：gpt-4o-mini / deepseek-chat / qwen-plus。")
                        .font(.caption2).foregroundColor(.secondary)
                    Text("OpenAI 兼容接口：OpenAI / DeepSeek / 通义 / Kimi / 本地 Ollama（http://localhost:11434/v1/chat/completions）。截图分析需换成支持视觉的模型（如 gpt-4o-mini / qwen-vl）。不填 Key 运行在演示模式。Key 只存本机。")
                        .font(.caption2).foregroundColor(.secondary)
                }

                Section(header: Text("🎭 定制专属人设")) {
                    TextField("人设名称（如：东北大哥）", text: $pName)
                    TextField("Emoji 图标", text: $pEm)
                    TextField("说话风格（越具体越好）", text: $pDesc)
                    Button("保存人设") {
                        guard !pName.isEmpty || !pDesc.isEmpty else { return }
                        _ = SharedStore.addCustomPersona(name: pName, em: pEm, desc: pDesc)
                        pName = ""; pEm = "🎭"; pDesc = ""
                        tip = "✅ 已保存，去「🎭 我的」分组里选它"
                    }
                    Text("人设保存在本机，出现在「🎭 我的」分组里；键盘内点 ⚙️ 也能加。")
                        .font(.caption2).foregroundColor(.secondary)
                }

                Section(header: Text("键盘启用步骤（首次必做）")) {
                    Text("1. 设置 → 通用 → 键盘 → 键盘\n2. 添加新键盘 → 选「嘴替键盘」\n3. 点它 → 打开「允许完全访问」（联网和读剪贴板必需）\n4. 在微信切到嘴替键盘，选模式，点 ✨ 生成，点「插入」直接发")
                        .font(.footnote)
                    Button("打开系统键盘设置") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    Text("若「添加新键盘」里找不到「嘴替键盘」：说明签名工具没把键盘扩展签进包里。主 App 能装 ≠ 键盘能装。请换用会正确签名 App Extension 的签名方式重新签名。")
                        .font(.caption2).foregroundColor(.orange)
                }

                Section(header: Text("🎙️ 变声（双模式）")) {
                    Text("主 App 右上角点 🎙️ 进入变声棚，录一段话 → 选音色 → 变声 → 导出分享。\n\n• 本地免费：默认模式，免注册、免 Key、不联网、完全免费；音频只在本机处理，导出 WAV。\n• 高质量 AI：ElevenLabs 真人声优级效果，保留语气情绪，需联网和 Key，导出 MP3。Key 在变声页右上角 ⚙️ 单独配置。\n• 变声页点「更多免注册变声工具」可打开工具箱，里面收录了网页版和电脑本机工具。")
                        .font(.footnote).foregroundColor(.secondary)
                }

                Section(header: Text("使用须知")) {
                    Text("• iOS 沙盒拿不到微信聊天内容：对方消息请先复制，再切键盘点 ✨\n• 主 App 里输入的消息会作为上下文给键盘（最近30条）\n• 📷 截图分析：在主 App 选图，或在键盘里先复制图片再点 📷\n• 🧹 清空上下文 / 📋 粘贴剪贴板 / 💘 丘比特陪练 都在键盘底栏")
                        .font(.footnote).foregroundColor(.secondary)
                }

                if !tip.isEmpty {
                    Section { Text(tip).font(.footnote).foregroundColor(.green) }
                }

                Section {
                    Button("清空聊天上下文", role: .destructive) {
                        SharedStore.clearHistory()
                        tip = "✅ 已清空"
                    }
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("保存") {
                        SharedStore.apiKey = apiKey.trimmingCharacters(in: .whitespaces)
                        SharedStore.apiBase = apiBase.trimmingCharacters(in: .whitespaces)
                        SharedStore.apiModel = apiModel.trimmingCharacters(in: .whitespaces)
                        SharedStore.smartOnline = smartOnline
                        presentation.wrappedValue.dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
        }
    }
}
