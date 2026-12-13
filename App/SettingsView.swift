import SwiftUI

struct SettingsView: View {
    @State private var apiKey = SharedStore.apiKey
    @State private var apiBase = SharedStore.apiBase
    @State private var apiModel = SharedStore.apiModel
    @Environment(\.presentationMode) private var presentation

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("大模型 API（OpenAI 兼容）")) {
                    SecureField("API Key（只存本机 App Group）", text: $apiKey)
                    TextField("接口地址", text: $apiBase)
                        .autocapitalization(.none).disableAutocorrection(true)
                    TextField("模型名", text: $apiModel)
                        .autocapitalization(.none).disableAutocorrection(true)
                    Text("示例：\nDeepSeek → https://api.deepseek.com/v1/chat/completions + deepseek-chat\nOpenAI → https://api.openai.com/v1/chat/completions + gpt-4o-mini\n截图分析需选带视觉能力的模型")
                        .font(.caption2).foregroundColor(.secondary)
                }

                Section(header: Text("键盘启用步骤（首次必做）")) {
                    Text("1. 手机「设置 → 通用 → 键盘 → 键盘」\n2. 「添加新键盘」→ 选「嘴替键盘」\n3. 点它 → 打开「允许完全访问」（键盘联网生成回复必需）\n4. 在微信里切到嘴替键盘，选模式点 ✨ 生成")
                        .font(.footnote)
                }

                Section(header: Text("iOS 使用须知")) {
                    Text("• iOS 沙盒拿不到微信聊天内容：对方消息请先复制，再切键盘点 ✨（键盘会从剪贴板读取）\n• 主 App 里的聊天记录会作为上下文共享给键盘（最近30条）\n• 剪贴板内容不会被上传，仅拼进当次生成请求")
                        .font(.footnote).foregroundColor(.secondary)
                }

                Section {
                    Button("清空聊天上下文", role: .destructive) {
                        SharedStore.clearHistory()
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
                        presentation.wrappedValue.dismiss()
                    }
                }
            }
        }
    }
}
