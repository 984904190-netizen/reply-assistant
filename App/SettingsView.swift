import SwiftUI

struct SettingsView: View {
    @State private var apiKey = SharedStore.apiKey
    @State private var apiBase = SharedStore.apiBase
    @State private var apiModel = SharedStore.apiModel
    @State private var smartOnline = SharedStore.smartOnline
    @State private var offlineFirst = SharedStore.offlineFirst
    @State private var pName = ""
    @State private var pEm = "🎭"
    @State private var pDesc = ""
    @State private var tip = ""
    @Environment(\.presentationMode) private var presentation

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("⚙️ 免费 API 一键配置")) {
                    ForEach(ApiPreset.allCases, id: \.self) { p in
                        Button(action: {
                            SharedStore.applyPreset(p)
                            apiKey = SharedStore.apiKey
                            apiBase = SharedStore.apiBase
                            apiModel = SharedStore.apiModel
                            smartOnline = SharedStore.smartOnline
                            tip = "✅ " + p.note
                        }) {
                            HStack {
                                Text(p.title)
                                Spacer()
                                if SharedStore.apiPreset == p.rawValue {
                                    Text("当前").font(.caption2).foregroundColor(.green)
                                }
                            }
                        }
                    }
                    Link("去智谱控制台免费申请 Key（bigmodel.cn）", destination: URL(string: "https://open.bigmodel.cn/usercenter/apikeys")!)
                        .font(.caption)
                    Text("两个预设均为 OpenAI 兼容协议，可直接切换。选智谱后需粘贴自己的免费 Key；选本地 Ollama 已自动填好占位 Key，无需联网。Key 只存本机。")
                        .font(.caption2).foregroundColor(.secondary)
                }

                Section(header: Text("⚙️ 接入大模型 API（可手动微调）")) {
                    SecureField("API Key（智谱粘贴控制台密钥；Ollama 填 ollama）", text: $apiKey)
                    TextField("接口地址", text: $apiBase)
                        .autocapitalization(.none).disableAutocorrection(true)
                    TextField("模型名", text: $apiModel)
                        .autocapitalization(.none).disableAutocorrection(true)
                    Toggle("🪄 智能模式在线生成（离线库安全校验）", isOn: $smartOnline)
                    Text("开启且已填 Key 时：在线模型起草回复，离线库逐条校验关系称谓、语域、解读体与方向；不合格自动剔除并用精选真人话术补齐。无 Key 或断网自动降级纯离线。")
                        .font(.caption2).foregroundColor(.secondary)
                    Toggle("📦 离线优先（推荐）", isOn: $offlineFirst)
                    Text("打开后优先使用已人工校验的离线精选库与真人语录库出稿，在线模型只做补足 —— 不瞎编、可直接发送。关闭则在线先写、离线兜底。")
                        .font(.caption2).foregroundColor(.secondary)
                    Text("智谱免费模型：glm-4.7-flash（官方 0 元、长期免费）；本地 Ollama：http://localhost:11434/v1/chat/completions（真机需改电脑局域网 IP）。📷 截图分析需换支持视觉的模型（如 glm-4.6v-flash / qwen-vl）。")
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

                Section(header: Text("🎙️ 变声（本机一键女变男 · Z4/Z4b 为主推）")) {
                    Text("主 App 右上角点 🎙️ 进入变声棚，录一段话 → 点「Z4 去重音 · 一键直出」，或在「本机」列表里切换各档 → 导出分享。\n\n• 当前主推两档：Z4 去重音（默认，F0≈94Hz，单源无双基频拼贴，消除重音，磁性与吐字保留）；Z4b 更稳（字头更平，低频 200Hz 多削 1dB）。旧版 A 自然清亮 / S1 磁性清晰 / R1 低沉磁性 / F 明亮不闷全部保留。\n• 本机免费：走系统原生 AVAudioUnitTimePitch + 6 段 EQ（Z4/Z4b），免注册、免 Key、不联网、完全免费，音频只在本机处理，导出 WAV。系统引擎不支持 RVC 神经换声与包络轻压，因此本机档是按电脑端成品声学特征做的参数近似；要电脑端原始 RVC 成品，把录音拖到电脑「转换录音_清晰男声.bat」（默认直出 Z4）或「转换录音_Z4b_更稳.bat」上。\n• 高质量 AI：ElevenLabs 真人声优级效果，保留语气情绪，需联网和 Key，导出 MP3。Key 在变声页右上角 ⚙️ 单独配置。\n• 边界：以上为声学风格拟合，不是特定在世名人声纹克隆，不得用于冒充特定真人发言。")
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
                        SharedStore.offlineFirst = offlineFirst
                        presentation.wrappedValue.dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
        }
    }
}
