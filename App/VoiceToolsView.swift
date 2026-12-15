import SwiftUI

struct VoiceTool: Identifiable, Hashable {
    let id: String
    let emoji: String
    let name: String
    let badge: String
    let desc: String
    let note: String
    let url: String
}

/// 免注册变声工具箱：把此前推荐的网页工具与电脑本机工具集中放在 App 内。
/// 这些是外部工具，点击后用系统浏览器打开。
struct VoiceToolsView: View {
    @Environment(\.presentationMode) private var presentation

    private let accent = Color(red: 1, green: 214/255, blue: 10/255)

    private let webTools: [VoiceTool] = [
        VoiceTool(id: "cutaudio", emoji: "🇨🇳", name: "cut.audio 在线变声器",
                  badge: "中文 · 免注册",
                  desc: "女声 / 男声 / 童声 / 低沉，音高和共振峰分开调，处理完自动试听。",
                  note: "处理和试听免费；每天最多 10 次导出。",
                  url: "https://cut.audio/zh/bianshengqi"),
        VoiceTool(id: "esolab", emoji: "🎚️", name: "Esolab Voice Changer",
                  badge: "实时试听",
                  desc: "14 种效果 + 自定义音调，可录音或上传，浏览器本地处理，导出 WAV。",
                  note: "录音最长 60 秒；实时预览需戴耳机。",
                  url: "https://esolab.co.jp/en/tools/voice-changer"),
        VoiceTool(id: "facecam", emoji: "🎭", name: "Facecam 在线变声器",
                  badge: "26 种声音",
                  desc: "女声 / 男声 / 动漫 / 机器人等预设，免注册，本地处理，支持较长音频。",
                  note: "AI 角色声音每天有免费短片段额度。",
                  url: "https://www.facecam.ai/voice-changer-online"),
        VoiceTool(id: "voicewarp", emoji: "🧩", name: "VoiceWarp",
                  badge: "Beta 免费",
                  desc: "音频 / 视频本地变声，22 种效果，可调音调、速度、回声、混响。",
                  note: "文字转配音会把文字发到服务端。",
                  url: "https://voicewarp.ai/zh-cn"),
        VoiceTool(id: "burncaps", emoji: "🎬", name: "Burncaps",
                  badge: "支持视频",
                  desc: "浏览器本地处理，音频和视频都能换声，无水印，支持自定义半音。",
                  note: "视频字幕功能另有免费额度限制。",
                  url: "https://burncaps.app/voice-changer"),
        VoiceTool(id: "holdframe", emoji: "📼", name: "Hold Frame",
                  badge: "±12 半音",
                  desc: "8 种效果 + 音高滑块，最长 10 分钟，导出无损 WAV。",
                  note: "经典音效，不是 AI 声音克隆。",
                  url: "https://hold-frame.com/voice-changer"),
        VoiceTool(id: "violet", emoji: "🌸", name: "Violet Recording",
                  badge: "MP3 / WAV",
                  desc: "录音或上传，花栗鼠 / 怪兽 / 机器人 / 电话等效果，全部在浏览器处理。",
                  note: "",
                  url: "https://violetrecording.com/tools/voice-changer/"),
        VoiceTool(id: "voicechangerio", emoji: "🦊", name: "VoiceChanger.io",
                  badge: "老牌",
                  desc: "怪物、机器人、电话、倒放、Dalek 等经典效果，免费打开即用。",
                  note: "",
                  url: "https://voicechanger.io/"),
        VoiceTool(id: "voicesmiths", emoji: "🧧", name: "声匠 VoiceSmiths",
                  badge: "下载需积分",
                  desc: "中文界面，萝莉音 / 大叔音 / 机器人等 9 种效果，变声和试听免费。",
                  note: "下载 MP3/WAV 每次 2 积分，不是完全免费。",
                  url: "https://voicesmiths.com/voice-changer")
    ]

    private let desktopTools: [VoiceTool] = [
        VoiceTool(id: "vokaliz8", emoji: "🪟", name: "Vokaliz8（Windows）",
                  badge: "离线免账号",
                  desc: "Microsoft Store 应用，100% 本地实时变声，可当虚拟麦克风给 Discord / OBS / 游戏用。",
                  note: "免费效果：机器人 / 高音 / 低音；更多效果付费。",
                  url: "https://apps.microsoft.com/detail/9n743q5xxs84?hl=fr-CA"),
        VoiceTool(id: "opensoundpad", emoji: "🧰", name: "OpenSoundPad（Windows）",
                  badge: "开源免费",
                  desc: "便携、无注册、离线，实时 DSP 变声 + 音效板，支持虚拟声卡路由。",
                  note: "偏音效，不是 AI 声优音色。",
                  url: "https://github.com/Pomidor8639/OpenSoundPad"),
        VoiceTool(id: "voxshift", emoji: "🤖", name: "VoxShift（Windows）",
                  badge: "本地 RVC AI",
                  desc: "免费开源 RVC 实时变声，本地运行、无账号，可浏览社区声音模型。",
                  note: "需要较好的 NVIDIA 显卡；老显卡带不动实时。",
                  url: "https://github.com/A-Sanil/Voxshift"),
        VoiceTool(id: "localai", emoji: "📚", name: "本地 AI 变声工具对比",
                  badge: "选型参考",
                  desc: "Applio / RVC WebUI / w-okada / Beatrice 等开源方案的硬件要求与优缺点。",
                  note: "",
                  url: "https://forgepc.co.uk/picks/best-free-ai-voice-changers-pc-2026")
    ]

    var body: some View {
        NavigationView {
            List {
                Section {
                    Text("这里是外部工具合集，不是本 App 内置引擎。点开会用浏览器打开；网页工具一般处理录音，不支持 iOS 微信内实时变声。")
                        .font(.caption).foregroundColor(.secondary)
                }

                Section(header: Text("网页版 · 浏览器直接打开")) {
                    ForEach(webTools) { tool in
                        toolRow(tool)
                    }
                }

                Section(header: Text("电脑本机 · 免费 / 开源 / 免注册")) {
                    ForEach(desktopTools) { tool in
                        toolRow(tool)
                    }
                }
            }
            .navigationTitle("免费工具箱")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { presentation.wrappedValue.dismiss() }
                        .fontWeight(.bold)
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    @ViewBuilder
    private func toolRow(_ tool: VoiceTool) -> some View {
        Link(destination: URL(string: tool.url)!) {
            HStack(alignment: .top, spacing: 12) {
                Text(tool.emoji)
                    .font(.system(size: 26))
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(tool.name)
                            .font(.subheadline).fontWeight(.semibold)
                        Spacer(minLength: 4)
                        Text(tool.badge)
                            .font(.caption2).fontWeight(.medium)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(accent.opacity(0.28))
                            .clipShape(Capsule())
                    }
                    Text(tool.desc)
                        .font(.caption).foregroundColor(.secondary)
                    if !tool.note.isEmpty {
                        Text(tool.note)
                            .font(.caption2).foregroundColor(.orange)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }
}
